#!/usr/bin/env node
// Applies the removable demo data pack to a PostgreSQL database (tools/demo-data/README.md).
//
//   SERP_DEMO_DATABASE_URL=<postgres url>  node tools/demo-data/apply.mjs --load [--with-public] [--dry-run]
//   SERP_DEMO_DATABASE_URL=<postgres url>  node tools/demo-data/apply.mjs --remove [--include-showcase-edits] [--dry-run]
//   SERP_DEMO_DATABASE_URL=<postgres url>  node tools/demo-data/apply.mjs --status
//
// The URL is read from the environment only, never printed, logged or stored. Use the database owner (on Supabase: the
// pooler URL of the postgres user, session or transaction mode); RLS does not apply to the owner and the triggers still
// run. Each file runs in ONE transaction: any error rolls everything back. --dry-run runs it and rolls back.
// TLS: for a remote host the connection is encrypted; set SERP_DEMO_DATABASE_CA_FILE to the server's CA certificate
// (Supabase: Database settings -> SSL configuration -> download certificate) to also verify the server's identity.
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

const here = dirname(fileURLToPath(import.meta.url));
const demoDir = resolve(here, '..', '..', 'supabase', 'demo');
const args = new Set(process.argv.slice(2));
const known = new Set(['--load', '--remove', '--status', '--with-public', '--include-showcase-edits', '--dry-run', '--help']);

function usage(code) {
  console.log(`Usage:
  SERP_DEMO_DATABASE_URL=... node tools/demo-data/apply.mjs --load   [--with-public] [--dry-run]
  SERP_DEMO_DATABASE_URL=... node tools/demo-data/apply.mjs --remove [--include-showcase-edits] [--dry-run]
  SERP_DEMO_DATABASE_URL=... node tools/demo-data/apply.mjs --status
Options:
  --with-public              also publish one sample lot per district ("Sample lot (demo)") on the public "For buyers" page
  --include-showcase-edits   on removal, also delete rows staff added TO demo records while showing them
  --dry-run                  run inside a transaction and roll it back (nothing is written)`);
  process.exit(code);
}

if (args.has('--help')) usage(0);
for (const a of args) if (!known.has(a)) { console.error(`unknown option ${a}`); usage(2); }
const modes = ['--load', '--remove', '--status'].filter((m) => args.has(m));
if (modes.length !== 1) usage(2);
const mode = modes[0];
if (args.has('--with-public') && mode !== '--load') { console.error('--with-public goes with --load'); process.exit(2); }
if (args.has('--include-showcase-edits') && mode !== '--remove') { console.error('--include-showcase-edits goes with --remove'); process.exit(2); }

const url = process.env.SERP_DEMO_DATABASE_URL?.trim();
if (!url) {
  console.error('SERP_DEMO_DATABASE_URL is not set (a postgres:// URL of the database owner). It is read from the environment only.');
  process.exit(2);
}

function connectionConfig(raw) {
  let parsed;
  try {
    parsed = new URL(raw);
  } catch {
    console.error('SERP_DEMO_DATABASE_URL is not a valid URL (value not shown).');
    process.exit(2);
  }
  const local = ['localhost', '127.0.0.1', '::1', '[::1]'].includes(parsed.hostname);
  for (const p of ['sslmode', 'sslrootcert', 'sslcert', 'sslkey']) parsed.searchParams.delete(p);
  let ssl = false;
  if (!local) {
    const caFile = process.env.SERP_DEMO_DATABASE_CA_FILE?.trim();
    if (caFile) {
      ssl = { ca: readFileSync(caFile, 'utf8'), rejectUnauthorized: true };
    } else {
      ssl = { rejectUnauthorized: false };
      console.warn('TLS: encrypted, but the server certificate is NOT verified (set SERP_DEMO_DATABASE_CA_FILE to verify it).');
    }
  }
  return { connectionString: parsed.toString(), ssl, application_name: 'serp-demo-data' };
}

const client = new pg.Client(connectionConfig(url));
client.on('notice', (n) => console.log(`  ${n.message}`));

const STATUS_SQL = `
select c.table_schema || '.' || c.table_name as tbl
  from information_schema.columns c
  join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
 where c.column_name = 'source_system' and c.table_schema not in ('audit', 'pg_catalog', 'information_schema')
 order by 1`;

