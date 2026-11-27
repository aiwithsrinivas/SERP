import { chunk, sqlLiteral, sqlString, sqlTextArray } from '@serp/seed-gen';
import { type BatchInputs, type Figure, mandalResolver } from './inputs.ts';

/**
 * Generates load.sql and remove.sql of one DRDA batch. Every loaded row:
 *   - carries source_system = the batch source (drda_submission) and a stable source_record_id `<batch id>:<kind>:...`;
 *   - starts at trust_level reported (CLAUDE.md principle 6: DRDA-supplied, never verified by the load);
 *   - is written as a system load (no session user), with every trigger and guard on.
 * Re-running load.sql updates only rows no user has touched since (created_by and updated_by null), inserts the rest,
 * and reports every skip. remove.sql deletes this batch's rows only, and refuses while rows outside the batch still
 * reference them (or, unless explicitly allowed, while users have changed batch rows).
 */

export interface GeneratedFile { name: string; content: string }

type SqlValue = string | number | boolean | null | undefined;
type Row = readonly SqlValue[];
const values = (rows: readonly Row[]) => rows.map((r) => `  (${r.map(sqlLiteral).join(', ')})`).join(',\n');

/** Inserts rows into a temp table in chunks (VALUES lists stay readable in the generated file). */
function fill(table: string, cols: readonly string[], rows: readonly Row[]): string {
  if (rows.length === 0) return `-- ${table}: no rows\n`;
  return chunk(rows, 250).map((part) => `insert into ${table} (${cols.join(', ')}) values\n${values(part)};\n`).join('');
}

const lit = sqlLiteral;
/** A PostgreSQL array literal (text), cast by the text[] column it is inserted into. */
const pgArray = (items: readonly string[]) => `{${items.map((x) => `"${x.replace(/["\\]/g, (c) => `\\${c}`)}"`).join(',')}}`;

