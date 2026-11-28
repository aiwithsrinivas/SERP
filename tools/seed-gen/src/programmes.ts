import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { z } from 'zod';
import { chunk, sqlJsonb, sqlLiteral, sqlRow, sqlString, sqlTextArray, type SqlValue } from './sql.ts';

/**
 * PD dashboard slice 1 (DATABASE_DESIGN §14.1.1): the indicator registry, the programme registry, the role default
 * dashboards and the SERP reference figures (REFERENCE_DATA_SERP §1-8, State and Parvathipuram Manyam only).
 * Configuration (indicators, programmes, dashboards, widgets) is insert-if-missing: the Super Admin owns it after the
 * first load. Reference figures are owned by the capture: upserted on their stable source_record_id and updated only
 * when the transcription changed. No district is named in code: districts are LGD codes in the data file.
 */

const code = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/);
const word = z.string().regex(/^[a-z][a-z0-9_]*$/);
const text = (max: number) => z.string().min(1).max(max);

export const IndicatorsFile = z.object({
  indicators: z.array(z.object({
    code,
    category: word,
    unit: z.enum(['count', 'percent', 'inr_crore', 'acres', 'tonnes']),
    shape: z.enum(['value', 'pair']).default('value'),
    dimension: z.enum(['none', 'programme', 'sector']).default('none'),
    direction: z.enum(['up', 'down', 'none']).default('up'),
    /** aggregate = proj.aggregate_reports; register = a live register count first (OPEN_DECISIONS #82, #93). */
    method: z.enum(['aggregate', 'register']).default('aggregate'),
    name_en: text(160),
    name_te: text(200),
    definition_en: text(1000),
    definition_te: text(1500),
    definition_note_en: text(1000).optional(),
    target_label_en: text(60).optional(),
    target_label_te: text(80).optional(),
    achieved_label_en: text(60).optional(),
    achieved_label_te: text(80).optional(),
  }).refine((i) => i.shape === 'value' || (i.target_label_en && i.achieved_label_en && i.target_label_te && i.achieved_label_te),
    'a pair indicator needs target and achieved labels in te and en')).min(1),
});

export const ProgrammesFile = z.object({
  programmes: z.array(z.object({
    code,
    category: z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$/),
    name_en: text(160),
    /** Telugu name, only where the source supplies one (insert-if-missing like the rest of the row). */
    name_te: text(200).optional(),
    full_name_en: text(300).optional(),
    name_confirmed: z.boolean(),
    name_note_en: text(500).optional(),
  })).min(1),
});

export const DashboardsFile = z.object({
  dashboards: z.array(z.object({
    key: word,
    template: word,
    name_en: text(120),
    name_te: text(160),
    description_en: text(1000),
    view_permission: code,
    placement: z.enum(['home', 'page']).default('home'),
    priority: z.number().int(),
    widgets: z.array(z.object({
      kind: z.enum(['kpi', 'livelihood_sectors', 'entrepreneur_split', 'targets_board', 'credit_linkages', 'fnhw']),
      indicator: code,
      of: code.optional(),
      sub: z.array(code).default([]),
      programme: code.optional(),
      settings: z.record(z.string(), z.unknown()).default({}),
    })).min(1),
  })).min(1),
});

const flagged = z.object({
  value: z.number().optional(),
  pair: z.tuple([z.number(), z.number()]).optional(),
  flag: z.enum(['sources_disagree', 'needs_reconciliation']).optional(),
  note_en: text(1000).optional(),
}).refine((v) => (v.value === undefined) !== (v.pair === undefined), 'give either value or pair');
const cell = z.union([z.number(), z.tuple([z.number(), z.number()]), flagged]);

export const ReferenceFile = z.object({
  captured_on: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  /** Column key -> LGD district code; null = the state view. */
  scopes: z.record(word, z.string().regex(/^[0-9]+$/).nullable()),
  captures: z.record(word, z.object({
    source_system: word,
    period_label: text(120),
    note_en: text(400),
    note_te: text(600),
  })),
  sections: z.array(z.object({
    ref: z.string().min(1),
    capture: word,
    title_en: text(200),
    title_te: text(300),
    indicator: code.optional(),
    rows: z.array(z.object({
      indicator: code.optional(),
      programme: code.optional(),
      sector: word.optional(),
    }).catchall(cell)).min(1),
  })).min(1),
});

