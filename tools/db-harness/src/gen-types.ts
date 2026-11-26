import { readFileSync } from 'node:fs';
import type { PGlite } from '@electric-sql/pglite';
import { paths } from './paths.ts';

/**
 * Generates packages/db/src/database.types.ts from the catalog of a migrated PGlite database, in the same
 * shape as `supabase gen types typescript` (Database[schema].Tables[table].Row/Insert/Update/Relationships,
 * Views, Functions, Enums, CompositeTypes). Used until the Supabase CLI (Docker) is available; then
 * `supabase gen types typescript --local --schema core,geo,iam` replaces it (ADR-20).
 * Only schemas exposed through the API are emitted (supabase/config.toml [api].schemas).
 */

interface Col {
  table: string; kind: string; column: string; position: number; nullable: boolean; has_default: boolean;
  identity: string; generated: string; type_schema: string; type_name: string; type_type: string;
  elem_schema: string | null; elem_name: string | null; elem_type: string | null;
}
interface Rel { table: string; name: string; columns: string[]; ref_table: string; ref_columns: string[]; one_to_one: boolean }
interface EnumRow { schema: string; name: string; labels: string[] }
interface FnRow { schema: string; name: string; args: string | null; returns: string; returns_set: boolean }

export function exposedSchemasFromConfig(): string[] {
  const toml = readFileSync(paths.supabaseConfig, 'utf8');
  const api = /\[api\]([\s\S]*?)(?:\n\[|$)/.exec(toml)?.[1] ?? '';
  const list = /^\s*schemas\s*=\s*\[([^\]]*)\]/m.exec(api)?.[1] ?? '';
  return [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1] as string).filter((s) => s !== 'graphql_public');
}

const SCALAR: Record<string, string> = {
  uuid: 'string', text: 'string', varchar: 'string', bpchar: 'string', citext: 'string', name: 'string',
  date: 'string', timestamptz: 'string', timestamp: 'string', time: 'string', timetz: 'string', interval: 'string',
  int2: 'number', int4: 'number', int8: 'number', float4: 'number', float8: 'number', numeric: 'number', oid: 'number',
  bool: 'boolean', json: 'Json', jsonb: 'Json', ltree: 'string', bytea: 'string', inet: 'string',
};

function tsType(schema: string, name: string, typtype: string, enums: Set<string>): string {
  if (typtype === 'e') return enums.has(`${schema}.${name}`) ? `Database[${JSON.stringify(schema)}]["Enums"][${JSON.stringify(name)}]` : 'string';
  return SCALAR[name] ?? 'unknown';
}

const q = (s: string) => JSON.stringify(s);

