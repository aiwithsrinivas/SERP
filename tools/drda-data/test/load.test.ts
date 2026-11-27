import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { freshDatabase } from '@serp/db-harness';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { generateBatch } from '../src/generate.ts';
import { batchDirs, loadBatch, mandalResolver } from '../src/inputs.ts';

/**
 * DRDA data batches: migrations + seeds into PGlite, then each batch's load.sql, checked against the reviewed JSON (every
 * figure, district totals equal to the sheet totals, every mandal matched, the dashboard shows the figures as reported
 * with the DRDA source, register counts, no personal data), loaded again (idempotent, user changes kept), then
 * remove.sql (nothing of the batch remains, every other row untouched).
 */

const dirs = batchDirs();
const dir = dirs.find((d) => existsSync(join(d, 'load.sql')));
if (!dir) throw new Error('no DRDA batch with load.sql');
const inputs = loadBatch(dir);
const batch = inputs.documents.batch;
const loadSql = readFileSync(join(dir, 'load.sql'), 'utf8');
const removeSql = readFileSync(join(dir, 'remove.sql'), 'utf8');
const prefix = `${batch.id}:`;

let db: PGlite;
let districtId = '';
let districtCode = '';
type Report = Record<string, number>;

async function runFile(sql: string, before = ''): Promise<Report> {
  const results = await db.exec(before + sql);
  const last = [...results].reverse().find((r) => r.fields.some((f) => f.name === 'step'));
  return Object.fromEntries((last?.rows ?? []).map((r) => [(r as { step: string }).step, Number((r as { n: number }).n)]));
}
const n = async (sql: string, params: unknown[] = []) => Number((await db.query<{ n: number | string }>(sql, params)).rows[0]?.n ?? 0);
const mine = (alias = 't') => `${alias}.source_system = '${batch.source_system}' and left(${alias}.source_record_id, ${prefix.length}) = '${prefix}'`;

const BATCH_TABLES = ['proj.aggregate_reports', 'proj.targets', 'inst.institutions', 'inst.fpo_details', 'inst.registrations',
  'inst.institution_links', 'ifc.clusters', 'ifc.cluster_areas', 'chc.centres', 'chc.equipment', 'mkt.commodities',
  'content.pages', 'content.page_translations', 'content.posts', 'content.products'];
async function otherRows(): Promise<Record<string, number>> {
  const out: Record<string, number> = {};
  for (const t of BATCH_TABLES) out[t] = await n(`select count(*) as n from ${t} t where not (${mine()})`);
  out['proj.programme_districts'] = await n('select count(*) as n from proj.programme_districts');
  out['config.indicators'] = await n('select count(*) as n from config.indicators');
  out['reference figures'] = await n(`select count(*) as n from proj.aggregate_reports where trust_level = 'reference'`);
  out['reference row versions'] = await n(`select coalesce(sum(row_version), 0) as n from proj.aggregate_reports where trust_level = 'reference'`);
  return out;
}

/** The dashboard as a Project Director of the district (portal.dashboard_values, security invoker, RLS applies). */
async function dashboardAsPd(userId: string) {
  return db.transaction(async (tx) => {
    await tx.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ sub: userId, role: 'authenticated', aal: 'aal2' })]);
    await tx.query('set local role authenticated');
    const r = await tx.query<{ scope: string; indicator_code: string; programme_code: string | null; value: string | null; target_value: string | null;
      achieved_value: string | null; trust_level: string; source_system: string; source_note_en: string; quality_flag: string | null; alternatives: unknown[] }>(
      'select * from portal.dashboard_values($1)', [districtCode]);
    return r.rows.filter((x) => x.scope === 'district');
  });
}

let before: Record<string, number>;
let firstReport: Report;
let pdUser = '';

