import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { z } from 'zod';

/**
 * RLS lint (DATABASE_DESIGN §12.2, SECURITY_DESIGN §8, GOVERNMENT_COMPLIANCE §3). Reads the catalog of a
 * database that has every migration applied and reports each rule a table breaks. Exceptions live in
 * rls-lint.config.json and must give a reason.
 */

const Reason = z.string().min(5);
export const LintConfig = z.object({
  appSchemas: z.array(z.string()).min(1),
  anonReadable: z.record(z.string(), Reason),
  auditExempt: z.record(z.string(), Reason),
  districtConfigTables: z.record(z.string(), Reason),
  /** District tables whose district_id may be null (e.g. state-wide figures); every other district-table rule still applies. */
  nullableDistrict: z.record(z.string(), Reason).default({}),
  geoPathOverrides: z.record(z.string(), z.object({
    pathColumn: z.string(),
    trigger: z.string(),
    geoUnitIdColumn: z.boolean(),
    reason: Reason,
  })),
});
export type LintConfig = z.infer<typeof LintConfig>;

export interface Violation {
  rule: string;
  table: string;
  detail: string;
}

/** Standard columns every district-owned business table carries (DATABASE_DESIGN §2). */
export const STANDARD_DISTRICT_COLUMNS = [
  'id', 'district_id', 'geo_unit_id', 'geo_path', 'record_status', 'trust_level', 'data_class',
  'source_system', 'source_record_id', 'import_batch_id', 'created_at', 'created_by', 'updated_at',
  'updated_by', 'row_version', 'deleted_at',
] as const;

export function loadConfig(file: string): LintConfig {
  return LintConfig.parse(JSON.parse(readFileSync(file, 'utf8')));
}

/** Schemas exposed through the API, from supabase/config.toml [api] schemas = [...]. */
export function exposedSchemas(supabaseDir: string): string[] {
  const toml = readFileSync(join(supabaseDir, 'config.toml'), 'utf8');
  const api = /\[api\]([\s\S]*?)(?:\n\[|$)/.exec(toml)?.[1] ?? '';
  const list = /^\s*schemas\s*=\s*\[([^\]]*)\]/m.exec(api)?.[1];
  if (list === undefined) throw new Error('supabase/config.toml: [api] schemas not found');
  return [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1] as string);
}

interface TableRow { oid: number; schema: string; name: string; rls: boolean; comment: string | null }
interface ColumnRow { table: string; column: string; comment: string | null; not_null: boolean }
interface PolicyRow { table: string; name: string; cmd: string; roles: string[]; qual: string | null; with_check: string | null }
interface TriggerRow { table: string; func: string }
interface GrantRow { table: string; grantee: string; privilege: string }
interface FunctionRow { name: string; definer: boolean; config: string[] | null }