export async function generateTypes(db: PGlite, schemas = exposedSchemasFromConfig()): Promise<string> {
  const cols = (await db.query<Col>(
    `select n.nspname || '.' || c.relname as table, c.relkind::text as kind, a.attname as column, a.attnum as position,
            not a.attnotnull as nullable, a.atthasdef as has_default, a.attidentity::text as identity, a.attgenerated::text as generated,
            tn.nspname as type_schema, t.typname as type_name, t.typtype::text as type_type,
            en.nspname as elem_schema, e.typname as elem_name, e.typtype::text as elem_type
       from pg_attribute a
       join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
       join pg_type t on t.oid = a.atttypid join pg_namespace tn on tn.oid = t.typnamespace
       left join pg_type e on e.oid = t.typelem and t.typcategory = 'A'
       left join pg_namespace en on en.oid = e.typnamespace
      where n.nspname = any ($1) and c.relkind in ('r', 'p', 'v', 'm') and not c.relispartition
        and a.attnum > 0 and not a.attisdropped
      order by 1, a.attnum`, [schemas])).rows;

  const rels = (await db.query<Rel>(
    `select n.nspname || '.' || c.relname as table, con.conname as name,
            array(select a.attname from unnest(con.conkey) with ordinality k(n, o)
                    join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k.n order by k.o)::text[] as columns,
            rn.nspname || '.' || rc.relname as ref_table,
            array(select a.attname from unnest(con.confkey) with ordinality k(n, o)
                    join pg_attribute a on a.attrelid = con.confrelid and a.attnum = k.n order by k.o)::text[] as ref_columns,
            exists (select 1 from pg_index i where i.indrelid = con.conrelid and (i.indisunique or i.indisprimary)
                     and i.indkey::int2[] @> con.conkey and i.indnkeyatts = array_length(con.conkey, 1)) as one_to_one
       from pg_constraint con
       join pg_class c on c.oid = con.conrelid join pg_namespace n on n.oid = c.relnamespace
       join pg_class rc on rc.oid = con.confrelid join pg_namespace rn on rn.oid = rc.relnamespace
      where con.contype = 'f' and n.nspname = any ($1)
      order by 1, 2`, [schemas])).rows;

  const enumRows = (await db.query<EnumRow>(
    `select n.nspname as schema, t.typname as name, array_agg(e.enumlabel order by e.enumsortorder)::text[] as labels
       from pg_type t join pg_enum e on e.enumtypid = t.oid join pg_namespace n on n.oid = t.typnamespace
      where n.nspname = any ($1) group by 1, 2 order by 1, 2`, [schemas])).rows;

  const fns = (await db.query<FnRow>(
    `select n.nspname as schema, p.proname as name, pg_get_function_arguments(p.oid) as args,
            format_type(p.prorettype, null) as returns, p.proretset as returns_set
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = any ($1) and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype
      order by 1, 2`, [schemas])).rows;

  const enums = new Set(enumRows.map((e) => `${e.schema}.${e.name}`));
  const colType = (c: Col) => c.elem_name
    ? `${tsType(c.elem_schema ?? '', c.elem_name, c.elem_type ?? 'b', enums)}[]`
    : tsType(c.type_schema, c.type_name, c.type_type, enums);
  const argType = (t: string) => {
    const base = t.replace(/\[\]$/, '').split('.').pop() ?? t;
    const mapped = SCALAR[base === 'text' || base === 'character varying' ? 'text' : base] ?? (base === 'boolean' ? 'boolean' : base === 'integer' ? 'number' : 'unknown');
    return t.endsWith('[]') ? `${mapped}[]` : mapped;
  };

  const out: string[] = [
    '// GENERATED FILE: do not edit by hand. Regenerate with `pnpm db:types`.',
    '// Source: PGlite catalog after applying supabase/migrations (tools/db-harness/src/gen-types.ts).',
    '// Shape matches `supabase gen types typescript`; replace with the CLI output once Docker is available (ADR-20).',
    '',
    'export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];',
    '',
    'export type Database = {',
  ];

  for (const schema of schemas) {
    const tables = [...new Set(cols.filter((c) => c.table.startsWith(`${schema}.`) && ['r', 'p'].includes(c.kind)).map((c) => c.table))];
    const views = [...new Set(cols.filter((c) => c.table.startsWith(`${schema}.`) && ['v', 'm'].includes(c.kind)).map((c) => c.table))];
    out.push(`  ${q(schema)}: {`);
    out.push('    Tables: {');
    if (tables.length === 0) out.push('      [_ in never]: never;');
    for (const table of tables) {
      const tcols = cols.filter((c) => c.table === table);
      const name = table.slice(schema.length + 1);
      out.push(`      ${q(name)}: {`);
      out.push('        Row: {');
      for (const c of tcols) out.push(`          ${q(c.column)}: ${colType(c)}${c.nullable ? ' | null' : ''};`);
      out.push('        };');
      out.push('        Insert: {');
      for (const c of tcols) {
        if (c.generated === 's') { out.push(`          ${q(c.column)}?: never;`); continue; }
        const optional = c.nullable || c.has_default || c.identity !== '';
        out.push(`          ${q(c.column)}${optional ? '?' : ''}: ${colType(c)}${c.nullable ? ' | null' : ''};`);
      }
      out.push('        };');
      out.push('        Update: {');
      for (const c of tcols) {
        if (c.generated === 's') { out.push(`          ${q(c.column)}?: never;`); continue; }
        out.push(`          ${q(c.column)}?: ${colType(c)}${c.nullable ? ' | null' : ''};`);
      }
      out.push('        };');
      const trels = rels.filter((r) => r.table === table);
      out.push('        Relationships: [');
      for (const r of trels) {
        const [refSchema, refTable] = r.ref_table.split('.') as [string, string];
        if (refSchema !== schema) continue; // like supabase gen types: same-schema relationships only (auth.users etc. excluded)
        out.push('          {');
        out.push(`            foreignKeyName: ${q(r.name)};`);
        out.push(`            columns: [${r.columns.map(q).join(', ')}];`);
        out.push(`            isOneToOne: ${r.one_to_one};`);
        out.push(`            referencedRelation: ${q(refTable)};`);
        out.push(`            referencedColumns: [${r.ref_columns.map(q).join(', ')}];`);
        out.push('          },');
      }
      out.push('        ];');
      out.push('      };');
    }
    out.push('    };');
    out.push('    Views: {');
    if (views.length === 0) out.push('      [_ in never]: never;');
    for (const view of views) {
      out.push(`      ${q(view.slice(schema.length + 1))}: {`);
      out.push('        Row: {');
      for (const c of cols.filter((x) => x.table === view)) out.push(`          ${q(c.column)}: ${colType(c)} | null;`);
      out.push('        };');
      out.push('        Relationships: [];');
      out.push('      };');
    }
    out.push('    };');
    out.push('    Functions: {');
    const sfns = fns.filter((f) => f.schema === schema);
    if (sfns.length === 0) out.push('      [_ in never]: never;');
    for (const f of sfns) {
      const args = (f.args ?? '').split(',').map((a) => a.trim()).filter(Boolean).map((a) => {
        const m = /^(\w+)\s+(.+?)(\s+DEFAULT\s+.*)?$/i.exec(a);
        return m ? `${q(m[1] as string)}${m[3] ? '?' : ''}: ${argType((m[2] as string).trim())}` : '';
      }).filter(Boolean);
      out.push(`      ${q(f.name)}: {`);
      out.push(`        Args: ${args.length ? `{ ${args.join('; ')} }` : 'Record<PropertyKey, never>'};`);
      out.push(`        Returns: ${argType(f.returns)}${f.returns_set ? '[]' : ''};`);
      out.push('      };');
    }
    out.push('    };');
    out.push('    Enums: {');
    const senums = enumRows.filter((e) => e.schema === schema);
    if (senums.length === 0) out.push('      [_ in never]: never;');
    for (const e of senums) out.push(`      ${q(e.name)}: ${e.labels.map(q).join(' | ')};`);
    out.push('    };');
    out.push('    CompositeTypes: {');
    out.push('      [_ in never]: never;');
    out.push('    };');
    out.push('  };');
  }
  out.push('};');
  out.push('');
  out.push('type PublicSchemaName = Exclude<keyof Database, "public" | "graphql_public">;');
  out.push('');
  out.push('/** Row type of a table: Tables<"geo", "geo_units">. */');
  out.push('export type Tables<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =');
  out.push('  Database[S]["Tables"][T] extends { Row: infer R } ? R : never;');
  out.push('export type TablesInsert<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =');
  out.push('  Database[S]["Tables"][T] extends { Insert: infer I } ? I : never;');
  out.push('export type TablesUpdate<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =');
  out.push('  Database[S]["Tables"][T] extends { Update: infer U } ? U : never;');
  out.push('export type Enums<S extends PublicSchemaName, E extends keyof Database[S]["Enums"]> = Database[S]["Enums"][E];');
  out.push('');
  return out.join('\n');
}