beforeAll(async () => {
  db = await freshDatabase({ seed: true });
  const d = (await db.query<{ id: string; code: string }>('select id, code from core.districts where lgd_code = $1', [batch.district_lgd_code])).rows[0];
  if (!d) throw new Error('batch district not seeded');
  districtId = d.id;
  districtCode = d.code;
  pdUser = (await db.query<{ id: string }>(`insert into auth.users (id, email, aud, role) values (gen_random_uuid(), 'pd-drda@test.invalid', 'authenticated', 'authenticated') returning id`)).rows[0]?.id as string;
  await db.query(`insert into iam.user_assignments (user_id, role_id, district_id) select $1, r.id, $2 from iam.roles r where r.key = 'project_director' and r.district_id is null`, [pdUser, districtId]);
  before = await otherRows();
  firstReport = await runFile(loadSql);
}, 600_000);

afterAll(async () => {
  await db?.close();
});

describe('generated files', () => {
  it('load.sql and remove.sql match the reviewed JSON (no drift)', () => {
    for (const f of generateBatch(inputs)) expect(readFileSync(join(dir, f.name), 'utf8') === f.content, `${f.name} drifted: pnpm --filter @serp/drda-data gen`).toBe(true);
  });
  it('hold no personal data: no phone numbers, no person columns, no success stories', () => {
    for (const sql of [loadSql, removeSql]) {
      expect(sql).not.toMatch(/(?<![0-9])[6-9][0-9]{9}(?![0-9])/);
      expect(sql).not.toMatch(/\b(member_name|farmer_name|contact_phone|phone_masked)\b/i);
    }
    expect(loadSql).not.toMatch(/insert into content\.posts/);
    // With the lead's local extraction available, check that no person named in the RAS / aquaculture sheets is in the files.
    const extract = process.env.DRDA_SOURCE_EXTRACT_DIR;
    if (extract && existsSync(extract)) {
      const file = readdirSync(extract).find((f) => /Farm details/i.test(f));
      const text = file ? readFileSync(join(extract, file), 'utf8') : '';
      const names = new Set<string>();
      for (const part of text.split(/===== SHEET: /).filter((p) => /^(RAS|Acqua)\b/.test(p))) {
        for (const line of part.split('\n')) {
          const cells = line.split(',');
          if (!/^\d+$/.test(cells[0] ?? '')) continue;
          for (const c of cells.slice(-2)) if (/[A-Za-z]{4,}\s+[A-Za-z]{3,}/.test(c)) names.add(c.trim());
        }
      }
      expect(names.size).toBeGreaterThan(0);
      for (const name of names) expect(loadSql.toLowerCase().includes(name.toLowerCase()), 'a person from the RAS / aqua sheets').toBe(false);
    }
  });
});

