import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));

/** Repository root (tools/db-harness/src -> ../../..). */
export const repoRoot = resolve(here, '..', '..', '..');

export const paths = {
  repoRoot,
  supabase: join(repoRoot, 'supabase'),
  migrations: join(repoRoot, 'supabase', 'migrations'),
  seeds: join(repoRoot, 'supabase', 'seed'),
  dbTests: join(repoRoot, 'supabase', 'tests', 'database'),
  supabaseConfig: join(repoRoot, 'supabase', 'config.toml'),
  shim: resolve(here, '..', 'sql', 'supabase-shim.sql'),
  pgtap: resolve(here, '..', 'vendor', 'pgtap', 'pgtap.sql'),
  cache: resolve(here, '..', '.cache'),
  dbTypes: join(repoRoot, 'packages', 'db', 'src', 'database.types.ts'),
} as const;
