import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { freshDatabase, paths } from '@serp/db-harness';
import { exposedSchemas, lintDatabase, loadConfig } from './lint.ts';

/** pnpm rls-lint — applies every migration to a scratch PGlite database and lints the catalog. */
const here = dirname(fileURLToPath(import.meta.url));
const config = loadConfig(resolve(here, '..', 'rls-lint.config.json'));
const exposed = exposedSchemas(paths.supabase);

const db = await freshDatabase({ seed: false });
const violations = await lintDatabase(db, config, exposed);
const tables = await db.query<{ n: number }>(
  `select count(*)::int as n from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = any ($1) and c.relkind in ('r','p') and not c.relispartition`, [config.appSchemas]);
await db.close();

console.log(`rls-lint: ${tables.rows[0]?.n ?? 0} tables in ${config.appSchemas.join(', ')}; exposed: ${exposed.join(', ')}`);
for (const x of violations) console.log(`  ${x.rule.padEnd(26)} ${x.table.padEnd(32)} ${x.detail}`);
console.log(violations.length === 0 ? 'rls-lint: PASS (0 violations)' : `rls-lint: FAIL (${violations.length} violations)`);
console.log(`config: ${join('tools', 'rls-lint', 'rls-lint.config.json')}`);
process.exit(violations.length === 0 ? 0 : 1);
