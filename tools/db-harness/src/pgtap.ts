import { readFileSync } from 'node:fs';
import { basename } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { paths } from './paths.ts';
import { sqlFiles } from './database.ts';

/**
 * Minimal pg_prove for PGlite. Runs supabase/tests/database/*.test.sql in name order against ONE database
 * (like `supabase test db`): each file wraps itself in begin ... rollback, so files stay independent.
 *
 * PGlite cannot `create extension pgtap` (no extension control files), so the single statement
 * `create extension if not exists pgtap with schema extensions;` is replaced by loading the vendored,
 * unmodified-logic pgTAP 1.3.3 SQL (tools/db-harness/vendor/pgtap) into schema extensions. On real
 * Supabase the same files run unchanged with `supabase test db`.
 */

export const PGTAP_EXTENSION_STATEMENT = /create\s+extension\s+if\s+not\s+exists\s+pgtap\s+with\s+schema\s+extensions\s*;/gi;

export interface TapFileResult {
  file: string;
  planned: number | null;
  passed: number;
  failed: number;
  failures: string[];
  diagnostics: string[];
  error: string | null;
  ok: boolean;
}

async function ensurePgtap(db: PGlite): Promise<void> {
  const present = await db.query<{ present: boolean }>(
    `select exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'extensions' and p.proname = 'plan') as present`,
  );
  if (present.rows[0]?.present) return;
  await db.exec(`set search_path = extensions;\n${readFileSync(paths.pgtap, 'utf8')}\nset search_path = "$user", public, extensions;`);
}

function tapLines(results: Awaited<ReturnType<PGlite['exec']>>): string[] {
  const lines: string[] = [];
  for (const result of results) {
    for (const row of result.rows as Record<string, unknown>[]) {
      for (const value of Object.values(row)) {
        if (typeof value === 'string') lines.push(...value.split('\n'));
      }
    }
  }
  return lines;
}

export async function runTapFile(db: PGlite, file: string): Promise<TapFileResult> {
  const raw = readFileSync(file, 'utf8');
  const usesPgtap = PGTAP_EXTENSION_STATEMENT.test(raw);
  PGTAP_EXTENSION_STATEMENT.lastIndex = 0;
  const sql = raw.replace(PGTAP_EXTENSION_STATEMENT, '-- (pgTAP loaded from tools/db-harness/vendor/pgtap by the PGlite runner)');

  const result: TapFileResult = {
    file: basename(file), planned: null, passed: 0, failed: 0, failures: [], diagnostics: [], error: null, ok: false,
  };

  try {
    // Each file gets a clean session state (pg_prove runs every file in its own connection).
    // Supabase's default search_path for the postgres role (PGlite does not apply role settings).
    await db.exec('discard all');
    await db.exec('set search_path = "$user", public, extensions');
    if (usesPgtap) await ensurePgtap(db);
    const lines = tapLines(await db.exec(sql));
    for (const line of lines) {
      const plan = /^1\.\.(\d+)/.exec(line);
      if (plan) { result.planned = Number(plan[1]); continue; }
      if (/^ok \d+/.test(line)) { result.passed++; continue; }
      if (/^not ok \d+/.test(line)) { result.failed++; result.failures.push(line); continue; }
      if (line.startsWith('#')) result.diagnostics.push(line);
    }
  } catch (error) {
    result.error = (error as Error).message;
    try { await db.exec('rollback'); } catch { /* no open transaction */ }
  }

  result.ok = result.error === null
    && result.failed === 0
    && result.planned !== null
    && result.planned === result.passed;
  return result;
}

export async function runTapSuite(db: PGlite, dir = paths.dbTests): Promise<TapFileResult[]> {
  const results: TapFileResult[] = [];
  for (const file of sqlFiles(dir).filter((f) => f.endsWith('.test.sql'))) {
    results.push(await runTapFile(db, file));
  }
  return results;
}