// Rows the platform wrote for demo records (not tagged demo; remove.sql deletes them with their record): the daily task job
// (work.run_due) and the history triggers. Listed so the operator sees them before removing.
const DERIVED_SQL = `
select 'work.tasks of demo milestones / templates' as what, count(*)::int as n from work.tasks t
 where t.source_system = 'platform' and (exists (select 1 from proj.milestones m where m.id = t.source_id and t.source_type = 'milestone' and m.source_system = 'demo')
                                       or exists (select 1 from work.task_templates x where x.id = t.source_id and t.source_type = 'template' and x.source_system = 'demo'))
union all
select 'work.task_reminders of demo tasks', count(*)::int from work.task_reminders r join work.tasks t on t.id = r.task_id
 where r.source_system <> 'demo' and r.kind <> 'manual' and t.source_system = 'demo'
union all
select 'work.task_escalations of demo tasks', count(*)::int from work.task_escalations e join work.tasks t on t.id = e.task_id
 where e.source_system <> 'demo' and e.escalated_by is null and t.source_system = 'demo'
union all
select 'work.task_events of demo tasks', count(*)::int from work.task_events e join work.tasks t on t.id = e.task_id
 where e.source_system <> 'demo' and t.source_system = 'demo'
union all
select 'field.report_events of demo reports', count(*)::int from field.report_events e join field.reports r on r.id = e.report_id
 where e.source_system <> 'demo' and r.source_system = 'demo'`;

async function status() {
  const tables = (await client.query(STATUS_SQL)).rows.map((r) => r.tbl);
  let total = 0;
  for (const t of tables) {
    const [schema, name] = t.split('.');
    const n = Number((await client.query(`select count(*)::int as n from ${pg.escapeIdentifier(schema)}.${pg.escapeIdentifier(name)} where source_system = 'demo'`)).rows[0].n);
    if (n > 0) console.log(`  ${t}: ${n}`);
    total += n;
  }
  if ((await client.query(`select to_regclass('work.tasks') is not null and to_regclass('field.reports') is not null as ok`)).rows[0].ok) {
    for (const row of (await client.query(DERIVED_SQL)).rows) {
      if (row.n > 0) console.log(`  ${row.what}: ${row.n} (written by the platform; removed with their demo record)`);
    }
  }
  const flags = (await client.query(
    `select d.code from core.settings s join core.districts d on d.id = s.district_id where s.key = 'demo.data.present' and s.value = 'true'::jsonb order by 1`)).rows;
  console.log(`demo rows: ${total}; banner on for: ${flags.length ? flags.map((f) => f.code).join(', ') : 'no district'}`);
}

async function run(file, settings) {
  const sql = readFileSync(join(demoDir, file), 'utf8');
  await client.query('begin');
  try {
    for (const [key, value] of settings) await client.query('select set_config($1, $2, true)', [key, value]);
    await client.query(sql);
    if (args.has('--dry-run')) {
      await client.query('rollback');
      console.log(`dry run: ${file} ran without error and was rolled back (nothing written).`);
    } else {
      await client.query('commit');
      console.log(`${file}: committed.`);
    }
  } catch (error) {
    await client.query('rollback').catch(() => {});
    const e = /** @type {{ message?: string, hint?: string, code?: string }} */ (error);
    console.error(`${file}: failed and rolled back (nothing written). ${e.code ?? ''} ${e.message ?? ''}`.trim());
    if (e.hint) console.error(`hint: ${e.hint}`);
    process.exitCode = 1;
  }
}

try {
  await client.connect();
  console.log('target: the database of SERP_DEMO_DATABASE_URL (not shown)');
  if (mode === '--status') await status();
  if (mode === '--load') await run('load.sql', args.has('--with-public') ? [['serp.demo_with_public', 'on']] : []);
  if (mode === '--remove') await run('remove.sql', args.has('--include-showcase-edits') ? [['serp.demo_absorb_edits', 'on']] : []);
  if (mode !== '--status' && process.exitCode !== 1) await status();
} catch (error) {
  const e = /** @type {{ message?: string, code?: string }} */ (error);
  // Connection errors can quote the host but never the password; print the code and a short message only.
  console.error(`could not run: ${e.code ?? ''} ${(e.message ?? '').replace(/postgres(ql)?:\/\/\S+/g, '<url>')}`.trim());
  process.exitCode = 1;
} finally {
  await client.end().catch(() => {});
}
