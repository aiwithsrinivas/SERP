import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite, Transaction } from '@electric-sql/pglite';
import { freshDatabase } from '@serp/db-harness';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { demoDir, generateDemo, limitedDistricts } from '../src/generate.ts';
import { DELETE_ORDER } from '../src/remove.ts';
import { demoId } from '../src/sql.ts';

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
  // Field staff of the first pilot, as in the local stand-in (Wave 3: tasks, visits, reports, sync log).
  await createUser('crp1', 'crp', districts[0]!.id, districts[0]!.mandal);
  await createUser('ifc1', 'ifc_anchor', districts[0]!.id, districts[0]!.mandal);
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
      // No person on demo projects by default (owner decision 28-Nov-2026, #186); the assign mode below has them.
      expect(await n(`select count(*) as n from proj.assignments where district_id = $1`)).toBe(0);
      expect(await n(`select count(*) as n from proj.links where district_id = $1 and role = 'enterprise_shg' and source_system = 'demo'`)).toBe(16);
      expect(await n(`select count(*) as n from proj.targets where district_id = $1 and source_system = 'demo'`)).toBe(full(14, 0));
      expect(await n(`select count(*) as n from proj.targets where district_id = $1 and source_system = 'demo' and trust_level = 'verified'`)).toBe(full(7, 0));
      expect(await n(`select count(*) as n from proj.programme_districts where district_id = $1 and settings ? 'demo_source_record_id'`)).toBe(full(6, 0));
      expect(await n(`select count(*) as n from mkt.lots where district_id = $1 and source_system = 'demo'`)).toBe(4);
      expect(await n(`select count(*) as n from mkt.lots where district_id = $1 and source_system = 'demo' and status = 'published'`)).toBe(0);
      expect(await n(`select count(*) as n from mkt.enquiries where district_id = $1 and source_system = 'demo'`)).toBe(3);
      expect(await n(`select count(*) as n from mkt.lot_matches where district_id = $1 and source_system = 'demo'`)).toBe(3);
      expect(await n(`select count(*) as n from exchange.import_batches where district_id = $1 and source_system = 'demo' and status = 'committed'`)).toBe(2);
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

  it('writes the Wave 3 modules: tasks, field visits and reports, the sync log, products (full scope only)', async () => {
    const [d0, d1] = [districts[0]!, districts[1]!];
    const n = (sql: string, d: District) => count(sql, [d.id]);
    // Tasks in every district, by default (owner decision 28-Nov-2026) naming NO person: permission-group owners, no
    // watcher, escalations without a target, no milestone task (it needs its project owner), and inactive, so the daily
    // job leaves them alone.
    for (const d of [d0, d1]) {
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo'`, d), d.code).toBe(16);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and owner_user_id is null and owner_permission is not null and record_status = 'inactive'`, d)).toBe(16);
      expect(await n(`select count(*) as n from work.task_watchers where district_id = $1`, d)).toBe(0);
      expect(await n(`select count(*) as n from work.task_escalations where district_id = $1 and (cardinality(target_user_ids) > 0 or acknowledged_by is not null)`, d)).toBe(0);
      expect(await n(`select count(*) as n from work.task_reminders where district_id = $1 and (recipient_user_id is not null or sent_by is not null)`, d)).toBe(0);
    }
    const today = `(now() at time zone 'Asia/Kolkata')::date`;
    for (const d of [d0, d1]) {
      const statuses = (await db.query<{ status: string }>(`select distinct status from work.tasks where district_id = $1 and source_system = 'demo' order by 1`, [d.id])).rows.map((r) => r.status);
      expect(statuses, d.code).toEqual(['blocked', 'cancelled', 'done', 'in_progress', 'open']);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and status in ('open', 'in_progress') and due_on < ${today}`, d)).toBeGreaterThanOrEqual(2);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and status in ('open', 'in_progress') and due_on = ${today}`, d)).toBeGreaterThanOrEqual(2);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and status in ('open', 'in_progress') and due_on between ${today} + 1 and ${today} + 7`, d)).toBeGreaterThanOrEqual(3);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and project_id is not null`, d)).toBeGreaterThanOrEqual(2);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and form_key is not null`, d)).toBe(3);
      expect(await n(`select count(*) as n from work.task_templates where district_id = $1 and source_system = 'demo' and not enabled and title_en like 'Demo template (sample)%'`, d)).toBe(2);
      expect(await n(`select count(*) as n from work.task_reminders where district_id = $1 and source_system = 'demo'`, d)).toBe(9);
      expect(await n(`select count(*) as n from work.task_escalations where district_id = $1 and source_system = 'demo'`, d)).toBe(4);
      expect(await n(`select count(*) as n from work.task_events e join work.tasks t on t.id = e.task_id where t.district_id = $1 and t.source_system = 'demo' and e.source_system is distinct from 'demo'`, d)).toBe(0);
      expect(await n(`select count(*) as n from exchange.import_rows r join exchange.import_batches b on b.id = r.batch_id where b.district_id = $1 and b.template_code = 'proj.women_entrepreneur' and r.target_row_version = -1`, d)).toBe(5);
      expect(await n(`select count(*) as n from field.evidence where district_id = $1`, d)).toBe(0);
    }
    // The two configuration examples stay platform rows, disabled.
    expect(await count(`select count(*) as n from work.task_templates where district_id is null and is_example and not enabled`)).toBe(2);
    // A form task closed by its sample report.
    expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and status = 'done' and completed_by_ref like 'field.reports:%'`, d0)).toBe(1);

    // Field visits and reports: only where a report sender exists (the first pilot); every workflow state.
    expect(await n(`select count(*) as n from field.visits where district_id = $1 and source_system = 'demo'`, d0)).toBe(8);
    expect(await n(`select count(*) as n from field.visits where district_id = $1 and latitude is not null`, d0)).toBe(0);
    const states = (await db.query<{ status: string; version: number; n: string }>(
      `select status, version, count(*)::text as n from field.reports where district_id = $1 and source_system = 'demo' group by 1, 2 order by 1, 2`, [d0.id])).rows;
    expect(states.map((r) => `${r.status}:v${r.version}:${r.n}`)).toEqual(['accepted:v1:3', 'draft:v1:2', 'returned:v1:1', 'submitted:v1:1', 'submitted:v2:1']);
    expect(await n(`select count(*) as n from field.reports where district_id = $1 and source_system = 'demo' and status = 'returned' and review_note is not null`, d0)).toBe(1);
    expect(await n(`select count(*) as n from field.reports where district_id = $1 and reviewed_by is not null`, d0)).toBe(0);
    expect(await n(`select count(*) as n from field.report_links where district_id = $1 and source_system = 'demo'`, d0)).toBe(3);
    expect(await n(`select count(*) as n from data.form_submissions where district_id = $1 and source_system = 'demo'`, d0)).toBe(9);
    // The history is the pack's own (tagged) and no review step names a person as its actor.
    expect(await n(`select count(*) as n from field.report_events e join field.reports r on r.id = e.report_id where r.district_id = $1 and e.source_system is distinct from 'demo'`, d0)).toBe(0);
    expect(await n(`select count(*) as n from field.report_events where district_id = $1 and source_system = 'demo'`, d0)).toBe(14);
    expect(await n(`select count(*) as n from field.report_events where district_id = $1 and kind in ('accepted', 'returned') and actor_id is not null`, d0)).toBe(0);
    expect(await n(`select count(*) as n from field.reports where district_id = $1`, d1)).toBe(0);
    // The sync log: three phones, one beyond the stale threshold; none where no field user exists.
    expect(await n(`select count(*) as n from field.sync_log where district_id = $1 and source_system = 'demo'`, d0)).toBe(11);
    expect(await n(`select count(distinct device_id) as n from field.sync_log where district_id = $1 and source_system = 'demo'`, d0)).toBe(3);
    expect(await n(`select count(*) as n from field.sync_log where district_id = $1`, d1)).toBe(0);
    // Products: only in the full-scope district; drafts labelled sample, price on some, never linked to a real institution.
    const full = districts.find((d) => d.full)!;
    const limited = districts.find((d) => !d.full)!;
    expect(await n(`select count(*) as n from content.products where district_id = $1 and source_system = 'demo'`, full)).toBe(8);
    expect(await n(`select count(*) as n from content.products where district_id = $1 and source_system = 'demo' and status = 'draft' and name_en like 'Demo product — %(sample)'`, full)).toBe(8);
    expect(await n(`select count(*) as n from content.products where district_id = $1 and source_system = 'demo' and price_inr is not null`, full)).toBe(5);
    expect(await n(`select count(distinct category) as n from content.products where district_id = $1 and source_system = 'demo'`, full)).toBe(8);
    expect(await n(`select count(*) as n from content.products where district_id = $1`, limited)).toBe(0);
    expect(await count(`select count(*) as n from content.products p join inst.institutions i on i.id = p.producer_institution_id
                          where p.source_system = 'demo' and i.source_system is distinct from 'demo'`)).toBe(0);
  });

  it('shows the Wave 3 rows on the portal screens of demo users (tasks through their groups)', async () => {
    const d = districts[0]!;
    await as('dpm1', async (tx) => {
      const mine = (await tx.query<{ my_part: string; bucket: string; owner_user_id: string | null; escalation_level: number }>(`select * from portal.work_tasks($1, 'mine', null)`, [d.code])).rows;
      // dpm1 holds work.escalation.receive district-wide: the group tasks of the lead and the field supervisor are theirs.
      expect(mine.length, 'dpm1 group tasks').toBeGreaterThanOrEqual(11);
      expect(mine.every((t) => t.my_part === 'owner' && t.owner_user_id === null), 'dpm1: group-owned only').toBe(true);
      for (const bucket of ['overdue', 'today', 'week', 'blocked', 'done']) expect(mine.some((t) => t.bucket === bucket), `dpm1 ${bucket}`).toBe(true);
      expect(mine.some((t) => t.escalation_level > 0), 'escalation level shown on the cards').toBe(true);
      const inbox = (await tx.query<{ kind: string }>('select * from portal.work_inbox($1)', [d.code])).rows;
      // Escalations have no target by default, so nobody's inbox lists them; reminders go to the owner group.
      expect(inbox.filter((i) => i.kind === 'escalation').length, 'dpm1 escalations').toBe(0);
      expect(inbox.some((i) => i.kind === 'reminder'), 'dpm1 reminders (group)').toBe(true);
      const team = (await tx.query(`select * from portal.work_tasks($1, 'team', null)`, [d.code])).rows;
      expect(team.length, 'team board').toBeGreaterThanOrEqual(15);
      const templates = (await tx.query<{ is_example: boolean; enabled: boolean }>('select * from portal.work_templates($1, null)', [d.code])).rows;
      expect(templates.filter((t) => !t.is_example && !t.enabled).length, 'demo templates').toBe(2);
      const monitor = (await tx.query<{ stale: boolean; device_id: string | null }>('select * from portal.fieldapp_sync_monitor($1)', [d.code])).rows.filter((r) => r.device_id);
      expect(monitor.length, 'sync monitor phones').toBe(3);
      expect(monitor.filter((r) => r.stale).length, 'stale phones').toBe(1);
    });
    await as('apm1', async (tx) => {
      const overview = await json(tx, 'select portal.work_overview($1) as r', [d.code]);
      const mine = overview!['mine'] as Record<string, number>;
      for (const k of ['overdue', 'today', 'week', 'blocked']) expect(Number(mine[k]), `apm1 ${k}`).toBeGreaterThanOrEqual(1);
      const queue = (await tx.query<{ version: number }>(`select * from portal.field_reports($1, null, 'review')`, [d.code])).rows;
      expect(queue.map((r) => r.version).sort(), 'apm1 review queue').toEqual([1, 2]);
      const field = await json(tx, 'select portal.field_overview($1) as r', [d.code]);
      expect(Number(field!['to_review']), 'apm1 to review').toBe(2);
      const ifc = (await tx.query<{ id: string }>(`select r.id from portal.field_reports($1, null, 'all') r where r.kind = 'ifc_consolidated'`, [d.code])).rows[0]!;
      const detail = await json(tx, 'select portal.field_report($1, $2) as r', [d.code, ifc.id]);
      expect((detail!['links'] as unknown[]).length, 'IFC pulls in').toBe(3);
      expect((detail!['figures'] as unknown[]).length, 'IFC figures').toBeGreaterThan(0);
    });
    await as('pd1', async (tx) => {
      const esc = (await tx.query<{ kind: string }>('select * from portal.work_inbox($1)', [d.code])).rows.filter((i) => i.kind === 'escalation');
      expect(esc.length, 'pd1 escalations').toBe(0);
    });
    await as('ifc1', async (tx) => {
      // The recorded reporter can open every sample report (they hold field.report.read).
      const mine = (await tx.query<{ id: string; status: string }>(`select * from portal.field_reports($1, null, 'mine')`, [d.code])).rows;
      expect(mine.length, 'ifc1 reports').toBe(8);
      for (const r of mine) expect(await json(tx, 'select portal.field_report($1, $2) as r', [d.code, r.id]), r.status).not.toBeNull();
    });
    await as('crp1', async (tx) => {
      const mine = (await tx.query<{ form_key: string | null; bucket: string }>(`select * from portal.work_tasks($1, 'mine', null)`, [d.code])).rows;
      // Group field.report.create over the crp's mandal: the field staff's and the report sender's tasks.
      expect(mine.length, 'crp1 tasks (field app Today)').toBe(4);
      expect(mine.some((t) => t.form_key !== null) && mine.some((t) => t.bucket === 'today'), 'crp1: a form task and one due today').toBe(true);
      const visits = (await tx.query('select * from portal.field_visits($1, null)', [d.code])).rows;
      expect(visits.length, 'crp1 visits').toBe(2);
    });
    const full = districts.find((x) => x.full)!;
    await as(full.id === districts[1]!.id ? 'pd2' : 'pd1', async (tx) => {
      const products = (await tx.query<{ status: string }>('select * from portal.products($1, null)', [full.code])).rows;
      expect(products.map((p) => p.status), 'products').toEqual(Array(8).fill('draft'));
    });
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
        const batches = (await tx.query<{ status: string; template_code: string }>('select * from portal.exchange_batches($1, null)', [d.code])).rows;
        expect(batches.map((b) => b.status), `${user} batches`).toEqual(['committed', 'committed']);
        expect(batches.map((b) => b.template_code).sort(), `${user} batch templates`).toEqual(['inst.shg', 'proj.women_entrepreneur']);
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

  it('reconciles a database loaded with the earlier pack: its person assignments go, the job reminds nobody about demo data', async () => {
    const d = districts[0]!;
    // The earlier pack (#186) assigned an owner and a reviewer to each demo project: the same tags and ids.
    const projects = (await db.query<{ id: string; source_record_id: string }>(
      `select id, source_record_id from proj.projects where district_id = $1 and source_system = 'demo' order by source_record_id`, [d.id])).rows;
    for (const p of projects) {
      const k = p.source_record_id.slice('demo:'.length + d.lgd.length + 1);
      for (const [role, user] of [['owner', 'dpm1'], ['reviewer', 'pd1']] as const) {
        await db.query(`insert into proj.assignments (id, project_id, district_id, assignee_user_id, role, valid_from, note, source_system, source_record_id)
                        values ($1, $2, $3, $4, $5, (now() at time zone 'Asia/Kolkata')::date - 30, 'Sample data for demonstration', 'demo', $6)`,
          [demoId(`${d.lgd}:${k}:as:${role}`), p.id, d.id, users[user], role, `demo:${d.lgd}:${k}:as:${role}`]);
      }
    }
    // A real assignment staff added to a demo project must survive (it is not demo data).
    const real = (await db.query<{ id: string }>(`insert into proj.assignments (project_id, district_id, assignee_user_id, role, valid_from, source_system)
      values ($1, $2, $3, 'reviewer', (now() at time zone 'Asia/Kolkata')::date, 'portal') returning id`, [projects[0]!.id, d.id, users['apm1']])).rows[0]!;
    // The daily job then makes person-owned milestone tasks for the demo projects, and reminds them.
    await db.query('select work.run_due(now())');
    const activeJobTasks = `select count(*) as n from work.tasks t join proj.milestones m on m.id = t.source_id
                             where t.source_system = 'platform' and t.source_type = 'milestone' and m.source_system = 'demo' and t.record_status = 'active'`;
    expect(await count(activeJobTasks), 'job tasks before the reload').toBeGreaterThan(0);
    // A default-mode reload: no person assignment on demo projects, no active job task for demo records.
    await run(load);
    expect(await count(`select count(*) as n from proj.assignments a join proj.projects p on p.id = a.project_id
                          where p.source_system = 'demo' and a.source_system = 'demo'`)).toBe(0);
    expect(await count(`select count(*) as n from proj.assignments where id = $1`, [real.id]), 'real assignment kept').toBe(1);
    expect(await count(activeJobTasks), 'job tasks after the reload').toBe(0);
    // The next run of the job writes nothing more for demo records.
    const jobRows = `select (select count(*) from work.tasks where source_system = 'platform')
                          + (select count(*) from work.task_reminders where source_system = 'platform' and on_date = (now() at time zone 'Asia/Kolkata')::date + 1)
                          + (select count(*) from work.task_escalations where source_system = 'platform') as n`;
    const before = await count(jobRows);
    await db.query(`select work.run_due(now() + interval '1 day')`);
    expect(await count(jobRows), 'the job writes nothing for demo records').toBe(before);
    // Idempotent: a further reload writes no row and no audit event.
    const snap = await demoSnapshot();
    await run(load);
    expect(await demoSnapshot()).toEqual(snap);
    // Cleanup: the real assignment is the operator's business (it would be a showcase edit at removal).
    await db.query('delete from proj.assignments where id = $1', [real.id]);
  }, 300_000);

  it('publishes one sample lot per district only when asked (serp.demo_with_public = on)', async () => {
    await run(load, { 'serp.demo_with_public': 'on' });
    const published = (await db.query<{ variety: string }>(`select variety from mkt.lots where source_system = 'demo' and status = 'published'`)).rows;
    expect(published.map((p) => p.variety)).toEqual(['Sample lot (demo)', 'Sample lot (demo)']);
    // Two sample products of the full-scope district, the producer consent recorded (demo), on the public pages.
    const full = districts.find((d) => d.full)!;
    expect(await count(`select count(*) as n from content.products where source_system = 'demo' and status = 'published' and district_id = $1
                          and producer_consent_recorded_at is not null and name_en like '%(sample)'`, [full.id])).toBe(2);
    expect(await count(`select count(*) as n from content.products where source_system = 'demo' and status = 'published'`)).toBe(2);
    const pub = await db.transaction(async (tx) => {
      await tx.query(`select set_config('role', 'anon', true)`);
      return (await tx.query<{ name_en: string }>('select * from public_site.products($1)', [full.code])).rows;
    });
    expect(pub.length, 'public products').toBe(2);
    expect(pub.every((p) => p.name_en.endsWith('(sample)')), 'public names labelled sample').toBe(true);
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

  it('stops on a real task waiting for a demo task and on a real report about a demo visit', async () => {
    const d = districts[0]!;
    const demoTask = (await db.query<{ id: string }>(`select id from work.tasks where district_id = $1 and source_system = 'demo' and status = 'open' order by source_record_id limit 1`, [d.id])).rows[0]!;
    const realTask = (await db.query<{ id: string }>(`insert into work.tasks (district_id, geo_unit_id, title_en, owner_user_id, due_on, waits_for_task_id, source_system)
      select $1, g.id, 'Real task waiting for a demo task (test)', $2, (now() at time zone 'Asia/Kolkata')::date + 3, $3, 'portal'
        from geo.geo_units g where g.district_id = $1 and g.level = 'district' returning id`, [d.id, users['dpm1'], demoTask.id])).rows[0]!;
    const visit = (await db.query<{ id: string; geo_unit_id: string }>(`select id, geo_unit_id from field.visits where district_id = $1 and source_system = 'demo' order by source_record_id limit 1`, [d.id])).rows[0]!;
    const sub = (await db.query<{ id: string }>(`insert into data.form_submissions (form_version_id, form_key, form_version, district_id, geo_unit_id, answers, state, source_system)
      select v.id, v.form_key, v.version, $1, $2, '{"meeting_held": true}'::jsonb, 'draft', 'portal' from config.form_versions v
       where v.form_key = 'field.visit_note_sample' and v.status = 'published' order by v.version desc limit 1 returning id`, [d.id, visit.geo_unit_id])).rows[0]!;
    const report = (await db.query<{ id: string }>(`insert into field.reports (district_id, geo_unit_id, kind, form_key, form_submission_id, reporter_id, period_start, period_end, status, visit_id, source_system)
      values ($1, $2, 'field_report', 'field.visit_note_sample', $3, $4, (now() at time zone 'Asia/Kolkata')::date, (now() at time zone 'Asia/Kolkata')::date, 'draft', $5, 'portal')
      returning id`, [d.id, visit.geo_unit_id, sub.id, users['crp1'], visit.id])).rows[0]!;
    const before = await demoSnapshot();
    const stop = run(remove);
    await expect(stop).rejects.toThrow(/real \(non-demo\) data refers to demo records/);
    await expect(stop).rejects.toThrow(/work\.tasks\.waits_for_task_id/);
    await expect(stop).rejects.toThrow(/field\.reports\.visit_id/);
    expect(await demoSnapshot()).toEqual(before);
    // Detach both (the operator's step); the real task and the real report survive the removal below.
    await db.query('update work.tasks set waits_for_task_id = null where id = $1', [realTask.id]);
    await db.query('update field.reports set visit_id = null where id = $1', [report.id]);
    users['realTask'] = realTask.id;
    users['realReport'] = report.id;
  }, 300_000);

  it('the daily task job leaves the demo tasks alone; what it writes for demo projects goes with them (derived rows)', async () => {
    const d = districts[0]!;
    const task = (n: string) => `demo:${d.lgd}:task:${n}`;
    // What the job WOULD do to a group-owned demo task if it were active (rolled back): remind the owner group and climb
    // the ladder to real people. That is why demo tasks are loaded inactive (#418).
    const wouldBe = await db.transaction(async (tx) => {
      await tx.query(`update work.tasks set record_status = 'active' where source_record_id in ($1, $2)`, [task('01'), task('11')]);
      await tx.query('select work.run_due(now())');
      const r = (await tx.query<{ reminders: string; targets: string[] | null }>(
        `select (select count(*)::text from work.task_reminders x join work.tasks t on t.id = x.task_id where t.source_record_id = $1 and x.source_system = 'platform') as reminders,
                (select e.target_user_ids::text[] from work.task_escalations e join work.tasks t on t.id = e.task_id where t.source_record_id = $2 and e.source_system = 'platform' limit 1) as targets`,
        [task('01'), task('11')])).rows[0]!;
      await tx.rollback();
      return r;
    });
    expect(Number(wouldBe.reminders), 'an active group task is reminded').toBeGreaterThan(0);
    expect(wouldBe.targets, 'an active overdue group task escalates to a real person').toContain(users['pd1']);

    // The real run (as pg_cron does on the hosted database): nothing for the inactive demo tasks.
    await db.query('select work.run_due(now())');
    expect(await count(`select count(*) as n from work.task_reminders r join work.tasks t on t.id = r.task_id
                          where r.source_system = 'platform' and t.source_system = 'demo'`), 'job reminders of demo tasks').toBe(0);
    expect(await count(`select count(*) as n from work.task_escalations e join work.tasks t on t.id = e.task_id
                          where e.source_system = 'platform' and t.source_system = 'demo'`), 'job escalations of demo tasks').toBe(0);
    // Nor any active milestone task for the demo projects: they have no owner assignment by default (#186). The ones the
    // job made before the reconciling reload (test above) are inactive leftovers: derived rows, removed with the projects.
    expect(await count(`select count(*) as n from work.tasks t join proj.projects p on p.id = t.project_id
                          where t.source_system = 'platform' and p.source_system = 'demo' and t.record_status = 'active'`)).toBe(0);
    // apply.mjs --status lists them (its query, run here).
    const statusSql = /const DERIVED_SQL = `([^`]+)`/.exec(readFileSync(join(demoDir, '..', '..', 'tools', 'demo-data', 'apply.mjs'), 'utf8'))![1]!;
    const derived = (await db.query<{ what: string; n: number }>(statusSql)).rows;
    expect(derived.find((r) => r.what.startsWith('work.tasks'))!.n, 'status: milestone tasks').toBeGreaterThan(0);
    expect(derived.find((r) => r.what.startsWith('work.task_reminders'))!.n, 'status: reminders of demo tasks').toBe(0);
    // Dry run: the removal goes through (nothing staff-made is attached), then everything is rolled back.
    const left = await db.transaction(async (tx) => {
      await tx.exec(remove);
      const n = Number((await tx.query<{ n: string }>(`select count(*)::text as n from work.tasks where source_system = 'platform'`)).rows[0]!.n);
      await tx.rollback();
      return n;
    });
    expect(left, 'platform tasks of demo milestones removed with them').toBe(0);
    expect(await count(`select count(*) as n from work.tasks where source_system = 'demo'`)).toBeGreaterThan(0);
  }, 300_000);

  it('stops on rows staff added to demo records, and deletes them only with --include-showcase-edits', async () => {
    const centre = (await db.query<{ id: string; equipment_id: string; charge_unit: string }>(
      `select c.id, e.id as equipment_id from chc.centres c join chc.equipment e on e.centre_id = c.id
        where c.source_system = 'demo' order by c.source_record_id, e.source_record_id limit 1`)).rows[0]!;
    await db.query(`insert into chc.bookings (centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, charges, source_system)
                    select $1, $2, c.district_id, current_date - 1, 2, 'hour', 100, 'portal' from chc.centres c where c.id = $1`, [centre.id, centre.equipment_id]);
    // A watcher staff added to a demo task during a showcase is a part of that task too.
    const task = (await db.query<{ id: string }>(`select id from work.tasks where district_id = $1 and source_system = 'demo' order by source_record_id limit 1`, [districts[0]!.id])).rows[0]!;
    await db.query(`insert into work.task_watchers (task_id, user_id, district_id, note, source_system) values ($1, $2, $3, 'Added while showing (test)', 'portal')`,
      [task.id, users['apm1'], districts[0]!.id]);
    const stop = run(remove);
    await expect(stop).rejects.toThrow(/staff added these rows to demo records/);
    await expect(stop).rejects.toThrow(/work\.task_watchers/);
    expect(await count(`select count(*) as n from chc.bookings where source_system = 'portal'`)).toBe(1);
    await run(remove, { 'serp.demo_absorb_edits': 'on' });
    expect(await count(`select count(*) as n from chc.bookings where source_system = 'portal'`)).toBe(0);
    expect(await count(`select count(*) as n from work.task_watchers where source_system = 'portal'`)).toBe(0);
  }, 300_000);

  it('leaves no demo row, no banner, no demo scheme enablement — and every real row', async () => {
    expect(await demoRowsLeft()).toBe(0);
    expect(await count(`select count(*) as n from core.settings where key = 'demo.data.present' and district_id is not null`)).toBe(0);
    expect(await count(`select count(*) as n from proj.programme_districts`)).toBe(0);
    expect(await count(`select count(*) as n from inst.institutions where name_en = 'Real mandal samakhya (test)'`)).toBe(1);
    expect(await count(`select count(*) as n from inst.institutions where id = $1`, [users['realShg']])).toBe(1);
    expect(await count(`select count(*) as n from work.tasks where id = $1`, [users['realTask']])).toBe(1);
    expect(await count(`select count(*) as n from field.reports where id = $1`, [users['realReport']])).toBe(1);
    // Nothing the platform wrote for demo records is left, and no history row of a removed record.
    expect(await count(`select count(*) as n from work.tasks where source_system <> 'portal'`)).toBe(0);
    expect(await count(`select count(*) as n from field.report_events e where e.report_id <> $1`, [users['realReport']])).toBe(0);
    expect(await count(`select count(*) as n from field.sync_log`)).toBe(0);
    expect(await count(`select count(*) as n from content.products`)).toBe(0);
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

describe('assign-to-staff mode (serp.demo_assign_staff = on: local stack SERP_LOCAL_DEMO_ASSIGN=1 and tests only)', () => {
  beforeAll(async () => {
    expect(await demoRowsLeft()).toBe(0);
    await run(load, { 'serp.demo_assign_staff': 'on' });
  }, 300_000);

  it('gives the demo tasks person owners, watchers and escalation targets among people of the district', async () => {
    const [d0, d1] = [districts[0]!, districts[1]!];
    const n = (sql: string, d: District) => count(sql, [d.id]);
    // First pilot: every owner is a person (its staff exist), plus the milestone task of a demo project. Second pilot:
    // only its PD exists, so the permission group stands in for the others and the milestone task is skipped.
    expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo'`, d0)).toBe(17);
    expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and owner_user_id is null`, d0)).toBe(0);
    expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo'`, d1)).toBe(16);
    expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and owner_permission is not null`, d1)).toBe(15);
    expect(await n(`select count(*) as n from work.task_watchers where district_id = $1 and source_system = 'demo'`, d0)).toBe(4);
    expect(await n(`select count(*) as n from work.task_watchers where district_id = $1 and source_system = 'demo'`, d1)).toBe(1);
    for (const d of [d0, d1]) {
      expect(await n(`select count(*) as n from work.task_escalations where district_id = $1 and source_system = 'demo' and acknowledged_at is not null`, d)).toBe(1);
      expect(await n(`select count(*) as n from work.tasks where district_id = $1 and source_system = 'demo' and record_status <> 'inactive'`, d)).toBe(0);
    }
    expect(await count(`select count(*) as n from work.tasks t where t.source_system = 'demo' and t.owner_user_id is not null
                          and not exists (select 1 from iam.user_assignments a where a.user_id = t.owner_user_id and a.district_id = t.district_id)`)).toBe(0);
    expect(await count(`select count(*) as n from work.task_watchers w where w.source_system = 'demo'
                          and not exists (select 1 from iam.user_assignments a where a.user_id = w.user_id and a.district_id = w.district_id)`)).toBe(0);
    expect(await count(`select count(*) as n from work.task_escalations e, unnest(e.target_user_ids) u where e.source_system = 'demo'
                          and not exists (select 1 from iam.user_assignments a where a.user_id = u and a.district_id = e.district_id)`)).toBe(0);
    // Field visits and reports are the same in both modes.
    expect(await n(`select count(*) as n from field.reports where district_id = $1 and source_system = 'demo'`, d0)).toBe(8);
  });

  it('shows My tasks and the inbox of the demo users', async () => {
    const d = districts[0]!;
    await as('dpm1', async (tx) => {
      const mine = (await tx.query<{ my_part: string; owner_user_id: string | null }>(`select * from portal.work_tasks($1, 'mine', null)`, [d.code])).rows;
      expect(mine.filter((t) => t.owner_user_id === users['dpm1']).length, 'dpm1 owns: 7 demo tasks + the real test task').toBe(8);
      expect(mine.some((t) => t.my_part === 'watcher'), 'dpm1 watches').toBe(true);
      const inbox = (await tx.query<{ kind: string }>('select * from portal.work_inbox($1)', [d.code])).rows;
      expect(inbox.filter((i) => i.kind === 'escalation').length, 'dpm1 escalations').toBe(2);
    });
    await as('pd1', async (tx) => {
      const esc = (await tx.query<{ kind: string; acknowledged: boolean }>('select * from portal.work_inbox($1)', [d.code])).rows.filter((i) => i.kind === 'escalation');
      expect(esc.map((i) => i.acknowledged).sort(), 'pd1 escalations (one acknowledged)').toEqual([false, true]);
    });
    await as('crp1', async (tx) => {
      const mine = (await tx.query(`select * from portal.work_tasks($1, 'mine', null)`, [d.code])).rows;
      expect(mine.length, 'crp1 own tasks').toBe(2);
    });
  });

  it('is removed like the default pack, with what the daily job made for the demo projects', async () => {
    expect(await count(`select count(*) as n from proj.assignments where source_system = 'demo'`), 'person assignments').toBeGreaterThan(0);
    await db.query('select work.run_due(now())');
    expect(await count(`select count(*) as n from work.tasks t join proj.projects p on p.id = t.project_id
                          where t.source_system = 'platform' and p.source_system = 'demo' and t.owner_user_id is not null`), 'job milestone tasks').toBeGreaterThan(0);
    await run(remove);
    expect(await count(`select count(*) as n from work.tasks where source_system = 'platform'`)).toBe(0);
    expect(await demoRowsLeft()).toBe(0);
    expect(await count(`select count(*) as n from work.task_watchers`)).toBe(0);
  }, 300_000);
});