describe('load.sql', () => {
  it('gives figures valid RFC 4122 ids (the portal parses them as UUIDs), primary documents first', async () => {
    const ids = (await db.query<{ id: string; flag: string | null }>(`select id::text as id, quality_flag as flag from proj.aggregate_reports t where ${mine()}`)).rows;
    for (const r of ids) expect(r.id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(ids.filter((r) => r.flag === null).every((r) => r.id.startsWith('0'))).toBe(true);
  });

  it('loads every figure of figures.json with its values, trust reported and the DRDA source', async () => {
    const rows = (await db.query<{ srid: string; value: string | null; target_value: string | null; achieved_value: string | null; trust_level: string;
      geo_lgd: string | null; level: string | null; source_note_en: string }>(
      `select t.source_record_id as srid, t.value, t.target_value, t.achieved_value, t.trust_level, g.lgd_code as geo_lgd, g.level, t.source_note_en
         from proj.aggregate_reports t left join geo.geo_units g on g.id = t.geo_unit_id where ${mine()}`)).rows;
    expect(rows.length).toBe(inputs.figures.length);
    expect(firstReport['proj.aggregate_reports: inserted']).toBe(inputs.figures.length);
    const byId = new Map(rows.map((r) => [r.srid, r]));
    const mandal = mandalResolver(inputs);
    for (const f of inputs.figures) {
      const place = f.mandal === null ? 'district' : mandal(f.mandal).lgd;
      const r = byId.get([batch.id, 'fig', f.document, place, f.indicator, f.programme ?? '-'].join(':'));
      expect(r, `${f.document} ${f.indicator} ${f.mandal}`).toBeDefined();
      if (!r) continue;
      expect(r.trust_level).toBe('reported');
      expect(r.source_note_en.startsWith(inputs.documents.documents[f.document]?.source_en ?? '?')).toBe(true);
      if (f.value !== undefined) expect(Number(r.value)).toBe(f.value);
      else expect([Number(r.target_value), Number(r.achieved_value)]).toEqual([f.target, f.achieved]);
      if (f.mandal === null) expect(r.geo_lgd).toBeNull();
      else expect({ lgd: r.geo_lgd, level: r.level }).toEqual({ lgd: place, level: 'mandal' });
    }
  });

  it('district totals equal the sheet totals', async () => {
    const fig = async (doc: string, ind: string, prog: string | null = null) => (await db.query<{ value: string | null; t: string | null; a: string | null }>(
      `select r.value, r.target_value as t, r.achieved_value as a from proj.aggregate_reports r left join proj.programmes p on p.id = r.programme_id
        where ${mine('r')} and r.geo_unit_id is null and r.source_record_id like $1 and r.indicator_code = $2 and p.code is not distinct from $3`,
      [`${batch.id}:fig:${doc}:%`, ind, prog])).rows.map((x) => (x.value !== null ? Number(x.value) : [Number(x.t), Number(x.a)]));
    expect(await fig('cbo_status', 'cbo.ms_count')).toEqual([27]);
    expect(await fig('cbo_status', 'cbo.vo_count')).toEqual([1196]);
    expect(await fig('cbo_status', 'cbo.shg_count')).toEqual([40285]);
    expect(await fig('cbo_status', 'cbo.member_count')).toEqual([437546]);
    expect(await fig('socsec_sheet', 'cbo.vo_count')).toEqual([1188]);
    expect(await fig('aclp_note', 'cbo.vo_count')).toEqual([1193]);
    expect(await fig('socsec_sheet', 'cbo.shg_count')).toEqual([40226]);
    expect(await fig('socsec_sheet', 'cbo.member_count')).toEqual([436317]);
    expect(await fig('bl_unnathi', 'credit.linkage_amount', 'fund.bank_linkage')).toEqual([[1607.37, 1058.62]]);
    expect(await fig('bl_unnathi', 'credit.linkage_members', 'fund.bank_linkage')).toEqual([[129116, 84070]]);
    expect(await fig('bl_unnathi', 'credit.linkage_amount', 'fund.unnathi')).toEqual([[9.2255, 5.2855]]);
    expect(await fig('bl_unnathi', 'credit.linkage_members', 'fund.unnathi')).toEqual([[2021, 734]]);
    expect(await fig('nonfarm_aclp', 'liv.nonfarm_aclp')).toEqual([[2795, 593]]);
    expect(await fig('nonfarm_aclp', 'liv.nonfarm_aclp_target')).toEqual([4278]);
    expect(await fig('nonfarm_aclp', 'targets.strategic', 'nonfarm.svep')).toEqual([[839, 210]]);
    expect(await fig('nonfarm_aclp', 'targets.strategic', 'nonfarm.pmfme_seed_capital')).toEqual([[200, 64]]);
    expect(await fig('socsec_sheet', 'socsec.enrolment', 'socsec.pmjjby_pmsby')).toEqual([[436317, 73159]]);
    expect(await fig('socsec_sheet', 'socsec.claims_target', 'socsec.swavalambana')).toEqual([11444]);
    expect(await fig('socsec_sheet', 'socsec.claim_documents', 'socsec.swavalambana')).toEqual([[818, 634]]);
    expect(await fig('farm_sheet', 'farm.fpo_count')).toEqual([28]);
    expect(await fig('farm_sheet', 'farm.fpo_members')).toEqual([33705]);
    expect(await fig('farm_sheet', 'farm.ifc_clusters')).toEqual([24]);
    expect(await fig('farm_sheet', 'farm.ifc_mahila_kisans')).toEqual([6818]);
    expect(await fig('farm_sheet', 'farm.chc_count')).toEqual([24]);
    expect(await fig('farm_note', 'farm.chc_constructed')).toEqual([4]);
    expect(await fig('farm_note', 'farm.chc_fpos_funded')).toEqual([27]);
    expect(await fig('farm_note', 'farm.cas_units')).toEqual([9]);
    expect(await fig('farm_note', 'farm.ras_units')).toEqual([5]);
    expect(await fig('farm_sheet', 'farm.pavk_count')).toEqual([5]);
    expect(await fig('farm_sheet', 'farm.bamboo_acres')).toEqual([99.53]);
    expect(await fig('farm_sheet', 'farm.moringa_acres')).toEqual([12]);
    expect(await fig('farm_sheet', 'farm.shadenet_ulcs_units')).toEqual([60]);
    expect(await fig('farm_note', 'farm.shadenets_regular')).toEqual([7]);
    expect(await fig('farm_sheet', 'farm.egg_carts')).toEqual([62]);
    expect(await fig('farm_note', 'farm.egg_carts')).toEqual([50]);
    expect(await fig('farm_note', 'farm.backyard_poultry_amount_paid')).toEqual([0.3024]);
    expect(await fig('farm_sheet', 'farm.paddy_procured_mt')).toEqual([34127.76]);
    expect(await fig('farm_sheet', 'farm.paddy_commission')).toEqual([1.0665]);
    expect(await fig('farm_sheet', 'farm.paddy_hamali')).toEqual([0.0775]);
  });

  it('mandal rows add up to the district rows where the sheet does (CBO status)', async () => {
    const sums = (await db.query<{ indicator_code: string; mandals: string; district: string }>(
      `select indicator_code, sum(value) filter (where geo_unit_id is not null) as mandals, sum(value) filter (where geo_unit_id is null) as district
         from proj.aggregate_reports t where ${mine()} and source_record_id like $1 group by indicator_code`, [`${batch.id}:fig:cbo_status:%`])).rows;
    for (const s of sums) expect(Number(s.mandals), s.indicator_code).toBe(Number(s.district));
  });

  it('matches every mandal row to an LGD mandal of the district', async () => {
    const expected = inputs.figures.filter((f) => f.mandal !== null).length;
    expect(await n(`select count(*) as n from proj.aggregate_reports t join geo.geo_units g on g.id = t.geo_unit_id
                     where ${mine()} and g.level = 'mandal' and g.district_id = $1`, [districtId])).toBe(expected);
    expect(await n(`select count(distinct g.lgd_code) as n from proj.aggregate_reports t join geo.geo_units g on g.id = t.geo_unit_id where ${mine()}`)).toBe(28);
  });

  it('shows the figures on the dashboard as reported, with the DRDA source; other documents are alternatives', async () => {
    const values = await dashboardAsPd(pdUser);
    const get = (ind: string, prog: string | null = null) => values.find((v) => v.indicator_code === ind && v.programme_code === prog);
    const shg = get('cbo.shg_count');
    expect(shg && { value: Number(shg.value), trust: shg.trust_level, source: shg.source_system, flag: shg.quality_flag })
      .toEqual({ value: 40285, trust: 'reported', source: 'drda_submission', flag: 'sources_disagree' });
    expect(shg?.source_note_en).toContain('CBO Status Report dated 26-11-2026');
    expect(shg?.alternatives).toHaveLength(1);
    const vo = get('cbo.vo_count');
    expect(Number(vo?.value)).toBe(1196);
    expect(vo?.alternatives).toHaveLength(2);
    const bl = get('credit.linkage_amount', 'fund.bank_linkage');
    expect([Number(bl?.target_value), Number(bl?.achieved_value), bl?.trust_level]).toEqual([1607.37, 1058.62, 'reported']);
    expect(Number(get('farm.egg_carts')?.value)).toBe(62);
    expect(Number(get('targets.strategic', 'nonfarm.ezimart')?.achieved_value)).toBe(17);
    expect(values.filter((v) => v.source_system === 'drda_submission').every((v) => v.trust_level === 'reported')).toBe(true);
  });

  it('enables the programmes and sets the FY targets as reported', async () => {
    expect(firstReport['proj.programme_districts: enabled']).toBe(21);
    expect(await n(`select count(*) as n from proj.targets t where ${mine()} and trust_level = 'reported'`)).toBe(inputs.targets.length);
    expect(Number((await db.query<{ v: string }>(`select t.target_value as v from proj.targets t join proj.programmes p on p.id = t.programme_id
      where ${mine()} and p.code = 'fund.bank_linkage' and t.geo_unit_id is null`)).rows[0]?.v)).toBe(1607.37);
    expect(Number((await db.query<{ v: string }>(`select t.target_value as v from proj.targets t join proj.programmes p on p.id = t.programme_id
      where ${mine()} and p.code = 'fund.unnathi' and t.geo_unit_id is null`)).rows[0]?.v)).toBe(9.2255);
  });

  it('registers 27 MS and 28 FPOs, 24 IFCs and 24 CHCs, with no person records', async () => {
    expect(await n(`select count(*) as n from inst.institutions t where ${mine()} and type_code = 'ms'`)).toBe(27);
    expect(await n(`select count(*) as n from inst.institutions t where ${mine()} and type_code = 'fpo'`)).toBe(28);
    expect(await n(`select sum(shareholders_count) as n from inst.fpo_details t where ${mine()}`)).toBe(33705);
    expect(await n(`select count(*) as n from inst.registrations t where ${mine()} and registration_type = 'gst'`)).toBe(27);
    expect(await n(`select count(*) as n from inst.institution_links t where ${mine()} and link_kind = 'promoted_by'`)).toBe(28);
    expect(await n(`select count(*) as n from ifc.clusters t where ${mine()}`)).toBe(24);
    expect((await db.query<{ phase: string; n: number }>(`select phase, count(*)::int as n from ifc.clusters t where ${mine()} group by phase order by phase`)).rows)
      .toEqual([{ phase: 'I', n: 2 }, { phase: 'II', n: 2 }, { phase: 'III', n: 20 }]);
    expect(await n(`select sum(target_households) as n from ifc.clusters t where ${mine()}`)).toBe(6818);
    const villages = inputs.registers.ifc_clusters.flatMap((c) => c.villages).filter((v) => v.lgd_code).length;
    expect(await n(`select count(*) as n from ifc.cluster_areas t join geo.geo_units g on g.id = t.area_unit_id where ${mine()} and g.level = 'village'`)).toBe(villages);
    expect(await n(`select count(*) as n from ifc.clusters t where ${mine()} and linked_fpo_institution_id is not null`)).toBe(23);
    expect(await n(`select count(*) as n from chc.centres t where ${mine()}`)).toBe(24);
    expect(await n(`select count(*) as n from chc.centres t where ${mine()} and status = 'operational'`)).toBe(4);
    expect(await n(`select count(*) as n from chc.centres t where ${mine()} and managed_by_institution_id is not null`)).toBe(23);
    expect(await n(`select count(*) as n from chc.equipment t where ${mine()}`)).toBe(24);
    expect(await n(`select count(*) as n from mkt.commodities t where ${mine()}`)).toBe(10);
    expect(await n(`select count(*) as n from content.pages t where ${mine()} and status = 'draft'`)).toBe(inputs.pages.length);
    expect(await n(`select count(*) as n from content.pages t where ${mine()} and status <> 'draft'`)).toBe(0);
    for (const t of BATCH_TABLES.filter((x) => x !== 'mkt.commodities')) {
      expect(await n(`select count(*) as n from ${t} t where ${mine()} and trust_level <> 'reported'`), t).toBe(0);
    }
  });

  it('loads the DRDA product list as drafts: names exactly as given, a configured category, nothing invented', async () => {
    const products = inputs.products.products;
    expect(products).toHaveLength(80);
    const rows = (await db.query<{ source_record_id: string; name_en: string; name_te: string | null; te_working_translation: boolean;
      category: string; slug: string; status: string; price_inr: string | null; unit_en: string | null; min_order_en: string | null;
      availability_en: string | null; producer_type: string | null; producer_institution_id: string | null; producer_consent_recorded_at: string | null;
      note_en: string | null; description_en: string | null; image_media_id: string | null; geo_unit_id: string | null }>(
      `select * from content.products t where ${mine()} order by sort_order`)).rows;
    expect(rows).toHaveLength(80);
    for (const p of products) {
      const r = rows.find((x) => x.source_record_id === `${batch.id}:product:${p.serial}`);
      expect(r, String(p.serial)).toBeDefined();
      expect(r!.name_en).toBe(p.name_en);
      expect(r!.category).toBe(p.category);
      expect(r!.name_te).toBe(p.name_te ?? null);
      expect(r!.te_working_translation).toBe(Boolean(p.name_te));
    }
    for (const r of rows) {
      expect(r.status).toBe('draft');
      expect([r.price_inr, r.unit_en, r.min_order_en, r.availability_en, r.producer_type, r.producer_institution_id,
        r.producer_consent_recorded_at, r.note_en, r.description_en, r.image_media_id, r.geo_unit_id], r.name_en).toEqual(Array(11).fill(null));
    }
    expect(new Set(rows.map((r) => r.slug)).size).toBe(80);
    expect(await n(`select count(*) as n from content.products t where ${mine()} and not (category = any (content.product_category_keys(t.district_id)))`)).toBe(0);
    // Nothing is public until staff add the producer and consent and the PD and District Admin approve and publish.
    const publicCount = await db.transaction(async (tx) => {
      await tx.query('set local role anon');
      return Number((await tx.query<{ n: number }>('select count(*)::int as n from public_site.products($1)', [districtCode])).rows[0]?.n);
    });
    expect(publicCount).toBe(0);
  });

  it('is idempotent and keeps rows a user has changed since', async () => {
    const versions = await n(`select sum(row_version) as n from proj.aggregate_reports t where ${mine()}`);
    const again = await runFile(loadSql);
    for (const [step, count] of Object.entries(again)) if (/inserted|updated|enabled/.test(step)) expect(count, step).toBe(0);
    expect(await n(`select sum(row_version) as n from proj.aggregate_reports t where ${mine()}`)).toBe(versions);
    // The PD verifies one DRDA figure (a different person than the loader): a later load keeps it as the PD left it.
    const id = (await db.query<{ id: string; v: number }>(`select id, row_version as v from proj.aggregate_reports t where ${mine()} and source_record_id like '%:fig:cbo_status:district:cbo.ms_count:-'`)).rows[0];
    await db.transaction(async (tx) => {
      await tx.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ sub: pdUser, role: 'authenticated', aal: 'aal2' })]);
      await tx.query('set local role authenticated');
      await tx.query('select portal.aggregate_verify($1, $2, $3)', [districtCode, id?.id, String(id?.v)]);
    });
    const third = await runFile(loadSql);
    expect(third['proj.aggregate_reports: kept (changed by a user since the load)']).toBe(1);
    expect(await n(`select count(*) as n from proj.aggregate_reports where id = $1 and trust_level = 'verified'`, [id?.id])).toBe(1);
  });
});

describe('remove.sql', () => {
  it('refuses while users have changed batch rows, unless explicitly allowed', async () => {
    let message = '';
    try {
      await runFile(removeSql);
    } catch (error) {
      message = (error as Error).message;
      await db.exec('rollback');
    }
    expect(message).toMatch(/changed by users/);
    expect(await n(`select count(*) as n from proj.aggregate_reports t where ${mine()}`)).toBe(inputs.figures.length);
  });

  it('removes the batch and nothing else', async () => {
    const report = await runFile(removeSql, `set drda.remove_user_changed = 'on';\n`);
    expect(report['proj.aggregate_reports: deleted']).toBe(inputs.figures.length);
    await db.exec('reset drda.remove_user_changed;');
    for (const t of BATCH_TABLES) expect(await n(`select count(*) as n from ${t} t where ${mine()}`), t).toBe(0);
    expect(await otherRows()).toEqual(before);
  });

  it('a removed batch loads again from scratch', async () => {
    const report = await runFile(loadSql);
    expect(report['proj.aggregate_reports: inserted']).toBe(inputs.figures.length);
    expect(report['inst.institutions: inserted']).toBe(55);
  });
});

void dirs;
