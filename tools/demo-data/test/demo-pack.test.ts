import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite, Transaction } from '@electric-sql/pglite';
import { freshDatabase } from '@serp/db-harness';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { demoDir, generateDemo, limitedDistricts } from '../src/generate.ts';
import { DELETE_ORDER } from '../src/remove.ts';

/**
 * The demo data pack against the real migrations and seeds in PGlite (ADR-20): load, the portal screens' main functions
 * as demo users, idempotent reload (no row and no audit event written), removal (zero demo rows; non-demo rows survive)
 * and its safety stops. Districts and units come from configuration, never from a literal.
 */

let db: PGlite;
const load = readFileSync(join(demoDir, 'load.sql'), 'utf8');
const remove = readFileSync(join(demoDir, 'remove.sql'), 'utf8');

interface District { id: string; code: string; lgd: string; hasRef: boolean; mandal: string; full: boolean }
let districts: District[] = [];
const users: Record<string, string> = {};

const count = async (sql: string, params: unknown[] = []) => Number((await db.query<{ n: number | string }>(sql, params)).rows[0]?.n ?? 0);

async function run(sql: string, settings: Record<string, string> = {}): Promise<void> {
  await db.transaction(async (tx) => {
    for (const [k, v] of Object.entries(settings)) await tx.query('select set_config($1, $2, true)', [k, v]);
    await tx.exec(sql);
  });
}

async function as<T>(user: string, fn: (tx: Transaction) => Promise<T>): Promise<T> {
  return db.transaction(async (tx) => {
    await tx.query(`select set_config('request.jwt.claims', $1, true), set_config('role', 'authenticated', true)`,
      [JSON.stringify({ sub: users[user], role: 'authenticated', aal: 'aal2' })]);
    return fn(tx);
  });
}
const json = async (tx: Transaction, sql: string, params: unknown[]) => (await tx.query<{ r: unknown }>(sql, params)).rows[0]?.r as Record<string, unknown> | null;

async function createUser(key: string, roleKey: string, district: string | null, scope: string | null = null): Promise<void> {
  const id = randomUUID();
  users[key] = id;
  await db.query(`insert into auth.users (id, email, aud, role) values ($1, $2, 'authenticated', 'authenticated')`, [id, `${key}@test.invalid`]);
  await db.query(`insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id)
                  select $1, r.id, $2, $3 from iam.roles r where r.key = $4 and r.district_id is null`, [id, district, scope, roleKey]);
}

/** Demo rows per table (source_system = demo), plus their row versions: equal before and after a reload. */
async function demoSnapshot(): Promise<Record<string, string>> {
  const out: Record<string, string> = {};
  for (const t of DELETE_ORDER) {
    const r = (await db.query<{ n: string; v: string }>(`select count(*)::text as n, coalesce(sum(row_version), 0)::text as v from ${t} where source_system = 'demo'`)).rows[0]!;
    out[t] = `${r.n}/${r.v}`;
  }
  out['audit.events'] = String(await count('select count(*) as n from audit.events'));
  out['settings'] = String(await count(`select count(*) as n from core.settings where key = 'demo.data.present' and value = 'true'::jsonb`));
  out['programme_districts'] = String(await count(`select count(*) as n from proj.programme_districts where settings ? 'demo_source_record_id'`));
  return out;
}

async function demoRowsLeft(): Promise<number> {
  const tables = (await db.query<{ s: string; t: string }>(
    `select c.table_schema as s, c.table_name as t from information_schema.columns c
       join information_schema.tables x on x.table_schema = c.table_schema and x.table_name = c.table_name and x.table_type = 'BASE TABLE'
      where c.column_name = 'source_system' and c.table_schema not in ('audit', 'pg_catalog', 'information_schema')`)).rows;
  let n = 0;
  for (const { s, t } of tables) n += await count(`select count(*) as n from "${s}"."${t}" where source_system = 'demo'`);
  return n;
}

