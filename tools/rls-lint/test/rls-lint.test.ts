import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { PGlite } from '@electric-sql/pglite';
import { freshDatabase, paths } from '@serp/db-harness';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { exposedSchemas, lintDatabase, loadConfig } from '../src/lint.ts';

const config = loadConfig(resolve(dirname(fileURLToPath(import.meta.url)), '..', 'rls-lint.config.json'));
const exposed = exposedSchemas(paths.supabase);
let db: PGlite;

beforeAll(async () => {
  db = await freshDatabase({ seed: false });
}, 120_000);

afterAll(async () => {
  await db?.close();
});

describe('rls-lint', () => {
  it('reads the exposed schemas from supabase/config.toml', () => {
    expect(exposed).toEqual(expect.arrayContaining(['core', 'geo', 'iam']));
    expect(exposed).not.toContain('authz');
    expect(exposed).not.toContain('audit');
  });

  it('exposes public_site (anon read functions) but never content or analytics themselves (ADR-24)', () => {
    expect(exposed).toContain('public_site');
    expect(exposed).not.toContain('content');
    expect(exposed).not.toContain('analytics');
  });

  it('passes on the real migrations', async () => {
    expect(await lintDatabase(db, config, exposed)).toEqual([]);
  });

  it('flags a district table without RLS, policies, triggers, standard columns or comments', async () => {
    await db.exec(`
      create table core.bad_records (id uuid primary key, district_id uuid, name text);
      grant select, insert, update, delete on core.bad_records to authenticated;
      grant select on core.bad_records to anon;
    `);
    const rules = (await lintDatabase(db, config, exposed)).filter((v) => v.table === 'core.bad_records').map((v) => v.rule);
    expect(rules).toEqual(expect.arrayContaining([
      'rls_disabled', 'missing_policy', 'delete_grant', 'anon_grant', 'missing_audit_trigger',
      'district_columns', 'missing_geo_path_trigger', 'missing_comment',
    ]));
    await db.exec('drop table core.bad_records');
  });

  it('flags a policy that bypasses authz and a delete policy', async () => {
    await db.exec(`
      create table geo.loose (id uuid primary key);
      alter table geo.loose enable row level security;
      create policy loose_all on geo.loose for all to authenticated using (true);
    `);
    const rules = (await lintDatabase(db, config, exposed)).filter((v) => v.table === 'geo.loose').map((v) => v.rule);
    expect(rules).toEqual(expect.arrayContaining(['policy_without_authz', 'delete_policy']));
    await db.exec('drop table geo.loose');
  });

  it('flags a security-definer function without a pinned search_path', async () => {
    await db.exec(`create function authz.unsafe() returns boolean language sql security definer as $$ select true $$;`);
    const found = (await lintDatabase(db, config, exposed)).filter((v) => v.rule === 'definer_search_path');
    expect(found.map((v) => v.table)).toContain('authz.unsafe()');
    await db.exec('drop function authz.unsafe()');
  });
});