export async function lintDatabase(db: PGlite, config: LintConfig, exposed: string[]): Promise<Violation[]> {
  const schemas = config.appSchemas;
  const v: Violation[] = [];
  const add = (rule: string, table: string, detail: string) => v.push({ rule, table, detail });

  const tables = (await db.query<TableRow>(
    `select c.oid::int as oid, n.nspname as schema, c.relname as name, c.relrowsecurity as rls,
            obj_description(c.oid, 'pg_class') as comment
       from pg_class c join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = any ($1) and c.relkind in ('r', 'p') and not c.relispartition
      order by 2, 3`, [schemas])).rows;

  const columns = (await db.query<ColumnRow>(
    `select n.nspname || '.' || c.relname as table, a.attname as column,
            col_description(c.oid, a.attnum) as comment, a.attnotnull as not_null
       from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = any ($1) and c.relkind in ('r', 'p') and not c.relispartition and a.attnum > 0 and not a.attisdropped`,
    [schemas])).rows;

  const policies = (await db.query<PolicyRow>(
    `select schemaname || '.' || tablename as table, policyname as name, cmd, roles::text[] as roles, qual, with_check
       from pg_policies where schemaname = any ($1)`, [schemas])).rows;

  const triggers = (await db.query<TriggerRow>(
    `select n.nspname || '.' || c.relname as table, pn.nspname || '.' || p.proname as func
       from pg_trigger t
       join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
       join pg_proc p on p.oid = t.tgfoid join pg_namespace pn on pn.oid = p.pronamespace
      where not t.tgisinternal and n.nspname = any ($1)`, [schemas])).rows;

  const grants = (await db.query<GrantRow>(
    `select table_schema || '.' || table_name as table, grantee, privilege_type as privilege
       from information_schema.role_table_grants
      where table_schema = any ($1) and grantee in ('anon', 'authenticated')
     union
     select table_schema || '.' || table_name, grantee, privilege_type
       from information_schema.column_privileges
      where table_schema = any ($1) and grantee in ('anon', 'authenticated')`, [schemas])).rows;

  const functions = (await db.query<FunctionRow>(
    `select n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' as name,
            p.prosecdef as definer, p.proconfig as config
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = any ($1) and p.prokind = 'f'`, [schemas])).rows;

  const colsOf = (t: string) => columns.filter((c) => c.table === t);
  const trigFuncsOf = (t: string) => new Set(triggers.filter((x) => x.table === t).map((x) => x.func));
  const appliesToAuthenticated = (p: PolicyRow) => p.roles.includes('authenticated') || p.roles.includes('public');

  for (const t of tables) {
    const fq = `${t.schema}.${t.name}`;
    const cols = colsOf(fq);
    const names = new Set(cols.map((c) => c.column));
    const tablePolicies = policies.filter((p) => p.table === fq);

    if (!t.rls) add('rls_disabled', fq, 'ENABLE ROW LEVEL SECURITY is missing');

    if (exposed.includes(t.schema)) {
      for (const cmd of ['SELECT', 'INSERT', 'UPDATE'] as const) {
        if (!tablePolicies.some((p) => (p.cmd === cmd || p.cmd === 'ALL') && appliesToAuthenticated(p))) {
          add('missing_policy', fq, `no ${cmd} policy for authenticated`);
        }
      }
      for (const p of tablePolicies.filter(appliesToAuthenticated)) {
        if (!`${p.qual ?? ''} ${p.with_check ?? ''}`.includes('authz.')) {
          add('policy_without_authz', fq, `policy ${p.name} does not go through an authz.* function`);
        }
      }
    }

    for (const p of tablePolicies) {
      if (p.cmd === 'DELETE' || p.cmd === 'ALL') add('delete_policy', fq, `policy ${p.name} (${p.cmd}) allows deletes; deletes are soft`);
    }

    for (const g of grants.filter((x) => x.table === fq)) {
      if (g.privilege === 'DELETE' || g.privilege === 'TRUNCATE') add('delete_grant', fq, `${g.grantee} has ${g.privilege}`);
      if (g.grantee === 'anon' && !(fq in config.anonReadable)) add('anon_grant', fq, `anon has ${g.privilege} but the table is not public`);
      if (g.grantee === 'anon' && g.privilege !== 'SELECT') add('anon_write', fq, `anon has ${g.privilege}`);
    }

    if (!(fq in config.auditExempt) && !trigFuncsOf(fq).has('audit.tg_row_change')) {
      add('missing_audit_trigger', fq, 'no audit.tg_row_change trigger');
    }

    if (names.has('district_id') && !(fq in config.districtConfigTables)) {
      const override = config.geoPathOverrides[fq];
      const pathColumn = override?.pathColumn ?? 'geo_path';
      const expected = STANDARD_DISTRICT_COLUMNS
        .filter((c) => !(override && c === 'geo_path'))
        .filter((c) => !(override && !override.geoUnitIdColumn && c === 'geo_unit_id'));
      for (const c of [...expected, pathColumn]) {
        if (!names.has(c)) add('district_columns', fq, `district table lacks standard column ${c}`);
      }
      if (!(fq in config.nullableDistrict) && !cols.find((c) => c.column === 'district_id')?.not_null) add('district_columns', fq, 'district_id must be NOT NULL');
      const geoTrigger = override?.trigger ?? 'geo.tg_set_geo_path';
      if (!trigFuncsOf(fq).has(geoTrigger)) add('missing_geo_path_trigger', fq, `no ${geoTrigger} trigger`);
    }

    if (!t.comment) add('missing_comment', fq, 'table has no COMMENT ON');
    for (const c of cols) if (!c.comment) add('missing_comment', fq, `column ${c.column} has no COMMENT ON`);
  }

  for (const f of functions) {
    if (f.definer && !(f.config ?? []).some((s) => s.startsWith('search_path='))) {
      add('definer_search_path', f.name, 'SECURITY DEFINER function without a pinned search_path');
    }
  }

  for (const key of [...Object.keys(config.anonReadable), ...Object.keys(config.auditExempt),
    ...Object.keys(config.districtConfigTables), ...Object.keys(config.nullableDistrict), ...Object.keys(config.geoPathOverrides)]) {
    if (!tables.some((t) => `${t.schema}.${t.name}` === key)) add('stale_exception', key, 'exception for a table that does not exist');
  }
  return v;
}
