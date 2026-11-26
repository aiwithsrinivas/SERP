import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { PGlite, type Transaction } from '@electric-sql/pglite';
import { ltree } from '@electric-sql/pglite/contrib/ltree';
import { assertRpcArgs, portalRpc, RpcError, type PortalRpcArgs, type PortalRpcName } from '@serp/db';

/**
 * In-process, file-backed PGlite for the portal dev server and e2e tests (ADR-22). Same SQL as everywhere:
 * tools/db-harness/sql/supabase-shim.sql, supabase/migrations/*.sql, supabase/seed/*.sql, then the dev-only
 * tools/db-harness/sql/local-auth.sql. A content hash of those files is stored next to the data; when the SQL
 * changes the local database is rebuilt (local data is disposable by design).
 */

export type Tx = Transaction;

export interface Claims {
  sub?: string;
  role: 'authenticated' | 'service_role' | 'anon';
  aal?: 'aal1' | 'aal2';
  email?: string | null;
  session_id?: string;
}

export function findRepoRoot(start = process.cwd()): string {
  let dir = resolve(start);
  for (;;) {
    if (existsSync(join(dir, 'pnpm-workspace.yaml')) && existsSync(join(dir, 'supabase', 'migrations'))) return dir;
    const up = dirname(dir);
    if (up === dir) throw new Error(`local stand-in: repository root not found from ${start}`);
    dir = up;
  }
}

export function resolveDataDir(root: string, env: Readonly<Record<string, string | undefined>> = process.env): string {
  const configured = env.SERP_LOCAL_DATA_DIR?.trim();
  if (!configured) return join(root, '.local', 'portal-dev');
  return isAbsolute(configured) ? configured : join(root, configured);
}

function sqlFiles(dir: string): string[] {
  if (!existsSync(dir)) return [];
  return readdirSync(dir).filter((f) => f.endsWith('.sql')).sort().map((f) => join(dir, f));
}

export function schemaFiles(root: string): string[] {
  return [
    join(root, 'tools', 'db-harness', 'sql', 'supabase-shim.sql'),
    ...sqlFiles(join(root, 'supabase', 'migrations')),
    ...sqlFiles(join(root, 'supabase', 'seed')),
    join(root, 'tools', 'db-harness', 'sql', 'local-auth.sql'),
  ];
}

export function schemaHash(root: string, extra: string): string {
  const h = createHash('sha256');
  h.update(`pglite-0.6.0\n${extra}\n`);
  for (const f of schemaFiles(root)) {
    h.update(f.slice(root.length).replaceAll('\\', '/'));
    h.update(readFileSync(f));
  }
  return h.digest('hex').slice(0, 24);
}

async function applyAll(db: PGlite, files: string[]): Promise<void> {
  for (const file of files) {
    try {
      await db.exec(readFileSync(file, 'utf8'));
    } catch (error) {
      throw new Error(`local stand-in: failed applying ${file}: ${(error as Error).message}`, { cause: error });
    }
  }
}

export interface OpenResult {
  db: PGlite;
  created: boolean;
}

/**
 * Opens the database in `<dataDir>/pgdata`, creating it when missing, outdated, or when `resetToken` differs from the
 * token of the last build. The token is set once by the launcher (scripts/dev-local.mjs), so the several Node
 * processes of `next dev` reset the data at most once. A built snapshot is cached in `<root>/.local/cache` so
 * repeated resets (e2e runs) take seconds.
 */
export async function openDatabase(root: string, dataDir: string, version: string, resetToken: string | null): Promise<OpenResult> {
  const hash = schemaHash(root, version);
  const pgdata = join(dataDir, 'pgdata');
  const marker = join(dataDir, 'stack.json');
  const stored = existsSync(marker) ? (JSON.parse(readFileSync(marker, 'utf8')) as { hash?: string; resetToken?: string | null }) : {};
  const reset = resetToken !== null && stored.resetToken !== resetToken;

  if (!reset && stored.hash === hash && existsSync(pgdata)) {
    const db = new PGlite(pgdata, { extensions: { ltree } });
    await db.waitReady;
    return { db, created: false };
  }

  rmSync(dataDir, { recursive: true, force: true });
  mkdirSync(dataDir, { recursive: true });
  const cacheDir = join(root, '.local', 'cache');
  const snapshot = join(cacheDir, `schema-${hash}.tar.gz`);
  if (!existsSync(snapshot)) {
    const mem = new PGlite({ extensions: { ltree } });
    await mem.waitReady;
    await applyAll(mem, schemaFiles(root));
    mkdirSync(cacheDir, { recursive: true });
    const dump = await mem.dumpDataDir('gzip');
    writeFileSync(snapshot, Buffer.from(await dump.arrayBuffer()));
    await mem.close();
  }
  const db = new PGlite(pgdata, { extensions: { ltree }, loadDataDir: new Blob([readFileSync(snapshot)]) });
  await db.waitReady;
  writeFileSync(marker, JSON.stringify({ hash, resetToken, createdAt: new Date().toISOString() }, null, 2));
  return { db, created: true };
}

function toRpcError(error: unknown): RpcError {
  const e = error as { code?: unknown; message?: unknown };
  return new RpcError(typeof e.code === 'string' ? e.code : 'XX000', typeof e.message === 'string' ? e.message : 'database error');
}

/**
 * Runs `fn` inside one transaction with the request identity set exactly as PostgREST does on Supabase:
 * `role` (authenticated or service_role) and `request.jwt.claims`, transaction-local. RLS then applies.
 */
export async function withClaims<T>(db: PGlite, claims: Claims, fn: (tx: Tx) => Promise<T>): Promise<T> {
  try {
    return await db.transaction(async (tx) => {
      await tx.query(`select set_config('request.jwt.claims', $1, true), set_config('role', $2, true)`, [JSON.stringify(claims), claims.role]);
      return fn(tx);
    });
  } catch (error) {
    if (error instanceof RpcError) throw error;
    throw toRpcError(error);
  }
}

/** Calls one portal RPC function by catalogue name with named arguments (parameterised; no SQL built from input). */
export async function callRpc<N extends PortalRpcName>(tx: Tx, name: N, args: PortalRpcArgs<N>): Promise<unknown> {
  if (!Object.hasOwn(portalRpc, name) || !/^[a-z_]+$/.test(name)) throw new Error(`unknown rpc ${String(name)}`);
  const spec = portalRpc[name];
  assertRpcArgs(name, args as Record<string, unknown>);
  const declared: readonly string[] = spec.args;
  const params = declared.map((a) => (args as Record<string, string | null>)[a] ?? null);
  const named = declared.map((a, i) => `${a} => $${i + 1}`).join(', ');
  const call = `portal.${name}(${named})`;
  if (spec.returns === 'rows') return (await tx.query(`select * from ${call}`, params)).rows;
  const result = await tx.query<{ result: unknown }>(`select ${call} as result`, params);
  return spec.returns === 'void' ? null : (result.rows[0]?.result ?? null);
}