export interface ProgrammeInputs {
  indicators: z.infer<typeof IndicatorsFile>['indicators'];
  programmes: z.infer<typeof ProgrammesFile>['programmes'];
  dashboards: z.infer<typeof DashboardsFile>['dashboards'];
  reference: z.infer<typeof ReferenceFile>;
}

const json = <T>(schema: z.ZodType<T>, file: string): T => schema.parse(JSON.parse(readFileSync(file, 'utf8')));

export function loadProgrammeInputs(catalogueDir: string): ProgrammeInputs {
  return {
    indicators: json(IndicatorsFile, join(catalogueDir, 'indicators.json')).indicators,
    programmes: json(ProgrammesFile, join(catalogueDir, 'programmes.json')).programmes,
    dashboards: json(DashboardsFile, join(catalogueDir, 'dashboards.json')).dashboards,
    reference: json(ReferenceFile, join(catalogueDir, 'reference_serp.json')),
  };
}

/** One reference figure row, ready for SQL. */
export interface ReferenceRow {
  scopeKey: string;
  lgd: string | null;
  indicator: string;
  programme: string | null;
  sector: string | null;
  value: number | null;
  target: number | null;
  achieved: number | null;
  sourceSystem: string;
  sourceRecordId: string;
  periodLabel: string;
  noteEn: string;
  noteTe: string;
  flag: string | null;
  flagNote: string | null;
}

/** Expands the sections of reference_serp.json into one row per (row × scope) and checks them against the registries. */
export function referenceRows(inputs: ProgrammeInputs, lgdDistricts: ReadonlySet<string>): ReferenceRow[] {
  const ref = inputs.reference;
  const indicators = new Map(inputs.indicators.map((i) => [i.code, i]));
  const programmes = new Set(inputs.programmes.map((p) => p.code));
  for (const [key, lgd] of Object.entries(ref.scopes)) {
    if (lgd !== null && !lgdDistricts.has(lgd)) throw new Error(`reference_serp.json scope ${key}: unknown LGD district ${lgd}`);
  }
  const rows: ReferenceRow[] = [];
  const ids = new Set<string>();
  for (const section of ref.sections) {
    const capture = ref.captures[section.capture];
    if (!capture) throw new Error(`reference_serp.json ${section.ref}: unknown capture ${section.capture}`);
    for (const row of section.rows) {
      const indicatorCode = row.indicator ?? section.indicator;
      const ind = indicatorCode ? indicators.get(indicatorCode) : undefined;
      if (!ind) throw new Error(`reference_serp.json ${section.ref}: unknown indicator ${indicatorCode ?? '(none)'}`);
      const programme = row.programme ?? null;
      const sector = row.sector ?? null;
      if (programme !== null && !programmes.has(programme)) throw new Error(`reference_serp.json ${section.ref}: unknown programme ${programme}`);
      if ((ind.dimension === 'programme') !== (programme !== null) || (ind.dimension === 'sector') !== (sector !== null)) {
        throw new Error(`reference_serp.json ${section.ref} ${ind.code}: programme/sector do not match the indicator dimension ${ind.dimension}`);
      }
      const scopes = Object.keys(row).filter((k) => !['indicator', 'programme', 'sector'].includes(k));
      if (scopes.length === 0) throw new Error(`reference_serp.json ${section.ref} ${ind.code}: no values`);
      for (const scopeKey of scopes) {
        if (!Object.hasOwn(ref.scopes, scopeKey)) throw new Error(`reference_serp.json ${section.ref}: unknown scope ${scopeKey}`);
        const lgd = ref.scopes[scopeKey] ?? null;
        const raw = cell.parse(row[scopeKey]);
        const obj = typeof raw === 'number' ? { value: raw } : Array.isArray(raw) ? { pair: raw } : raw;
        const pair = 'pair' in obj && obj.pair ? obj.pair : null;
        const value = 'value' in obj && obj.value !== undefined ? obj.value : null;
        if ((ind.shape === 'pair') !== (pair !== null)) throw new Error(`reference_serp.json ${section.ref} ${ind.code}: shape is ${ind.shape}`);
        for (const n of pair ?? [value ?? 0]) {
          if (n < 0) throw new Error(`reference_serp.json ${section.ref} ${ind.code}: negative value`);
          if (ind.unit === 'count' && !Number.isInteger(n)) throw new Error(`reference_serp.json ${section.ref} ${ind.code}: a count is whole`);
          if (ind.unit === 'percent' && n > 100) throw new Error(`reference_serp.json ${section.ref} ${ind.code}: % above 100`);
        }
        const sourceRecordId = [section.capture, lgd ?? 'state', ind.code, programme ?? '-', sector ?? '-'].join(':');
        if (ids.has(`${capture.source_system}|${sourceRecordId}`)) throw new Error(`reference_serp.json: duplicate figure ${sourceRecordId}`);
        ids.add(`${capture.source_system}|${sourceRecordId}`);
        rows.push({
          scopeKey, lgd, indicator: ind.code, programme, sector,
          value, target: pair ? pair[0] : null, achieved: pair ? pair[1] : null,
          sourceSystem: capture.source_system, sourceRecordId, periodLabel: capture.period_label,
          noteEn: `${capture.note_en}. ${section.title_en} (REFERENCE_DATA_SERP ${section.ref}).`,
          noteTe: `${capture.note_te}. ${section.title_te}.`,
          flag: 'flag' in obj ? obj.flag ?? null : null,
          flagNote: 'note_en' in obj ? obj.note_en ?? null : null,
        });
      }
    }
  }
  return rows;
}