beforeAll(async () => {
  db = await freshDatabase({ seed: true, cache: true });
  districts = (await db.query<District>(
    `select d.id, d.code, d.lgd_code as lgd,
            exists (select 1 from proj.aggregate_reports r where r.district_id = d.id and r.trust_level = 'reference') as "hasRef",
            (select g.id from geo.geo_units g where g.district_id = d.id and g.level = 'mandal' and g.valid_to is null
              order by g.lgd_code, g.code limit 1) as mandal
       from core.districts d where d.status = 'pilot' order by d.lgd_code`)).rows.map((d) => ({ ...d, full: !limitedDistricts().has(d.lgd) }));
  // Staff of both pilots (assignments of demo projects go only to people who already hold a role in the district).
  await createUser('pd1', 'project_director', districts[0]!.id);
  await createUser('dpm1', 'dpm', districts[0]!.id);
  await createUser('apm1', 'apm', districts[0]!.id, districts[0]!.mandal);
  await createUser('pd2', 'project_director', districts[1]!.id);
  // A pre-existing REAL record that must survive everything.
  await db.query(`insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, source_system)
                  values ($1, $2, 'ms', 'Real mandal samakhya (test)', 'portal')`, [districts[0]!.id, districts[0]!.mandal]);
}, 300_000);

afterAll(async () => {
  await db?.close();
});

describe('generated files', () => {
  it('are up to date with the generator (pnpm demo:check)', () => {
    for (const f of generateDemo().files) expect(readFileSync(join(demoDir, f.name), 'utf8'), f.name).toBe(f.content);
  });
  it('carry no personal identifiers: no phone numbers, no 12-digit (Aadhaar-like) or long account-like numbers', () => {
    const code = load.split('\n').filter((l) => !l.trimStart().startsWith('--')).join('\n');
    expect(code).not.toMatch(/contact_phone[^_]/);
    expect(code).not.toMatch(/(?<![0-9a-f-])[0-9]{10,}(?![0-9a-f-])/);
    expect(code).not.toMatch(/aadhaar|account_no|ifsc/i);
  });
  it('uses only RFC 4122 UUIDs (the portal validates ids strictly)', () => {
    const ids = [...load.matchAll(/'([0-9a-f-]{36})'::uuid/g)].map((m) => m[1]!);
    expect(ids.length).toBeGreaterThan(500);
    expect(ids.filter((x) => !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(x))).toEqual([]);
  });
});