export function generateBatch(inputs: BatchInputs): GeneratedFile[] {
  const { batch, documents } = inputs.documents;
  const SS = batch.source_system;
  const prefix = `${batch.id}:`;
  const srid = (...parts: (string | number)[]) => [batch.id, ...parts].join(':');
  const mandal = mandalResolver(inputs);
  const doc = (key: string) => {
    const d = documents[key];
    if (!d) throw new Error(`unknown document ${key}`);
    return d;
  };
  const ss = sqlString(SS);
  const mine = (alias: string) => `${alias}.source_system = ${ss} and left(${alias}.source_record_id, ${prefix.length}) = ${sqlString(prefix)}`;
  const untouched = (alias: string) => `${alias}.created_by is null and ${alias}.updated_by is null`;

  // ---------------------------------------------------------------- figures (proj.aggregate_reports)
  const figRows: Row[] = [];
  const figIds = new Set<string>();
  const indicatorsUsed = new Set<string>();
  const programmesUsed = new Set<string>();
  const fmtLakh = (n: number) => `₹${n.toLocaleString('en-IN', { maximumFractionDigits: 2 })} lakh`;
  for (const f of inputs.figures as Figure[]) {
    const ind = inputs.indicatorCodes.get(f.indicator);
    if (!ind) throw new Error(`figure ${f.indicator}: not in supabase/seed/data/indicators.json`);
    const isPair = f.target !== undefined;
    if ((ind.shape === 'pair') !== isPair) throw new Error(`figure ${f.indicator}: shape is ${ind.shape}`);
    if ((ind.dimension === 'programme') !== (f.programme !== undefined)) throw new Error(`figure ${f.indicator}: programme does not match dimension ${ind.dimension}`);
    if (f.programme && !inputs.programmeCodes.has(f.programme)) throw new Error(`figure ${f.indicator}: unknown programme ${f.programme}`);
    for (const n of isPair ? [f.target as number, f.achieved as number] : [f.value as number]) {
      if (ind.unit === 'count' && !Number.isInteger(n)) throw new Error(`figure ${f.indicator}: a count is whole (${n})`);
      if (Math.round(n * 10000) !== n * 10000 && Math.abs(Math.round(n * 10000) - n * 10000) > 1e-6) throw new Error(`figure ${f.indicator}: more than four decimals (${n})`);
    }
    const m = f.mandal === null ? null : mandal(f.mandal);
    const id = srid('fig', f.document, m ? m.lgd : 'district', f.indicator, f.programme ?? '-');
    if (figIds.has(id)) throw new Error(`duplicate figure ${id}`);
    figIds.add(id);
    indicatorsUsed.add(f.indicator);
    if (f.programme) programmesUsed.add(f.programme);
    const d = doc(f.document);
    const lakh = f.source_lakh === undefined ? '' : Array.isArray(f.source_lakh)
      ? ` Converted from ${f.source_lakh.map(fmtLakh).join(' and ')} in the report (₹ lakh ÷ 100 = ₹ crore).`
      : ` Converted from ${fmtLakh(f.source_lakh)} in the report (₹ lakh ÷ 100 = ₹ crore).`;
    const place = f.mandal === null ? '' : ` Mandal as written: "${f.mandal}".`;
    const note = `${d.source_en}${f.sheet ? ` (sheet ${f.sheet})` : ''}.${place}${f.note_en ? ` ${f.note_en}` : ''}${lakh}`;
    if (note.length > 1000) throw new Error(`figure ${id}: source note too long`);
    figRows.push([id, f.precedence ?? 0, f.indicator, f.programme ?? null, m ? m.lgd : null,
      isPair ? null : f.value as number, isPair ? f.target as number : null, isPair ? f.achieved as number : null,
      f.period_label ?? d.period_label, note, d.source_te, f.flag ?? null, f.flag_note ?? null]);
  }

  // ---------------------------------------------------------------- targets (proj.targets)
  const tgtRows: Row[] = [];
  const tgtIds = new Set<string>();
  for (const t of inputs.targets) {
    if (!inputs.programmeCodes.has(t.programme)) throw new Error(`target: unknown programme ${t.programme}`);
    const m = t.mandal === null ? null : mandal(t.mandal);
    const id = srid('target', batch.financial_year, m ? m.lgd : 'district', t.programme);
    if (tgtIds.has(id)) throw new Error(`duplicate target ${id}`);
    tgtIds.add(id);
    programmesUsed.add(t.programme);
    const d = doc(t.document);
    const lakh = t.source_lakh === undefined ? '' : ` Converted from ${fmtLakh(t.source_lakh)} in the report (₹ lakh ÷ 100 = ₹ crore).`;
    const place = t.mandal === null ? '' : ` Mandal as written: "${t.mandal}".`;
    tgtRows.push([id, t.programme, m ? m.lgd : null, batch.financial_year, t.value,
      `${d.source_en}: target for FY ${batch.financial_year}.${place}${lakh}`, d.source_te]);
  }

  // ---------------------------------------------------------------- registers
  const reg = inputs.registers;
  const msRows: Row[] = [];
  const msByMandal = new Map<string, string>();
  for (const x of reg.ms) {
    const m = mandal(x.mandal);
    if (msByMandal.has(m.lgd)) throw new Error(`two Mandal Samakhyas in ${m.lgd}`);
    const id = srid('inst', 'ms', m.lgd);
    msByMandal.set(m.lgd, id);
    msRows.push([id, 'ms', m.lgd, x.name_en, null]);
  }
  const fpoRows: Row[] = [];
  const fpoDetailRows: Row[] = [];
  const regRows: Row[] = [];
  const linkRows: Row[] = [];
  const fposByMandal = new Map<string, string[]>();
  const fpoDoc = doc('farm_sheet');
  for (const x of reg.fpos) {
    const m = mandal(x.mandal);
    const id = srid('inst', 'fpo', x.registration_number.toLowerCase());
    fposByMandal.set(m.lgd, [...(fposByMandal.get(m.lgd) ?? []), id]);
    fpoRows.push([id, 'fpo', m.lgd, x.name_en, x.registration_number]);
    fpoDetailRows.push([`${id}:details`, id, 'cooperative', x.total_members, batch.as_of, pgArray(x.commodities)]);
    regRows.push([`${id}:reg:cooperative`, id, 'cooperative', x.registration_number,
      `${fpoDoc.source_en}: year of formation ${x.year_of_formation}; ${x.total_groups.toLocaleString('en-IN')} member groups; commodity as written "${x.commodity_as_written}".`]);
    if (x.gst_number) regRows.push([`${id}:reg:gst`, id, 'gst', x.gst_number, `GST number of the FPO (an organisation, not a person) as listed by the DRDA (${batch.submitted_on}).`]);
    const ms = msByMandal.get(m.lgd);
    if (ms) {
      linkRows.push([`${id}:promoted_by`, ms, id, 'promoted_by', batch.as_of,
        `Set by the DRDA data load ${batch.id}: the FPO and the Mandal Samakhya of the same mandal in the DRDA lists. Promotion by the MS is to be confirmed (OPEN_DECISIONS #203).`]);
    }
  }
  const singleFpo = (lgdCode: string) => {
    const list = fposByMandal.get(lgdCode) ?? [];
    return list.length === 1 ? list[0] as string : null;
  };
  const twoFpoNote = (lgdCode: string) => ((fposByMandal.get(lgdCode)?.length ?? 0) > 1
    ? ' The DRDA lists more than one FPO in this mandal, so no FPO is linked until the DRDA says which one (OPEN_DECISIONS #204).' : '');

  const ifcDoc = doc('farm_sheet');
  const clusterRows: Row[] = [];
  const areaRows: Row[] = [];
  const clusterCodes = new Set<string>();
  for (const c of reg.ifc_clusters) {
    const m = mandal(c.mandal);
    if (clusterCodes.has(c.cluster_code)) throw new Error(`duplicate cluster code ${c.cluster_code}`);
    clusterCodes.add(c.cluster_code);
    const id = srid('ifc', c.cluster_code);
    const unmatched = c.villages.filter((v) => v.lgd_code === null).map((v) => v.as_written);
    const notes = [
      `${ifcDoc.source_en} (sheet IFC Details), Sl. No. ${Number(c.cluster_code.replace(/\D/g, ''))}: block "${c.mandal}", phase ${c.phase_as_written}.`,
      `No. of Mahila Kisans: ${c.mahila_kisans} (recorded as the target households).`,
      `Villages as written: ${c.villages_as_written}.`,
      unmatched.length ? `Not matched to an LGD village (to confirm with the DRDA): ${unmatched.join(', ')}.` : '',
      `The cluster code is a label given by the load (the DRDA list has no code).${twoFpoNote(m.lgd)}`,
    ].filter(Boolean).join(' ');
    if (notes.length > 2000) throw new Error(`cluster ${c.cluster_code}: notes too long`);
    clusterRows.push([id, m.lgd, c.cluster_code, c.name_en, c.phase, singleFpo(m.lgd), c.mahila_kisans, notes]);
    for (const v of c.villages) {
      if (!v.lgd_code) continue;
      const g = inputs.villages.get(v.lgd_code);
      if (!g || g.parent !== m.lgd) throw new Error(`cluster ${c.cluster_code}: village ${v.lgd_code} is not in mandal ${m.lgd}`);
      areaRows.push([`${id}:area:${v.lgd_code}`, id, v.lgd_code]);
    }
  }

  const centreRows: Row[] = [];
  const equipmentRows: Row[] = [];
  const centreSeen = new Set<string>();
  const noteDoc = doc('farm_note');
  for (const c of reg.chc_centres) {
    const m = mandal(c.mandal);
    if (centreSeen.has(m.lgd)) throw new Error(`two CHCs in ${m.lgd}`);
    centreSeen.add(m.lgd);
    const id = srid('chc', m.lgd);
    const fpo = singleFpo(m.lgd);
    const notes = [
      `${fpoDoc.source_en} (sheet List of CHCs): CHC of "${c.mandal}". ${noteDoc.source_en}: funds released to 27 FPOs for CHCs, land allotted to the FPOs, construction of 4 CHCs completed.`,
      c.status === 'operational'
        ? `Implements as listed (sheet CHCs-Machinery): ${c.equipment.map((e) => `${e.as_written} ${e.count}`).join(', ')}. Recorded as operational because its machinery is in place.`
        : 'Under establishment: no machinery listed yet (recorded as proposed, the closest status).',
      twoFpoNote(m.lgd).trim(),
    ].filter(Boolean).join(' ');
    centreRows.push([id, m.lgd, `${c.mandal} CHC`, c.status, fpo ? 'fpo' : null, fpo, notes]);
    for (const e of c.equipment) {
      for (let k = 1; k <= e.count; k++) equipmentRows.push([`${id}:eq:${e.equipment_type}:${k}`, id, e.equipment_type, e.count > 1 ? `${e.as_written} ${k}` : e.as_written]);
    }
  }

  const commodityRows: Row[] = inputs.commodities.map((c, i) => [srid('commodity', c.code), c.code, c.name_en, c.name_te,
    `${fpoDoc.source_en}: commodity named in the FPO list (as written: ${c.as_written.join(', ')}).`, (i + 1) * 10]);

  const pageRows: Row[] = [];
  const translationRows: Row[] = [];
  for (const p of inputs.pages) {
    doc(p.document);
    const id = srid('page', p.key);
    pageRows.push([id, p.kind, p.slug, p.category, p.sort_order]);
    for (const locale of ['en', 'te'] as const) {
      const t = p[locale];
      if (t) translationRows.push([`${id}:${locale}`, id, locale, t.title, t.summary ?? null, t.body]);
    }
  }

  const productRows: Row[] = [];
  const productSlugs = new Set<string>();
  const productSerials = new Set<number>();
  if (inputs.products.products.length > 0) doc(inputs.products.document);
  const slugOf = (name: string) => name.toLowerCase().replace(/[’']/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 80).replace(/-+$/, '');
  for (const p of inputs.products.products) {
    if (productSerials.has(p.serial)) throw new Error(`product ${p.serial}: duplicate serial`);
    productSerials.add(p.serial);
    if (!inputs.productCategories.has(p.category)) throw new Error(`product ${p.serial}: category ${p.category} is not in public_site.product_categories`);
    const slug = p.slug ?? slugOf(p.name_en);
    if (!slug || productSlugs.has(slug)) throw new Error(`product ${p.serial}: slug "${slug}" is empty or used twice (give a slug)`);
    productSlugs.add(slug);
    productRows.push([srid('product', p.serial), slug, p.category, p.name_en, p.name_te ?? null, p.name_te ? true : false, p.serial * 10]);
  }
  const productCategoryList = [...new Set(inputs.products.products.map((p) => p.category))].sort();

  // ---------------------------------------------------------------- the SQL
  const indicatorList = [...indicatorsUsed].sort();
  const programmeList = [...programmesUsed].sort();
  const report = (step: string) => sqlString(step);
  const out: string[] = [];
  out.push(`-- GENERATED FILE: do not edit by hand. Regenerate with \`pnpm --filter @serp/drda-data gen\` (tools/drda-data).
-- DRDA data batch ${batch.id}: ${batch.submitted_by_en}, submission of ${batch.submitted_on} (district LGD ${batch.district_lgd_code}).
-- Source: ${inputs.relDir}/*.json (reviewed transcription; the DRDA's files are not in the repository).
-- One transaction. Idempotent: rows are matched on (source_system, source_record_id); rows a user has created or changed
-- since (created_by / updated_by set) are kept as they are and reported. Everything is trust_level reported.
-- Needs the migrations up to 20261130600200 and the seeds (indicator and programme registries, product categories) first.
-- Run as a system load (no signed-in session): psql -v ON_ERROR_STOP=1 -f load.sql, or tools/drda-data/apply/apply.mjs --load.
set standard_conforming_strings = on;
begin;

create temp table _drda_report (seq serial primary key, step text not null, n integer not null) on commit drop;
create temp table _drda_ctx on commit drop as
  select d.id as district_id, d.code as district_code from core.districts d
   where d.lgd_code = ${lit(batch.district_lgd_code)} and d.deleted_at is null;

do $$
declare
  v_missing text;
begin
  if (select count(*) from _drda_ctx) <> 1 then
    raise exception 'drda load: district LGD ${batch.district_lgd_code} is not registered (run the seeds first)';
  end if;
  if auth.uid() is not null then
    raise exception 'drda load: run as a system load, not inside a signed-in session';
  end if;
  select string_agg(c, ', ') into v_missing from unnest(${sqlTextArray(indicatorList)}) c
   where not exists (select 1 from config.indicators i where i.code = c and i.deleted_at is null);
  if v_missing is not null then
    raise exception 'drda load: indicators missing from config.indicators (run pnpm db:seed:gen seeds first): %', v_missing;
  end if;
  select string_agg(c, ', ') into v_missing from unnest(${sqlTextArray(programmeList)}) c
   where not exists (select 1 from proj.programmes p where p.code = c and p.deleted_at is null);
  if v_missing is not null then
    raise exception 'drda load: programmes missing from proj.programmes (run the seeds first): %', v_missing;
  end if;
  if (select numeric_scale from information_schema.columns
       where table_schema = 'proj' and table_name = 'aggregate_reports' and column_name = 'value') is distinct from 4
     or not exists (select 1 from pg_constraint where conname = 'clusters_phase_check' and pg_get_constraintdef(oid) like '%III%') then
    raise exception 'drda load: apply the migrations 20261129400000 and 20261129400100 first';
  end if;
  if to_regclass('content.products') is null then
    raise exception 'drda load: apply the migrations 20261130600000 to 20261130600200 (product catalogue) first';
  end if;
  select string_agg(c, ', ') into v_missing from unnest(${sqlTextArray(productCategoryList)}) c
   where not (c = any (content.product_category_keys((select district_id from _drda_ctx))));
  if v_missing is not null then
    raise exception 'drda load: product categories missing from core.settings public_site.product_categories (run the seeds first): %', v_missing;
  end if;
end $$;

`);

  // ---- figures
  out.push(`-- =============================================================================================
-- 1. Aggregate figures (proj.aggregate_reports): ${figRows.length} rows. Ids are deterministic: the first hex digit is the
--    precedence of a figure among documents of this batch that report the same indicator differently (0 = primary), so
--    the dashboard's last tie-breaker (id) shows the primary report and lists the others as alternatives (version 4 and
--    variant bits are set, so the ids are valid RFC 4122 UUIDs).
-- =============================================================================================
create temp table _drda_fig (srid text primary key, prec integer not null, indicator_code text not null, programme_code text,
  mandal_lgd text, value numeric, target_value numeric, achieved_value numeric, period_label text not null, note_en text not null,
  note_te text, quality_flag text, quality_note_en text) on commit drop;
${fill('_drda_fig', ['srid', 'prec', 'indicator_code', 'programme_code', 'mandal_lgd', 'value', 'target_value', 'achieved_value', 'period_label', 'note_en', 'note_te', 'quality_flag', 'quality_note_en'], figRows)}
create temp table _drda_fig_r on commit drop as
  select f.*, overlay(overlay(f.prec::text || substr(md5(f.srid), 2) placing '4' from 13 for 1) placing '8' from 17 for 1)::uuid as row_id, p.id as programme_id, g.id as geo_unit_id, i.unit
    from _drda_fig f
    join config.indicators i on i.code = f.indicator_code
    left join proj.programmes p on p.code = f.programme_code and p.deleted_at is null
    left join geo.geo_units g on f.mandal_lgd is not null and g.lgd_code = f.mandal_lgd and g.level = 'mandal'
                              and g.district_id = (select district_id from _drda_ctx) and g.valid_to is null and g.deleted_at is null;
do $$
begin
  if (select count(*) from _drda_fig_r) <> (select count(*) from _drda_fig)
     or exists (select 1 from _drda_fig_r where (programme_code is not null and programme_id is null) or (mandal_lgd is not null and geo_unit_id is null)) then
    raise exception 'drda load: a figure has an unknown indicator, programme or mandal';
  end if;
end $$;

insert into _drda_report (step, n)
select ${report('proj.aggregate_reports: kept (changed by a user since the load)')}, count(*)
  from proj.aggregate_reports t join _drda_fig_r s on t.source_system = ${ss} and t.source_record_id = s.srid
 where not (${untouched('t')});
with u as (
  update proj.aggregate_reports t
     set value = s.value, target_value = s.target_value, achieved_value = s.achieved_value, as_of = ${lit(batch.as_of)}::date,
         captured_on = ${lit(batch.captured_on)}::date, period_label = s.period_label, source_note_en = s.note_en,
         source_note_te = s.note_te, quality_flag = s.quality_flag, quality_note_en = s.quality_note_en
    from _drda_fig_r s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.value, t.target_value, t.achieved_value, t.as_of, t.captured_on, t.period_label, t.source_note_en, t.source_note_te,
          t.quality_flag, t.quality_note_en)
         is distinct from (s.value, s.target_value, s.achieved_value, ${lit(batch.as_of)}::date, ${lit(batch.captured_on)}::date,
                           s.period_label, s.note_en, s.note_te, s.quality_flag, s.quality_note_en)
  returning 1)
insert into _drda_report (step, n) select ${report('proj.aggregate_reports: updated')}, count(*) from u;
with i as (
  insert into proj.aggregate_reports (id, district_id, geo_unit_id, indicator_code, programme_id, value, target_value, achieved_value,
                                      unit, as_of, period_label, captured_on, source_note_en, source_note_te, quality_flag,
                                      quality_note_en, trust_level, data_class, source_system, source_record_id)
  select s.row_id, (select district_id from _drda_ctx), s.geo_unit_id, s.indicator_code, s.programme_id, s.value, s.target_value,
         s.achieved_value, s.unit, ${lit(batch.as_of)}::date, s.period_label, ${lit(batch.captured_on)}::date, s.note_en, s.note_te,
         s.quality_flag, s.quality_note_en, 'reported', 'internal', ${ss}, s.srid
    from _drda_fig_r s
   where not exists (select 1 from proj.aggregate_reports t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('proj.aggregate_reports: inserted')}, count(*) from i;

`);

  // ---- programme_districts + targets
  const enableNote = `Enabled by the DRDA data load ${batch.id} (${batch.submitted_by_en}, submission of ${batch.submitted_on}).`;
  out.push(`-- =============================================================================================
-- 2. Programmes run by the district (proj.programme_districts): enabled when the district has no row yet (an existing
--    row, enabled or disabled, is the district's own decision and is kept).
-- =============================================================================================
with i as (
  insert into proj.programme_districts (district_id, programme_id, status, achievement_source, note_en)
  select (select district_id from _drda_ctx), p.id, 'enabled', 'aggregate', ${lit(enableNote)}
    from proj.programmes p
   where p.code = any (${sqlTextArray(programmeList)}) and p.deleted_at is null
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('proj.programme_districts: enabled')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('proj.programme_districts: kept as the district set it (disabled)')}, count(*)
  from proj.programme_districts pd join proj.programmes p on p.id = pd.programme_id
 where pd.district_id = (select district_id from _drda_ctx) and p.code = any (${sqlTextArray(programmeList)})
   and pd.status = 'disabled' and pd.deleted_at is null;

-- =============================================================================================
-- 3. Targets FY ${batch.financial_year} (proj.targets): ${tgtRows.length} rows, trust reported.
-- =============================================================================================
create temp table _drda_tgt (srid text primary key, programme_code text not null, mandal_lgd text, financial_year text not null,
  target_value numeric not null, note_en text not null, note_te text) on commit drop;
${fill('_drda_tgt', ['srid', 'programme_code', 'mandal_lgd', 'financial_year', 'target_value', 'note_en', 'note_te'], tgtRows)}
create temp table _drda_tgt_r on commit drop as
  select t.*, p.id as programme_id, g.id as geo_unit_id
    from _drda_tgt t
    join proj.programmes p on p.code = t.programme_code and p.deleted_at is null
    left join geo.geo_units g on t.mandal_lgd is not null and g.lgd_code = t.mandal_lgd and g.level = 'mandal'
                              and g.district_id = (select district_id from _drda_ctx) and g.valid_to is null and g.deleted_at is null;
do $$
begin
  if (select count(*) from _drda_tgt_r) <> (select count(*) from _drda_tgt) or exists (select 1 from _drda_tgt_r where mandal_lgd is not null and geo_unit_id is null) then
    raise exception 'drda load: a target has an unknown programme or mandal';
  end if;
end $$;
insert into _drda_report (step, n)
select ${report('proj.targets: kept (changed or verified by a user since the load)')}, count(*)
  from proj.targets t join _drda_tgt_r s on t.source_system = ${ss} and t.source_record_id = s.srid
 where not (${untouched('t')});
with u as (
  update proj.targets t set target_value = s.target_value, source_note_en = s.note_en, source_note_te = s.note_te
    from _drda_tgt_r s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.target_value, t.source_note_en, t.source_note_te) is distinct from (s.target_value, s.note_en, s.note_te)
  returning 1)
insert into _drda_report (step, n) select ${report('proj.targets: updated')}, count(*) from u;
with i as (
  insert into proj.targets (district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit, source_note_en,
                            source_note_te, trust_level, data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), s.geo_unit_id, s.programme_id, s.financial_year, null, s.target_value, 'count',
         s.note_en, s.note_te, 'reported', 'internal', ${ss}, s.srid
    from _drda_tgt_r s
   where not exists (select 1 from proj.targets t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('proj.targets: inserted')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('proj.targets: not loaded (the district already has a live target for that scheme, place and year)')}, count(*)
  from _drda_tgt_r s where not exists (select 1 from proj.targets t where t.source_system = ${ss} and t.source_record_id = s.srid);

`);

  // ---- institutions
  out.push(`-- =============================================================================================
-- 4. Institution Registry: ${msRows.length} Mandal Samakhyas and ${fpoRows.length} FPOs (inst.institutions), FPO details and
--    registrations, FPO promoted_by MS links. Counts only; no person rows (OPEN_DECISIONS #10).
-- =============================================================================================
create temp table _drda_inst (srid text primary key, type_code text not null, mandal_lgd text not null, name_en text not null,
  official_code text) on commit drop;
${fill('_drda_inst', ['srid', 'type_code', 'mandal_lgd', 'name_en', 'official_code'], [...msRows, ...fpoRows])}
create temp table _drda_inst_r on commit drop as
  select s.*, g.id as geo_unit_id from _drda_inst s
    left join geo.geo_units g on g.lgd_code = s.mandal_lgd and g.level = 'mandal' and g.district_id = (select district_id from _drda_ctx)
                              and g.valid_to is null and g.deleted_at is null;
do $$ begin
  if exists (select 1 from _drda_inst_r where geo_unit_id is null) then raise exception 'drda load: an institution has an unknown mandal'; end if;
end $$;
insert into _drda_report (step, n)
select ${report('inst.institutions: kept (changed or verified by a user since the load)')}, count(*)
  from inst.institutions t join _drda_inst_r s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update inst.institutions t set name_en = s.name_en, official_code = s.official_code
    from _drda_inst_r s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.name_en, t.official_code) is distinct from (s.name_en, s.official_code)
  returning 1)
insert into _drda_report (step, n) select ${report('inst.institutions: updated')}, count(*) from u;
with i as (
  insert into inst.institutions (district_id, geo_unit_id, type_code, official_code, name_en, status, trust_level, data_class,
                                 source_system, source_record_id)
  select (select district_id from _drda_ctx), s.geo_unit_id, s.type_code, s.official_code, s.name_en, 'active', 'reported', 'internal', ${ss}, s.srid
    from _drda_inst_r s
   where not exists (select 1 from inst.institutions t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('inst.institutions: inserted')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('inst.institutions: not loaded (a live record of the district has the same official code)')}, count(*)
  from _drda_inst_r s where not exists (select 1 from inst.institutions t where t.source_system = ${ss} and t.source_record_id = s.srid);

-- Institutions of this batch, and for an FPO not loaded because the district already has it, that record (same code).
create temp table _drda_inst_id on commit drop as
  select s.srid, coalesce(
           (select t.id from inst.institutions t where t.source_system = ${ss} and t.source_record_id = s.srid and t.deleted_at is null),
           (select t.id from inst.institutions t where t.district_id = (select district_id from _drda_ctx) and t.type_code = s.type_code
               and s.official_code is not null and lower(t.official_code) = lower(s.official_code) and t.deleted_at is null limit 1)) as id,
         exists (select 1 from inst.institutions t where t.source_system = ${ss} and t.source_record_id = s.srid and t.deleted_at is null) as ours
    from _drda_inst_r s;

create temp table _drda_fpod (srid text primary key, inst_srid text not null, legal_form text not null, shareholders integer not null,
  as_of date not null, commodities text[] not null) on commit drop;
${fill('_drda_fpod', ['srid', 'inst_srid', 'legal_form', 'shareholders', 'as_of', 'commodities'], fpoDetailRows)}
insert into _drda_report (step, n)
select ${report('inst.fpo_details: kept (changed by a user since the load)')}, count(*)
  from inst.fpo_details t join _drda_fpod s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update inst.fpo_details t set legal_form = s.legal_form, shareholders_count = s.shareholders, shareholders_as_of = s.as_of,
         commodities = s.commodities
    from _drda_fpod s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.legal_form, t.shareholders_count, t.shareholders_as_of, t.commodities) is distinct from (s.legal_form, s.shareholders, s.as_of, s.commodities)
  returning 1)
insert into _drda_report (step, n) select ${report('inst.fpo_details: updated')}, count(*) from u;
with i as (
  insert into inst.fpo_details (district_id, institution_id, legal_form, shareholders_count, shareholders_as_of, commodities,
                                trust_level, data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), x.id, s.legal_form, s.shareholders, s.as_of, s.commodities, 'reported', 'internal', ${ss}, s.srid
    from _drda_fpod s join _drda_inst_id x on x.srid = s.inst_srid and x.ours
   where not exists (select 1 from inst.fpo_details t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('inst.fpo_details: inserted')}, count(*) from i;

create temp table _drda_reg (srid text primary key, inst_srid text not null, registration_type text not null, number text not null,
  note text not null) on commit drop;
${fill('_drda_reg', ['srid', 'inst_srid', 'registration_type', 'number', 'note'], regRows)}
insert into _drda_report (step, n)
select ${report('inst.registrations: kept (changed or verified by a user since the load)')}, count(*)
  from inst.registrations t join _drda_reg s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update inst.registrations t set number = s.number, note = s.note
    from _drda_reg s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')} and (t.number, t.note) is distinct from (s.number, s.note)
  returning 1)
insert into _drda_report (step, n) select ${report('inst.registrations: updated')}, count(*) from u;
with i as (
  insert into inst.registrations (district_id, institution_id, registration_type, number, compliance_status, note, trust_level,
                                  data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), x.id, s.registration_type, s.number, 'unknown', s.note, 'reported', 'internal', ${ss}, s.srid
    from _drda_reg s join _drda_inst_id x on x.srid = s.inst_srid and x.ours
   where not exists (select 1 from inst.registrations t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('inst.registrations: inserted')}, count(*) from i;

create temp table _drda_link (srid text primary key, parent_srid text not null, child_srid text not null, link_kind text not null,
  valid_from date not null, note text not null) on commit drop;
${fill('_drda_link', ['srid', 'parent_srid', 'child_srid', 'link_kind', 'valid_from', 'note'], linkRows)}
with u as (
  update inst.institution_links t set note = s.note
    from _drda_link s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')} and t.note is distinct from s.note
  returning 1)
insert into _drda_report (step, n) select ${report('inst.institution_links: updated')}, count(*) from u;
with i as (
  insert into inst.institution_links (district_id, parent_id, child_id, link_kind, valid_from, note, trust_level, data_class,
                                      source_system, source_record_id)
  select (select district_id from _drda_ctx), p.id, c.id, s.link_kind, s.valid_from, s.note, 'reported', 'internal', ${ss}, s.srid
    from _drda_link s
    join _drda_inst_id p on p.srid = s.parent_srid and p.ours
    join _drda_inst_id c on c.srid = s.child_srid and c.ours
   where not exists (select 1 from inst.institution_links t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('inst.institution_links: inserted (FPO promoted_by MS)')}, count(*) from i;

`);

  // ---- IFC
  out.push(`-- =============================================================================================
-- 5. Integrated Farming Clusters (ifc.clusters) and the villages they cover (ifc.cluster_areas)
-- =============================================================================================
create temp table _drda_ifc (srid text primary key, mandal_lgd text not null, cluster_code text not null, name_en text not null,
  phase text not null, fpo_srid text, target_households integer not null, notes text not null) on commit drop;
${fill('_drda_ifc', ['srid', 'mandal_lgd', 'cluster_code', 'name_en', 'phase', 'fpo_srid', 'target_households', 'notes'], clusterRows)}
create temp table _drda_ifc_r on commit drop as
  select s.*, g.id as geo_unit_id, x.id as fpo_id
    from _drda_ifc s
    left join geo.geo_units g on g.lgd_code = s.mandal_lgd and g.level = 'mandal' and g.district_id = (select district_id from _drda_ctx)
                              and g.valid_to is null and g.deleted_at is null
    left join _drda_inst_id x on x.srid = s.fpo_srid;
do $$ begin
  if exists (select 1 from _drda_ifc_r where geo_unit_id is null) then raise exception 'drda load: a cluster has an unknown mandal'; end if;
end $$;
insert into _drda_report (step, n)
select ${report('ifc.clusters: kept (changed or verified by a user since the load)')}, count(*)
  from ifc.clusters t join _drda_ifc_r s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update ifc.clusters t set name_en = s.name_en, phase = s.phase, target_households = s.target_households, notes = s.notes,
         linked_fpo_institution_id = s.fpo_id
    from _drda_ifc_r s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.name_en, t.phase, t.target_households, t.notes, t.linked_fpo_institution_id) is distinct from (s.name_en, s.phase, s.target_households, s.notes, s.fpo_id)
  returning 1)
insert into _drda_report (step, n) select ${report('ifc.clusters: updated')}, count(*) from u;
with i as (
  insert into ifc.clusters (district_id, geo_unit_id, cluster_code, name_en, phase, linked_fpo_institution_id, target_households, notes,
                            trust_level, data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), s.geo_unit_id, s.cluster_code, s.name_en, s.phase, s.fpo_id, s.target_households, s.notes,
         'reported', 'internal', ${ss}, s.srid
    from _drda_ifc_r s
   where not exists (select 1 from ifc.clusters t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('ifc.clusters: inserted')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('ifc.clusters: not loaded (the district already has a live cluster with that code)')}, count(*)
  from _drda_ifc_r s where not exists (select 1 from ifc.clusters t where t.source_system = ${ss} and t.source_record_id = s.srid);

create temp table _drda_area (srid text primary key, cluster_srid text not null, village_lgd text not null) on commit drop;
${fill('_drda_area', ['srid', 'cluster_srid', 'village_lgd'], areaRows)}
with i as (
  insert into ifc.cluster_areas (cluster_id, district_id, area_unit_id, trust_level, data_class, source_system, source_record_id)
  select c.id, c.district_id, g.id, 'reported', 'internal', ${ss}, s.srid
    from _drda_area s
    join ifc.clusters c on c.source_system = ${ss} and c.source_record_id = s.cluster_srid and c.deleted_at is null
    join geo.geo_units g on g.lgd_code = s.village_lgd and g.level = 'village' and g.district_id = c.district_id
                         and g.valid_to is null and g.deleted_at is null
   where not exists (select 1 from ifc.cluster_areas t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('ifc.cluster_areas: inserted (LGD villages)')}, count(*) from i;

`);

  // ---- CHC
  out.push(`-- =============================================================================================
-- 6. Custom Hiring Centres (chc.centres) and their implements (chc.equipment)
-- =============================================================================================
create temp table _drda_chc (srid text primary key, mandal_lgd text not null, name_en text not null, status text not null,
  managed_by_kind text, fpo_srid text, notes text not null) on commit drop;
${fill('_drda_chc', ['srid', 'mandal_lgd', 'name_en', 'status', 'managed_by_kind', 'fpo_srid', 'notes'], centreRows)}
create temp table _drda_chc_r on commit drop as
  select s.*, g.id as geo_unit_id, x.id as fpo_id
    from _drda_chc s
    left join geo.geo_units g on g.lgd_code = s.mandal_lgd and g.level = 'mandal' and g.district_id = (select district_id from _drda_ctx)
                              and g.valid_to is null and g.deleted_at is null
    left join _drda_inst_id x on x.srid = s.fpo_srid;
do $$ begin
  if exists (select 1 from _drda_chc_r where geo_unit_id is null) then raise exception 'drda load: a CHC has an unknown mandal'; end if;
end $$;
insert into _drda_report (step, n)
select ${report('chc.centres: kept (changed or verified by a user since the load)')}, count(*)
  from chc.centres t join _drda_chc_r s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update chc.centres t set name_en = s.name_en, status = s.status, notes = s.notes,
         managed_by_kind = case when s.fpo_id is null then null else s.managed_by_kind end, managed_by_institution_id = s.fpo_id
    from _drda_chc_r s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')}
     and (t.name_en, t.status, t.notes, t.managed_by_institution_id) is distinct from (s.name_en, s.status, s.notes, s.fpo_id)
  returning 1)
insert into _drda_report (step, n) select ${report('chc.centres: updated')}, count(*) from u;
with i as (
  insert into chc.centres (district_id, geo_unit_id, name_en, status, managed_by_kind, managed_by_institution_id, notes, trust_level,
                           data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), s.geo_unit_id, s.name_en, s.status, case when s.fpo_id is null then null else s.managed_by_kind end,
         s.fpo_id, s.notes, 'reported', 'internal', ${ss}, s.srid
    from _drda_chc_r s
   where not exists (select 1 from chc.centres t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('chc.centres: inserted')}, count(*) from i;

create temp table _drda_eq (srid text primary key, centre_srid text not null, equipment_type text not null, label text not null) on commit drop;
${fill('_drda_eq', ['srid', 'centre_srid', 'equipment_type', 'label'], equipmentRows)}
with i as (
  insert into chc.equipment (centre_id, district_id, equipment_type, label, is_working, trust_level, data_class, source_system, source_record_id)
  select c.id, c.district_id, s.equipment_type, s.label, true, 'reported', 'internal', ${ss}, s.srid
    from _drda_eq s
    join chc.centres c on c.source_system = ${ss} and c.source_record_id = s.centre_srid and c.deleted_at is null
   where not exists (select 1 from chc.equipment t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('chc.equipment: inserted')}, count(*) from i;

`);

  // ---- commodities
  out.push(`-- =============================================================================================
-- 7. Commodity register (mkt.commodities, platform vocabulary): only while it holds no live row of another source
--    (demo rows aside), and each code only when no live row has it.
-- =============================================================================================
create temp table _drda_com (srid text primary key, code text not null, name_en text not null, name_te text, source_note text not null,
  sort_order integer not null) on commit drop;
${fill('_drda_com', ['srid', 'code', 'name_en', 'name_te', 'source_note', 'sort_order'], commodityRows)}
create temp table _drda_com_gate on commit drop as
  select not exists (select 1 from mkt.commodities c where c.deleted_at is null and c.source_system <> ${ss}
                       and c.source_system not like 'demo%') as open;
insert into _drda_report (step, n)
select ${report('mkt.commodities: not loaded (the register already holds commodities of another source)')}, count(*)
  from _drda_com where not (select open from _drda_com_gate);
with i as (
  insert into mkt.commodities (code, kind, name_en, name_te, source_note, sort_order, source_system, source_record_id)
  select s.code, 'produce', s.name_en, s.name_te, s.source_note, s.sort_order, ${ss}, s.srid
    from _drda_com s
   where (select open from _drda_com_gate)
     and not exists (select 1 from mkt.commodities t where t.source_system = ${ss} and t.source_record_id = s.srid)
     and not exists (select 1 from mkt.commodities t where t.code = s.code and t.deleted_at is null)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('mkt.commodities: inserted')}, count(*) from i;

`);

  // ---- content
  out.push(`-- =============================================================================================
-- 8. Website Manager drafts (content.pages + content.page_translations), status draft. Never published here: the PD
--    approves and the District Admin publishes in the portal (OPEN_DECISIONS #15).
-- =============================================================================================
create temp table _drda_page (srid text primary key, kind text not null, slug text not null, category text, sort_order integer not null) on commit drop;
${fill('_drda_page', ['srid', 'kind', 'slug', 'category', 'sort_order'], pageRows)}
with i as (
  insert into content.pages (district_id, kind, slug, category, sort_order, status, trust_level, data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), s.kind, s.slug, s.category, s.sort_order, 'draft', 'reported', 'public', ${ss}, s.srid
    from _drda_page s
   where not exists (select 1 from content.pages t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('content.pages: inserted (draft)')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('content.pages: not loaded (the district already has a live page with that slug)')}, count(*)
  from _drda_page s where not exists (select 1 from content.pages t where t.source_system = ${ss} and t.source_record_id = s.srid);

create temp table _drda_tr (srid text primary key, page_srid text not null, locale text not null, title text not null, summary text,
  body_text text not null) on commit drop;
${fill('_drda_tr', ['srid', 'page_srid', 'locale', 'title', 'summary', 'body_text'], translationRows)}
insert into _drda_report (step, n)
select ${report('content.page_translations: kept (edited in the Website Manager since the load)')}, count(*)
  from content.page_translations t join _drda_tr s on t.source_system = ${ss} and t.source_record_id = s.srid where not (${untouched('t')});
with u as (
  update content.page_translations t set title = s.title, summary = s.summary, body_text = s.body_text
    from _drda_tr s, content.pages p
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')} and p.id = t.page_id and p.status = 'draft'
     and (t.title, t.summary, t.body_text) is distinct from (s.title, s.summary, s.body_text)
  returning 1)
insert into _drda_report (step, n) select ${report('content.page_translations: updated')}, count(*) from u;
with i as (
  insert into content.page_translations (page_id, district_id, locale, title, summary, body_text, data_class, source_system, source_record_id)
  select p.id, p.district_id, s.locale, s.title, s.summary, s.body_text, 'public', ${ss}, s.srid
    from _drda_tr s
    join content.pages p on p.source_system = ${ss} and p.source_record_id = s.page_srid and p.deleted_at is null and p.status = 'draft'
   where not exists (select 1 from content.page_translations t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('content.page_translations: inserted')}, count(*) from i;

`);

  // ---- product catalogue drafts
  out.push(`-- =============================================================================================
-- 9. Product catalogue drafts (content.products), status draft: ${productRows.length} products named in the DRDA list, with the
--    category assigned by review and no price, unit, producer or consent (the list has none; nothing is invented). Never
--    published here: staff add the producer type and the recorded consent, the PD approves and the District Admin publishes.
-- =============================================================================================
create temp table _drda_prod (srid text primary key, slug text not null, category text not null, name_en text not null, name_te text,
  te_working boolean not null, sort_order integer not null) on commit drop;
${fill('_drda_prod', ['srid', 'slug', 'category', 'name_en', 'name_te', 'te_working', 'sort_order'], productRows)}
insert into _drda_report (step, n)
select ${report('content.products: kept (edited in the Website Manager since the load, or no longer a draft)')}, count(*)
  from content.products t join _drda_prod s on t.source_system = ${ss} and t.source_record_id = s.srid
 where not (${untouched('t')}) or t.status <> 'draft';
with u as (
  update content.products t set category = s.category, name_en = s.name_en, name_te = s.name_te, te_working_translation = s.te_working,
         sort_order = s.sort_order
    from _drda_prod s
   where t.source_system = ${ss} and t.source_record_id = s.srid and ${untouched('t')} and t.status = 'draft'
     and (t.category, t.name_en, t.name_te, t.te_working_translation, t.sort_order)
         is distinct from (s.category, s.name_en, s.name_te, s.te_working, s.sort_order)
  returning 1)
insert into _drda_report (step, n) select ${report('content.products: updated')}, count(*) from u;
with i as (
  insert into content.products (district_id, slug, category, name_en, name_te, te_working_translation, sort_order, status, trust_level,
                                data_class, source_system, source_record_id)
  select (select district_id from _drda_ctx), s.slug, s.category, s.name_en, s.name_te, s.te_working, s.sort_order, 'draft', 'reported',
         'public', ${ss}, s.srid
    from _drda_prod s
   where not exists (select 1 from content.products t where t.source_system = ${ss} and t.source_record_id = s.srid)
  on conflict do nothing
  returning 1)
insert into _drda_report (step, n) select ${report('content.products: inserted (draft)')}, count(*) from i;
insert into _drda_report (step, n)
select ${report('content.products: not loaded (the district already has a live product with that slug)')}, count(*)
  from _drda_prod s where not exists (select 1 from content.products t where t.source_system = ${ss} and t.source_record_id = s.srid);

`);

  out.push(`-- Summary (what was done; zero rows are left out except the inserts).
select step, n from _drda_report where n > 0 or step like '%: inserted%' order by seq;

commit;
`);

  // ---------------------------------------------------------------- remove.sql
  const tables = [
    'content.products', 'content.page_translations', 'content.pages', 'content.posts', 'chc.equipment', 'chc.centres', 'ifc.cluster_areas', 'ifc.clusters',
    'inst.institution_links', 'inst.registrations', 'inst.fpo_details', 'inst.institutions', 'mkt.commodities', 'proj.targets',
    'proj.aggregate_reports',
  ];
  const userChanged = tables.map((t) => `select ${sqlString(t)} as tbl, count(*) as n from ${t} x where ${mine('x')} and not (${untouched('x')})`).join('\n       union all ');
  const refs: [string, string][] = [
    ['inst.institution_links (links of other records to this batch\'s institutions)',
      `select count(*) from inst.institution_links l where not (${mine('l')}) and l.deleted_at is null and (l.parent_id in (select id from _b_inst) or l.child_id in (select id from _b_inst))`],
    ['inst.registrations / fpo_details / shg_details added by users',
      `select (select count(*) from inst.registrations r where not (${mine('r')}) and r.deleted_at is null and r.institution_id in (select id from _b_inst))
            + (select count(*) from inst.fpo_details r where not (${mine('r')}) and r.deleted_at is null and r.institution_id in (select id from _b_inst))
            + (select count(*) from inst.shg_details r where r.deleted_at is null and r.institution_id in (select id from _b_inst))`],
    ['chc.centres managed by this batch\'s FPOs', `select count(*) from chc.centres c where not (${mine('c')}) and c.managed_by_institution_id in (select id from _b_inst)`],
    ['ifc.clusters linked to this batch\'s FPOs', `select count(*) from ifc.clusters c where not (${mine('c')}) and c.linked_fpo_institution_id in (select id from _b_inst)`],
    ['mkt producers and matches', `select (select count(*) from mkt.lot_producers p where p.institution_id in (select id from _b_inst))
            + (select count(*) from mkt.lot_matches m where m.institution_id in (select id from _b_inst))`],
    ['mkt lots and enquiries of this batch\'s commodities', `select (select count(*) from mkt.lots l where l.commodity_id in (select id from mkt.commodities c where ${mine('c')}))
            + (select count(*) from mkt.enquiries e where e.commodity_id in (select id from mkt.commodities c where ${mine('c')}))`],
    ['proj.links to this batch\'s institutions, clusters or centres', `select count(*) from proj.links l where l.institution_id in (select id from _b_inst)
            or l.ifc_cluster_id in (select id from ifc.clusters c where ${mine('c')}) or l.chc_centre_id in (select id from chc.centres c where ${mine('c')})`],
    ['CHC registers added by users', `select (select count(*) from chc.equipment e where not (${mine('e')}) and e.centre_id in (select id from chc.centres c where ${mine('c')}))
            + (select count(*) from chc.rate_cards e where e.centre_id in (select id from chc.centres c where ${mine('c')}))
            + (select count(*) from chc.bookings e where e.centre_id in (select id from chc.centres c where ${mine('c')}))
            + (select count(*) from chc.maintenance e where e.centre_id in (select id from chc.centres c where ${mine('c')}))`],
    ['IFC registers added by users', `select (select count(*) from ifc.cluster_areas a where not (${mine('a')}) and a.cluster_id in (select id from ifc.clusters c where ${mine('c')}))
            + (select count(*) from ifc.plan_lines a where a.cluster_id in (select id from ifc.clusters c where ${mine('c')}))
            + (select count(*) from ifc.lscs a where a.cluster_id in (select id from ifc.clusters c where ${mine('c')}))`],
    ['mkt lots of this batch\'s products', `select count(*) from mkt.lots l where l.product_id in (select id from content.products p where ${mine('p')})`],
    ['page translations added by users', `select count(*) from content.page_translations t where not (${mine('t')}) and t.page_id in (select id from content.pages p where ${mine('p')})`],
  ];
  const rm: string[] = [];
  rm.push(`-- GENERATED FILE: do not edit by hand. Regenerate with \`pnpm --filter @serp/drda-data gen\` (tools/drda-data).
-- Removes DRDA data batch ${batch.id} (${batch.submitted_by_en}, submission of ${batch.submitted_on}): every row with
-- source_system = '${SS}' and a source_record_id starting with '${prefix}', in one transaction, nothing else
-- (the success-story drafts loaded by apply.mjs included). For a resubmission: run this, then the new batch's load.sql.
-- Refuses while rows outside the batch still reference batch rows. Refuses while users have changed batch rows (verified,
-- edited or soft-deleted them) unless the session sets drda.remove_user_changed = 'on' first (apply.mjs --remove --force).
-- Hard delete of the batch rows (an approved purge, DATABASE_DESIGN §2); the audit log keeps every deleted row.
set standard_conforming_strings = on;
begin;
create temp table _drda_rm (seq serial primary key, step text not null, n integer not null) on commit drop;
create temp table _b_inst on commit drop as select id from inst.institutions x where ${mine('x')};

do $$
declare
  v_changed text;
  v_refs    text := '';
  v_n       bigint;
begin
  select string_agg(tbl || ' ' || n, ', ') into v_changed
    from (${userChanged}) q where n > 0;
  if v_changed is not null and coalesce(current_setting('drda.remove_user_changed', true), '') <> 'on' then
    raise exception 'drda remove: rows of batch ${batch.id} were changed by users since the load (%). Review them; to remove anyway set drda.remove_user_changed = ''on'' in the session first', v_changed;
  end if;
${refs.map(([label, q]) => `  ${q.replace(/^select /, 'select ')} into v_n;\n  if v_n > 0 then v_refs := v_refs || ${sqlString(label)} || ' ' || v_n || '; '; end if;`).join('\n')}
  if v_refs <> '' then
    raise exception 'drda remove: rows outside batch ${batch.id} still reference it: %', v_refs;
  end if;
end $$;

`);
  for (const t of tables) {
    rm.push(`with d as (delete from ${t} x where ${mine('x')} returning 1)
insert into _drda_rm (step, n) select ${sqlString(`${t}: deleted`)}, count(*) from d;`);
    if (t === 'proj.targets') {
      rm.push(`with d as (
  delete from proj.programme_districts pd
   where pd.note_en = ${lit(enableNote)} and ${untouched('pd')}
     and not exists (select 1 from proj.targets t where t.district_id = pd.district_id and t.programme_id = pd.programme_id and t.deleted_at is null)
  returning 1)
insert into _drda_rm (step, n) select 'proj.programme_districts: deleted (enabled by this batch, unchanged, no other targets)', count(*) from d;`);
    }
  }
  rm.push(`
select step, n from _drda_rm order by seq;
commit;
`);

  return [
    { name: 'load.sql', content: out.join('') },
    { name: 'remove.sql', content: rm.join('\n') },
  ];
}