function validate(inputs: ProgrammeInputs, permissionCodes: ReadonlySet<string>): void {
  const seen = (what: string, list: readonly string[]) => {
    const s = new Set<string>();
    for (const c of list) {
      if (s.has(c)) throw new Error(`${what} ${c}: duplicate`);
      s.add(c);
    }
    return s;
  };
  const indicators = seen('indicator', inputs.indicators.map((i) => i.code));
  const programmes = seen('programme', inputs.programmes.map((p) => p.code));
  seen('dashboard', inputs.dashboards.map((d) => d.key));
  for (const d of inputs.dashboards) {
    if (!permissionCodes.has(d.view_permission)) throw new Error(`dashboard ${d.key}: unknown permission ${d.view_permission}`);
    for (const w of d.widgets) {
      for (const c of [w.indicator, ...(w.of ? [w.of] : []), ...w.sub]) {
        if (!indicators.has(c)) throw new Error(`dashboard ${d.key}: unknown indicator ${c}`);
      }
      if (w.programme && !programmes.has(w.programme)) throw new Error(`dashboard ${d.key}: unknown programme ${w.programme}`);
    }
  }
}

const HEADER = (title: string, source: string) => [
  '-- GENERATED FILE: do not edit by hand.',
  '-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).',
  `-- ${title}`,
  `-- Source: ${source}`,
  'set standard_conforming_strings = on;',
  '',
].join('\n');

const opt = (v: string | undefined): SqlValue => v ?? null;