describe('load', () => {
  beforeAll(async () => {
    expect(districts.length).toBe(2);
    await run(load);
  }, 300_000);

  it('writes the pack for every configured district, labelled demo, in the district scope', async () => {
    expect(districts.some((d) => !d.full)).toBe(true);
    expect(districts.some((d) => d.full)).toBe(true);
    for (const d of districts) {
      const n = (sql: string) => count(sql, [d.id]);
      const full = (a: number, b: number) => (d.full ? a : b);
      expect(await n(`select count(*) as n from inst.institutions where district_id = $1 and source_system = 'demo'`), d.code).toBe(full(71, 60));
      expect(await n(`select count(*) as n from inst.institutions where district_id = $1 and source_system = 'demo' and name_en not ilike 'demo%'`)).toBe(0);
      expect(await n(`select count(*) as n from inst.institutions where district_id = $1 and source_system = 'demo' and type_code in ('zs', 'ms', 'fpo', 'fpg')`)).toBe(full(11, 0));
      expect(await n(`select count(*) as n from inst.institutions where district_id = $1 and source_system = 'demo' and trust_level = 'verified'`)).toBeGreaterThan(5);
      expect(await n(`select count(*) as n from inst.shg_details where district_id = $1 and source_system = 'demo' and members_count is not null`)).toBe(40);
      expect(await n(`select count(*) as n from chc.centres where district_id = $1 and source_system = 'demo'`)).toBe(full(2, 0));
      expect(await n(`select count(*) as n from chc.bookings where district_id = $1 and source_system = 'demo'`)).toBe(full(28, 0));
      expect(await n(`select count(*) as n from chc.bookings where district_id = $1 and requester_name is not null and requester_name <> 'Sample hirer'`)).toBe(0);
      expect(await n(`select count(*) as n from ifc.clusters where district_id = $1 and source_system = 'demo' and linked_fpo_institution_id is not null`)).toBe(full(2, 0));
      expect(await n(`select count(*) as n from ifc.lsc_services where district_id = $1 and source_system = 'demo'`)).toBe(full(8, 0));
      expect(await n(`select count(*) as n from proj.projects where district_id = $1 and source_system = 'demo'`)).toBe(4);
      expect(await n(`select count(*) as n from proj.projects where district_id = $1 and source_system = 'demo' and programme_id is not null`)).toBe(full(3, 0));
      expect(await n(`select count(*) as n from proj.units where district_id = $1 and source_system = 'demo'`)).toBe(21);
      expect(await n(`select count(*) as n from proj.events where district_id = $1 and source_system = 'demo' and review_state = 'pending'`)).toBe(6);
      expect(await n(`select count(*) as n from proj.milestones where district_id = $1 and source_system = 'demo' and delay_reason_code is not null and actual_on > planned_on`)).toBeGreaterThan(0);
      expect(await n(`select count(*) as n from proj.legs where district_id = $1 and source_system is distinct from 'demo'`)).toBe(0);
      expect(await n(`select count(*) as n from proj.assignments where district_id = $1 and source_system = 'demo'`)).toBeGreaterThan(0);
      expect(await n(`select count(*) as n from proj.links where district_id = $1 and role = 'enterprise_shg' and source_system = 'demo'`)).toBe(16);
      expect(await n(`select count(*) as n from proj.targets where district_id = $1 and source_system = 'demo'`)).toBe(full(14, 0));
      expect(await n(`select count(*) as n from proj.targets where district_id = $1 and source_system = 'demo' and trust_level = 'verified'`)).toBe(full(7, 0));
      expect(await n(`select count(*) as n from proj.programme_districts where district_id = $1 and settings ? 'demo_source_record_id'`)).toBe(full(6, 0));
      expect(await n(`select count(*) as n from mkt.lots where district_id = $1 and source_system = 'demo'`)).toBe(4);
      expect(await n(`select count(*) as n from mkt.lots where district_id = $1 and source_system = 'demo' and status = 'published'`)).toBe(0);
      expect(await n(`select count(*) as n from mkt.enquiries where district_id = $1 and source_system = 'demo'`)).toBe(3);
      expect(await n(`select count(*) as n from mkt.lot_matches where district_id = $1 and source_system = 'demo'`)).toBe(3);
      expect(await n(`select count(*) as n from exchange.import_batches where district_id = $1 and source_system = 'demo' and status = 'committed'`)).toBe(1);
      expect(await n(`select count(*) as n from core.settings where district_id = $1 and key = 'demo.data.present' and value = 'true'::jsonb`)).toBe(1);
      // No demo dashboard figure anywhere: real or SERP reference figures are the only ones.
      expect(await n(`select count(*) as n from proj.aggregate_reports where district_id = $1 and source_system = 'demo'`)).toBe(0);
    }
    expect(await count(`select count(*) as n from mkt.commodities where source_system = 'demo'`)).toBe(3);
  });

  it('links demo rows only to demo records (never to a real institution, centre or cluster)', async () => {
    const institutionRefs = [
      ['inst.institution_links', 'parent_id'], ['inst.institution_links', 'child_id'], ['proj.links', 'institution_id'],
      ['mkt.lot_producers', 'institution_id'], ['mkt.lot_matches', 'institution_id'], ['chc.centres', 'managed_by_institution_id'],
      ['ifc.clusters', 'linked_fpo_institution_id'],
    ];
    for (const [t, c] of institutionRefs) {
      expect(await count(`select count(*) as n from ${t} x join inst.institutions i on i.id = x.${c}
                            where x.source_system = 'demo' and i.source_system is distinct from 'demo'`), `${t}.${c}`).toBe(0);
    }
    expect(await count(`select count(*) as n from proj.links x join chc.centres c on c.id = x.chc_centre_id
                          where x.source_system = 'demo' and c.source_system is distinct from 'demo'`)).toBe(0);
    expect(await count(`select count(*) as n from proj.links x join ifc.clusters c on c.id = x.ifc_cluster_id
                          where x.source_system = 'demo' and c.source_system is distinct from 'demo'`)).toBe(0);
    const limited = districts.filter((d) => !d.full).map((d) => d.id);
    expect(await count(`select count(*) as n from proj.links where source_system = 'demo' and district_id = any($1::uuid[])
                          and object_type in ('programme', 'chc_centre', 'ifc_cluster')`, [limited])).toBe(0);
  });

  it('assigns projects only to people who hold a role in the district', async () => {
    expect(await count(`select count(*) as n from proj.assignments a where a.source_system = 'demo'
                          and not exists (select 1 from iam.user_assignments u where u.user_id = a.assignee_user_id and u.district_id = a.district_id)`)).toBe(0);
  });

  it('feeds the main function of every portal screen for a demo user', async () => {
    const pairs: [string, District][] = [['pd1', districts[0]!], ['pd2', districts[1]!], ['apm1', districts[0]!]];
    for (const [user, d] of pairs) {
      await as(user, async (tx) => {
        expect(await json(tx, 'select portal.demo_status($1) as r', [d.code]), user).toBe(true);
        const inst = await json(tx, 'select portal.inst_overview($1) as r', [d.code]);
        const shg = (inst!['types'] as { type_code: string; total: number }[]).find((t) => t.type_code === 'shg');
        expect(Number(shg?.total), `${user} SHGs`).toBeGreaterThan(0);
        const chc = await json(tx, 'select portal.chc_overview($1) as r', [d.code]);
        expect(Number((chc!['centres'] as { total: number }).total) > 0, `${user} centres`).toBe(d.full);
        const ifc = await json(tx, `select portal.ifc_overview($1, date_trunc('quarter', now() at time zone 'Asia/Kolkata')::date) as r`, [d.code]);
        expect(Number((ifc!['clusters'] as { total: number }).total) > 0, `${user} clusters`).toBe(d.full);
        const pipeline = await json(tx, `select portal.proj_pipeline($1, 'ent.women_entrepreneurs', null) as r`, [d.code]);
        expect(Number((pipeline!['totals'] as { units: number }).units), `${user} enterprises`).toBeGreaterThan(0);
        const projects = await json(tx, 'select portal.proj_overview($1) as r', [d.code]);
        // The APM sees the district-level projects and those of their own mandal only (RLS by place).
        expect(Number(projects!['projects']), `${user} projects`).toBe(user === 'apm1' ? 3 : 4);
        const market = await json(tx, 'select portal.mkt_overview($1) as r', [d.code]);
        if (user !== 'apm1') expect(Number((market!['enquiries'] as { total: number }).total), `${user} enquiries`).toBe(3);
        expect(Number((market!['lots'] as { total: number }).total), `${user} lots`).toBeGreaterThan(0);
      });
    }
    for (const [user, d] of [['pd1', districts[0]!], ['pd2', districts[1]!]] as [string, District][]) {
      await as(user, async (tx) => {
        const queue = (await tx.query('select * from portal.proj_review_queue($1)', [d.code])).rows;
        expect(queue.length, `${user} review queue`).toBe(6);
        const targets = (await tx.query('select * from portal.scheme_targets($1, null, null, null)', [d.code])).rows;
        expect(targets.length, `${user} targets`).toBe(d.full ? 14 : 0);
        const batches = (await tx.query<{ status: string }>('select * from portal.exchange_batches($1, null)', [d.code])).rows;
        expect(batches.map((b) => b.status), `${user} batches`).toEqual(['committed']);
        const values = (await tx.query<{ scope: string; source_system: string }>('select * from portal.dashboard_values($1)', [d.code])).rows;
        expect(values.filter((v) => v.source_system === 'demo').length, `${user} demo figures`).toBe(0);
      });
    }
  });

  it('is idempotent: a second load writes no row and no audit event', async () => {
    const before = await demoSnapshot();
    await run(load);
    expect(await demoSnapshot()).toEqual(before);
  }, 300_000);

  it('publishes one sample lot per district only when asked (serp.demo_with_public = on)', async () => {
    await run(load, { 'serp.demo_with_public': 'on' });
    const published = (await db.query<{ variety: string }>(`select variety from mkt.lots where source_system = 'demo' and status = 'published'`)).rows;
    expect(published.map((p) => p.variety)).toEqual(['Sample lot (demo)', 'Sample lot (demo)']);
  }, 300_000);
});

