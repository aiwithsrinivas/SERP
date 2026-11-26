import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { PGlite } from '@electric-sql/pglite';
import { ltree } from '@electric-sql/pglite/contrib/ltree';
import { paths } from './paths.ts';

/**
 * Local database for tests: PGlite (PostgreSQL compiled to WASM) with a TEST-ONLY Supabase shim
 * (roles, auth schema, auth.uid()) loaded before the real migrations. See ADR-20.
 */

export interface FreshDatabaseOptions {
  /** Apply supabase/seed/*.sql after the migrations (default true). */
  seed?: boolean;
  /** Reuse a cached snapshot keyed by the content of shim + migrations + seeds (default true). */
  cache?: boolean;
}

export function newPglite(loadDataDir?: Blob): PGlite {
  return new PGlite({ extensions: { ltree }, ...(loadDataDir ? { loadDataDir } : {}) });
}

/** SQL files in a directory, sorted by name (the order Supabase applies them). */
export function sqlFiles(dir: string): string[] {
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((f) => f.endsWith('.sql'))
    .sort()
    .map((f) => join(dir, f));
}

export const migrationFiles = (): string[] => sqlFiles(paths.migrations);
export const seedFiles = (): string[] => sqlFiles(paths.seeds);

export async function applyShim(db: PGlite): Promise<void> {
  await db.exec(readFileSync(paths.shim, 'utf8'));
}

export async function applyFiles(db: PGlite, files: string[]): Promise<void> {
  for (const file of files) {
    try {
      await db.exec(readFileSync(file, 'utf8'));
    } catch (error) {
      throw new Error(`Failed applying ${file}: ${(error as Error).message}`, { cause: error });
    }
  }
}

function contentHash(files: string[]): string {
  const hash = createHash('sha256');
  hash.update('pglite-0.6.0\n');
  for (const file of files) {
    hash.update(file.replace(paths.repoRoot, ''));
    hash.update(readFileSync(file));
  }
  return hash.digest('hex').slice(0, 24);
}

/** A database with shim + migrations (+ seeds), optionally restored from a cached snapshot. */
export async function freshDatabase(options: FreshDatabaseOptions = {}): Promise<PGlite> {
  const seed = options.seed ?? true;
  const useCache = options.cache ?? true;
  const files = [paths.shim, ...migrationFiles(), ...(seed ? seedFiles() : [])];
  const snapshot = join(paths.cache, `db-${seed ? 'seeded' : 'schema'}-${contentHash(files)}.tar.gz`);

  if (useCache && existsSync(snapshot)) {
    const db = newPglite(new Blob([readFileSync(snapshot)]));
    await db.waitReady;
    return db;
  }

  const db = newPglite();
  await db.waitReady;
  await applyShim(db);
  await applyFiles(db, migrationFiles());
  if (seed) await applyFiles(db, seedFiles());

  if (useCache) {
    mkdirSync(paths.cache, { recursive: true });
    const dump = await db.dumpDataDir('gzip');
    writeFileSync(snapshot, Buffer.from(await dump.arrayBuffer()));
  }
  return db;
}

/** Run a query and return rows typed loosely (test/tool helper). */
export async function rows<T = Record<string, unknown>>(db: PGlite, sql: string, params: unknown[] = []): Promise<T[]> {
  const result = await db.query<T>(sql, params);
  return result.rows;
}