export function programmesSeed(inputs: ProgrammeInputs, permissionCodes: ReadonlySet<string>, lgdDistricts: ReadonlySet<string>): string {
  validate(inputs, permissionCodes);
  const rows = referenceRows(inputs, lgdDistricts);
  const ref = inputs.reference;
  const out: string[] = [HEADER(
    `PD dashboard slice 1: ${inputs.indicators.length} indicators, ${inputs.programmes.length} programmes, ${inputs.dashboards.length} role default dashboard(s), ${rows.length} SERP reference figures (captured ${ref.captured_on}).`,
    'supabase/seed/data/{indicators,programmes,dashboards,reference_serp}.json (docs/REFERENCE_DATA_SERP.md §1-8: State and Parvathipuram Manyam columns only; trust_level = reference).',
  )];

  // Categories keep the order of the file (SERP board order) through sort_order.
  const order = new Map<string, number>();
  const nextOrder = (category: string) => {
    const n = (order.get(category) ?? 0) + 10;
    order.set(category, n);
    return n;
  };

  out.push('-- Indicator registry. Insert-if-missing: the Super Admin owns definitions after the first load.');
  out.push('insert into config.indicators (code, category_code, name_en, name_te, definition_en, definition_te, definition_note_en, unit, shape,');
  out.push('                               target_label_en, target_label_te, achieved_label_en, achieved_label_te, direction, dimension, method, sort_order) values');
  out.push(inputs.indicators.map((i) => `  ${sqlRow([
    i.code, i.category, i.name_en, i.name_te, i.definition_en, i.definition_te, opt(i.definition_note_en), i.unit, i.shape,
    opt(i.target_label_en), opt(i.target_label_te), opt(i.achieved_label_en), opt(i.achieved_label_te), i.direction, i.dimension,
    i.method, nextOrder(`i:${i.category}`),
  ])}`).join(',\n'));
  out.push('on conflict (code) do nothing;\n');

  out.push('-- Programme registry (ADR-17: schemes and fund lines are data). Insert-if-missing.');
  out.push('insert into proj.programmes (code, category_code, name_en, name_te, full_name_en, name_confirmed, name_note_en, sort_order) values');
  out.push(inputs.programmes.map((p) => `  ${sqlRow([
    p.code, p.category, p.name_en, opt(p.name_te), opt(p.full_name_en), p.name_confirmed, opt(p.name_note_en), nextOrder(`p:${p.category}`),
  ])}`).join(',\n'));
  out.push('on conflict on constraint programmes_code_uniq do nothing;\n');

  out.push('-- Role default dashboards and their widgets (ROLE_PERMISSION_MATRIX §5). Insert-if-missing.');
  out.push('insert into config.dashboards (key, template, name_en, name_te, description_en, view_permission, placement, priority) values');
  out.push(inputs.dashboards.map((d) => `  ${sqlRow([d.key, d.template, d.name_en, d.name_te, d.description_en, d.view_permission, d.placement, d.priority])}`).join(',\n'));
  out.push('on conflict on constraint dashboards_key_uniq do nothing;\n');
  out.push('insert into config.dashboard_widgets (dashboard_id, seq, kind, indicator_code, of_indicator_code, sub_indicator_codes, programme_code, settings)');
  out.push('select d.id, v.seq, v.kind, v.indicator_code, v.of_indicator_code, v.sub_indicator_codes, v.programme_code, v.settings');
  out.push('  from (values');
  out.push(inputs.dashboards.flatMap((d) => d.widgets.map((w, i) => `    (${[
    sqlString(d.key), sqlLiteral((i + 1) * 10), sqlString(w.kind), sqlString(w.indicator), sqlLiteral(w.of ?? null),
    sqlTextArray(w.sub), sqlLiteral(w.programme ?? null), sqlJsonb(w.settings),
  ].join(', ')})`)).join(',\n'));
  out.push('  ) as v(dashboard_key, seq, kind, indicator_code, of_indicator_code, sub_indicator_codes, programme_code, settings)');
  out.push('  join config.dashboards d on d.key = v.dashboard_key');
  out.push('on conflict (dashboard_id, seq) where deleted_at is null do nothing;\n');
  out.push('-- Dashboard designer (DATABASE_DESIGN §14.1.5): the widgets of each home dashboard become the published version 1 of');
  out.push('-- its state template. Insert-if-missing: versions made in the designer are never touched.');
  out.push('select config.dashboard_seed_layouts();\n');

  out.push(`-- SERP reference figures (trust_level = reference, read-only for every signed-in user; proj.tg_aggregate_guard).`);
  out.push(`-- Upserted on (source_system, source_record_id); updated only when the transcription changed.`);
  for (const part of chunk(rows, 200)) {
    out.push('insert into proj.aggregate_reports as r (district_id, indicator_code, programme_id, sector_code, value, target_value, achieved_value,');
    out.push('                                        unit, as_of, period_label, captured_on, source_note_en, source_note_te, quality_flag,');
    out.push('                                        quality_note_en, trust_level, data_class, source_system, source_record_id)');
    out.push(`select d.id, v.indicator_code, p.id, v.sector_code::text, v.value::numeric, v.target_value::numeric, v.achieved_value::numeric, i.unit,`);
    out.push(`       ${sqlString(ref.captured_on)}::date, v.period_label, ${sqlString(ref.captured_on)}::date, v.note_en, v.note_te, v.quality_flag::text,`);
    out.push(`       v.quality_note_en::text, 'reference', 'internal', v.source_system, v.source_record_id`);
    out.push('  from (values');
    out.push(part.map((x) => `    ${sqlRow([
      x.lgd, x.indicator, x.programme, x.sector, x.value, x.target, x.achieved, x.periodLabel, x.noteEn, x.noteTe, x.flag, x.flagNote,
      x.sourceSystem, x.sourceRecordId,
    ])}`).join(',\n'));
    out.push('  ) as v(lgd_code, indicator_code, programme_code, sector_code, value, target_value, achieved_value, period_label, note_en, note_te,');
    out.push('         quality_flag, quality_note_en, source_system, source_record_id)');
    out.push('  join config.indicators i on i.code = v.indicator_code');
    out.push('  left join core.districts d on d.lgd_code = v.lgd_code::text');
    out.push('  left join proj.programmes p on p.code = v.programme_code::text');
    out.push(` where v.lgd_code is null or d.id is not null
on conflict (source_system, source_record_id) where source_record_id is not null
do update set value = excluded.value, target_value = excluded.target_value, achieved_value = excluded.achieved_value,
              period_label = excluded.period_label, source_note_en = excluded.source_note_en, source_note_te = excluded.source_note_te,
              quality_flag = excluded.quality_flag, quality_note_en = excluded.quality_note_en
  where (r.value, r.target_value, r.achieved_value, r.period_label, r.source_note_en, r.source_note_te, r.quality_flag, r.quality_note_en)
        is distinct from (excluded.value, excluded.target_value, excluded.achieved_value, excluded.period_label, excluded.source_note_en,
                          excluded.source_note_te, excluded.quality_flag, excluded.quality_note_en);
`);
  }

  const perScope = new Map<string, number>();
  for (const r of rows) perScope.set(r.lgd ?? 'state', (perScope.get(r.lgd ?? 'state') ?? 0) + 1);
  const checks = [...perScope.entries()].map(([lgd, n]) => lgd === 'state'
    ? `(select count(*) from proj.aggregate_reports where district_id is null and trust_level = 'reference' and source_record_id like '%:state:%' and deleted_at is null) <> ${n}`
    : `(select count(*) from proj.aggregate_reports r join core.districts d on d.id = r.district_id where d.lgd_code = ${sqlString(lgd)} and r.trust_level = 'reference' and r.deleted_at is null) <> ${n}`);
  out.push(`do $$
begin
  if (select count(*) from config.indicators where code = any (${sqlTextArray(inputs.indicators.map((i) => i.code))})) <> ${inputs.indicators.length}
     or (select count(*) from proj.programmes where code = any (${sqlTextArray(inputs.programmes.map((p) => p.code))})) <> ${inputs.programmes.length}
     or (select count(*) from config.dashboards where key = any (${sqlTextArray(inputs.dashboards.map((d) => d.key))})) <> ${inputs.dashboards.length}
  then
    raise exception 'seed: indicator, programme or dashboard registry incomplete';
  end if;
  if ${checks.join('\n     or ')}
  then
    raise exception 'seed: SERP reference figures incomplete (${[...perScope.entries()].map(([k, n]) => `${k} ${n}`).join(', ')})';
  end if;
end $$;
`);
  out.push('analyze proj.aggregate_reports;\n');
  return out.join('\n');
}