describe('remove', () => {
  it('stops, deleting nothing, when real data refers to a demo record', async () => {
    const d = districts[0]!;
    const vo = (await db.query<{ id: string; geo_unit_id: string }>(
      `select id, geo_unit_id from inst.institutions where district_id = $1 and source_system = 'demo' and type_code = 'vo' order by source_record_id limit 1`, [d.id])).rows[0]!;
    const shg = (await db.query<{ id: string }>(`insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, source_system)
      values ($1, $2, 'shg', 'Real SHG under a demo VO (test)', 'portal') returning id`, [d.id, vo.geo_unit_id])).rows[0]!;
    const link = (await db.query<{ id: string }>(`insert into inst.institution_links (district_id, parent_id, child_id, link_kind, source_system)
      values ($1, $2, $3, 'member_of', 'portal') returning id`, [d.id, vo.id, shg.id])).rows[0]!;
    const before = await demoSnapshot();
    await expect(run(remove)).rejects.toThrow(/real \(non-demo\) data refers to demo records/);
    expect(await demoSnapshot()).toEqual(before);
    // Detach (the operator's step), then the real SHG survives the removal below.
    await db.query('delete from inst.institution_links where id = $1', [link.id]);
    users['realShg'] = shg.id;
  }, 300_000);

  it('stops on rows staff added to demo records, and deletes them only with --include-showcase-edits', async () => {
    const centre = (await db.query<{ id: string; equipment_id: string; charge_unit: string }>(
      `select c.id, e.id as equipment_id from chc.centres c join chc.equipment e on e.centre_id = c.id
        where c.source_system = 'demo' order by c.source_record_id, e.source_record_id limit 1`)).rows[0]!;
    await db.query(`insert into chc.bookings (centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, charges, source_system)
                    select $1, $2, c.district_id, current_date - 1, 2, 'hour', 100, 'portal' from chc.centres c where c.id = $1`, [centre.id, centre.equipment_id]);
    await expect(run(remove)).rejects.toThrow(/staff added these rows to demo records/);
    expect(await count(`select count(*) as n from chc.bookings where source_system = 'portal'`)).toBe(1);
    await run(remove, { 'serp.demo_absorb_edits': 'on' });
    expect(await count(`select count(*) as n from chc.bookings where source_system = 'portal'`)).toBe(0);
  }, 300_000);

  it('leaves no demo row, no banner, no demo scheme enablement — and every real row', async () => {
    expect(await demoRowsLeft()).toBe(0);
    expect(await count(`select count(*) as n from core.settings where key = 'demo.data.present' and district_id is not null`)).toBe(0);
    expect(await count(`select count(*) as n from proj.programme_districts`)).toBe(0);
    expect(await count(`select count(*) as n from inst.institutions where name_en = 'Real mandal samakhya (test)'`)).toBe(1);
    expect(await count(`select count(*) as n from inst.institutions where id = $1`, [users['realShg']])).toBe(1);
    await as('pd1', async (tx) => {
      expect(await json(tx, 'select portal.demo_status($1) as r', [districts[0]!.code])).toBe(false);
    });
  });

  it('is idempotent: removing again finds nothing and changes nothing', async () => {
    const audit = await count('select count(*) as n from audit.events');
    await run(remove);
    expect(await count('select count(*) as n from audit.events')).toBe(audit);
  });
});
