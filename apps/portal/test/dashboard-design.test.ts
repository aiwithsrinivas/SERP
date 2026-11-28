import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { dashboardHomeSchema, type Widget } from '@serp/db/dashboard';
import {
  canAdd, effectiveSize, indicatorChoices, moveTarget, planRuns, problemOf, resolveLayout, widgetKindSchema, widgetProblem,
  type Registry, type WidgetDraft, type WidgetKindDef,
} from '@serp/db/dashboard-design';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import dashboards from '../../../supabase/seed/data/dashboards.json';
import indicatorsFile from '../../../supabase/seed/data/indicators.json';
import programmesFile from '../../../supabase/seed/data/programmes.json';
import { designErrorKey, draftOf, parseWidgetForm, problemField, publishSchema } from '@/lib/dashboard-design-forms';
import { SECTION_NAMESPACES } from '@/lib/client-messages';

/**
 * Dashboard designer (DATABASE_DESIGN §14.1.5): the widget check (mirror of config.dashboard_widget_problem, which pgTAP
 * 353 tests on the database side), the layout resolver (district variant > state template > configured widgets, pgTAP 354),
 * the run planner that keeps today's District overview unchanged, the forms and the error mapping. The registry comes from
 * the seed files (data), never from literals here.
 */

// The catalogue as the migration seeds it (20261201400000_config_dashboard_designer.sql), parsed by the result schema.
const MIGRATION = readFileSync(resolve(__dirname, '../../../supabase/migrations/20261201400000_config_dashboard_designer.sql'), 'utf8');
const kind = (o: Partial<WidgetKindDef> & Pick<WidgetKindDef, 'code'>): WidgetKindDef => widgetKindSchema.parse({
  name_en: o.code, name_te: o.code, description_en: null, description_te: null, sizes: ['medium', 'large'], default_size: 'large',
  indicator_mode: 'required', indicator_shapes: ['value', 'pair'], indicator_dimensions: ['none'], of_allowed: false, sub_min: 0, sub_max: 0,
  sub_dimensions: [], settings_keys: [], settings_required: [], title_mode: 'none', body_mode: 'none', max_per_layout: null, sort_order: 1, ...o,
});
const KINDS: Record<string, WidgetKindDef> = {
  kpi: kind({ code: 'kpi', sizes: ['small', 'medium', 'large'], default_size: 'small', indicator_dimensions: ['none', 'programme'], of_allowed: true,
    sub_max: 4, sub_dimensions: ['none', 'programme'] }),
  targets_board: kind({ code: 'targets_board', indicator_shapes: ['pair'], indicator_dimensions: ['programme'],
    settings_keys: ['programme_categories', 'limit'], settings_required: ['programme_categories'], max_per_layout: 1 }),
  livelihood_sectors: kind({ code: 'livelihood_sectors', indicator_shapes: ['pair'], indicator_dimensions: ['sector'], max_per_layout: 1 }),
  entrepreneur_split: kind({ code: 'entrepreneur_split', sub_max: 12, sub_dimensions: ['none'], settings_keys: ['sector_indicator'], max_per_layout: 1 }),
  credit_linkages: kind({ code: 'credit_linkages', indicator_shapes: ['pair'], indicator_dimensions: ['programme'], sub_max: 1,
    sub_dimensions: ['programme'], settings_keys: ['programme_category'], settings_required: ['programme_category'], max_per_layout: 1 }),
  fnhw: kind({ code: 'fnhw', sub_max: 12, sub_dimensions: ['none'], max_per_layout: 1 }),
  indicator_table: kind({ code: 'indicator_table', indicator_mode: 'none', indicator_shapes: [], indicator_dimensions: [], sub_min: 1, sub_max: 20,
    sub_dimensions: ['none'], title_mode: 'required' }),
  text_note: kind({ code: 'text_note', sizes: ['small', 'medium', 'large'], default_size: 'medium', indicator_mode: 'none', indicator_shapes: [],
    indicator_dimensions: [], title_mode: 'optional', body_mode: 'required' }),
};

type Ind = { code: string; shape: 'value' | 'pair'; dimension: 'none' | 'programme' | 'sector' };
const indicatorRows: Ind[] = (indicatorsFile.indicators as { code: string; shape?: string; dimension?: string }[])
  .map((i) => ({ code: i.code, shape: (i.shape ?? 'value') as Ind['shape'], dimension: (i.dimension ?? 'none') as Ind['dimension'] }));
const programmeRows = (programmesFile.programmes as { code: string; category: string }[]).map((p) => ({ code: p.code, category_code: p.category }));
const reg: Registry = { indicators: new Map(indicatorRows.map((i) => [i.code, i])), programmes: programmeRows };
const pick = (shape: Ind['shape'], dimension: Ind['dimension'], n = 0) => indicatorRows.filter((i) => i.shape === shape && i.dimension === dimension)[n]!.code;
const aCategory = programmeRows[0]!.category_code;

const draft = (o: Partial<WidgetDraft> & Pick<WidgetDraft, 'kind'>): WidgetDraft => ({
  size: KINDS[o.kind]!.default_size, indicator_code: null, of_indicator_code: null, sub_indicator_codes: [], programme_code: null, settings: {},
  title_en: null, title_te: null, body_en: null, body_te: null, ...o,
});
const check = (d: WidgetDraft) => widgetProblem(d, KINDS[d.kind], reg);

describe('the widget catalogue fixture', () => {
  it('names exactly the kinds the migration seeds', () => {
    for (const code of Object.keys(KINDS)) expect(MIGRATION, code).toContain(`('${code}', `);
  });
});

describe('widgetProblem (mirror of config.dashboard_widget_problem)', () => {
  it('accepts every widget of today\'s District overview (seed dashboards.json)', () => {
    const overview = dashboards.dashboards.find((d) => d.template === 'district_overview')!;
    for (const w of overview.widgets as { kind: string; indicator: string; of?: string; sub?: string[]; programme?: string; settings?: Record<string, unknown> }[]) {
      expect(check(draft({
        kind: w.kind as WidgetDraft['kind'], indicator_code: w.indicator, of_indicator_code: w.of ?? null, sub_indicator_codes: w.sub ?? [],
        programme_code: w.programme ?? null, settings: w.settings ?? {},
      })), `${w.kind} ${w.indicator}`).toBeNull();
    }
  });
  it('allowed indicators only: shape, breakdown, registry', () => {
    expect(check(draft({ kind: 'kpi', indicator_code: 'no.such' }))).toBe('indicator_unknown');
    expect(check(draft({ kind: 'kpi' }))).toBe('indicator_required');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('pair', 'sector') }))).toBe('indicator_dimension');
    expect(check(draft({ kind: 'livelihood_sectors', indicator_code: pick('value', 'none') }))).toBe('indicator_shape');
    expect(check(draft({ kind: 'indicator_table', indicator_code: pick('value', 'none'), sub_indicator_codes: [pick('value', 'none', 1)], title_en: 'T' })))
      .toBe('indicator_not_allowed');
  });
  it('programme exactly for a KPI over a programme indicator', () => {
    expect(check(draft({ kind: 'kpi', indicator_code: pick('pair', 'programme') }))).toBe('programme_required');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('pair', 'programme'), programme_code: 'no.such' }))).toBe('programme_unknown');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('pair', 'programme'), programme_code: programmeRows[0]!.code }))).toBeNull();
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), programme_code: programmeRows[0]!.code }))).toBe('programme_not_allowed');
    expect(check(draft({ kind: 'targets_board', indicator_code: pick('pair', 'programme'), programme_code: programmeRows[0]!.code,
      settings: { programme_categories: [aCategory] } }))).toBe('programme_not_allowed');
  });
  it('denominator and sub-indicators', () => {
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), of_indicator_code: pick('pair', 'programme') }))).toBe('of_unknown');
    expect(check(draft({ kind: 'fnhw', indicator_code: pick('value', 'none'), of_indicator_code: pick('value', 'none', 1) }))).toBe('of_not_allowed');
    const five = indicatorRows.filter((i) => i.dimension === 'none').slice(0, 5).map((i) => i.code);
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), sub_indicator_codes: five }))).toBe('sub_count');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), sub_indicator_codes: [five[1]!, five[1]!] }))).toBe('sub_duplicate');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), sub_indicator_codes: ['no.such'] }))).toBe('sub_unknown');
    expect(check(draft({ kind: 'fnhw', indicator_code: pick('value', 'none'), sub_indicator_codes: [pick('pair', 'sector')] }))).toBe('sub_dimension');
    expect(check(draft({ kind: 'indicator_table', title_en: 'T' }))).toBe('sub_count');
  });
  it('settings keys and values', () => {
    const board = (settings: Record<string, unknown>) => check(draft({ kind: 'targets_board', indicator_code: pick('pair', 'programme'), settings }));
    expect(board({})).toBe('setting_required');
    expect(board({ programme_categories: ['no.such'] })).toBe('setting_value');
    expect(board({ programme_categories: [aCategory], limit: 0 })).toBe('setting_value');
    expect(board({ programme_categories: [aCategory], limit: 51 })).toBe('setting_value');
    expect(board({ programme_categories: [aCategory], limit: 2.5 })).toBe('setting_value');
    expect(board({ programme_categories: [aCategory], colour: 'red' })).toBe('setting_unknown');
    expect(board({ programme_categories: [aCategory], limit: 12 })).toBeNull();
    expect(check(draft({ kind: 'entrepreneur_split', indicator_code: pick('value', 'none'), settings: { sector_indicator: pick('value', 'none') } })))
      .toBe('setting_value');
  });
  it('sizes, titles and the note text', () => {
    expect(check(draft({ kind: 'targets_board', size: 'small', indicator_code: pick('pair', 'programme'), settings: { programme_categories: [aCategory] } })))
      .toBe('size');
    expect(check(draft({ kind: 'kpi', indicator_code: pick('value', 'none'), title_en: 'Mine' }))).toBe('title_not_allowed');
    expect(check(draft({ kind: 'indicator_table', sub_indicator_codes: [pick('value', 'none')] }))).toBe('title_required');
    expect(check(draft({ kind: 'text_note', title_en: 'Note' }))).toBe('body_required');
    expect(check(draft({ kind: 'text_note', body_en: 'x'.repeat(2001) }))).toBe('text_length');
    expect(check(draft({ kind: 'text_note', body_en: 'Review on Friday', body_te: 'శుక్రవారం సమీక్ష' }))).toBeNull();
    expect(check(draft({ kind: 'fnhw', indicator_code: pick('value', 'none'), body_en: 'x' }))).toBe('body_not_allowed');
  });
  it('per-layout limits', () => {
    expect(canAdd(KINDS.targets_board!, [{ kind: 'targets_board' }])).toBe('too_many');
    expect(canAdd(KINDS.text_note!, Array.from({ length: 40 }, () => ({ kind: 'text_note' as const })))).toBe('too_many_widgets');
    expect(canAdd(KINDS.kpi!, [{ kind: 'kpi' }, { kind: 'kpi' }])).toBeNull();
  });
  it('indicator choices follow the kind', () => {
    const c = indicatorChoices(KINDS.livelihood_sectors!, indicatorRows);
    expect(c.main.length).toBeGreaterThan(0);
    expect(c.main.every((i) => i.shape === 'pair' && i.dimension === 'sector')).toBe(true);
    expect(indicatorChoices(KINDS.text_note!, indicatorRows)).toEqual({ main: [], of: [], sub: [], sector: [] });
    expect(indicatorChoices(KINDS.entrepreneur_split!, indicatorRows).sector.every((i) => i.dimension === 'sector')).toBe(true);
  });
});

describe('layout resolver (mirror of config.dashboard_resolved)', () => {
  const state = { id: 's', scope: 'state' as const, district: null, published: true, active: true };
  const mine = { id: 'a', scope: 'district' as const, district: 'A', published: true, active: true };
  const other = { id: 'b', scope: 'district' as const, district: 'B', published: true, active: true };
  it('the district variant beats the state template', () => {
    expect(resolveLayout([state, mine, other], 'A')?.id).toBe('a');
    expect(resolveLayout([state, mine, other], 'B')?.id).toBe('b');
  });
  it('another district\'s variant never applies', () => {
    expect(resolveLayout([state, other], 'A')?.id).toBe('s');
  });
  it('an unpublished or inactive variant falls back to the state template', () => {
    expect(resolveLayout([state, { ...mine, published: false }], 'A')?.id).toBe('s');
    expect(resolveLayout([state, { ...mine, active: false }], 'A')?.id).toBe('s');
  });
  it('no published layout: none (the configured widgets are drawn)', () => {
    expect(resolveLayout([{ ...state, published: false }], 'A')).toBeNull();
    expect(resolveLayout([], 'A')).toBeNull();
  });
});

describe('run planner: today\'s page stays as it was', () => {
  const w = (kind: Widget['kind'], size: Widget['size'] = null, seq = 0) => ({ kind, size, seq });
  it('the seeded layout: one tile grid, then each table on its own row (exactly the page before the designer)', () => {
    const seeded = [w('kpi', 'small'), w('kpi', 'small'), w('kpi', 'small'), w('kpi', 'small'), w('kpi', 'small'),
      w('targets_board', 'large'), w('livelihood_sectors', 'large'), w('entrepreneur_split', 'large'), w('credit_linkages', 'large'), w('fnhw', 'large')];
    const runs = planRuns(seeded);
    expect(runs.map((r) => r.type)).toEqual(['kpis', 'full', 'full', 'full', 'full', 'full']);
    expect(runs[0]!.type === 'kpis' && runs[0]!.widgets.length).toBe(5);
  });
  it('legacy widgets without a size draw at the defaults', () => {
    expect(effectiveSize({ kind: 'kpi', size: null })).toBe('small');
    expect(effectiveSize({ kind: 'fnhw', size: null })).toBe('large');
    expect(effectiveSize({ kind: 'text_note', size: null })).toBe('medium');
  });
  it('smaller widgets share a row; a KPI after a table starts a new tile grid', () => {
    const runs = planRuns([w('kpi'), w('text_note', 'medium'), w('indicator_table', 'medium'), w('fnhw', 'large'), w('kpi'), w('kpi')]);
    expect(runs.map((r) => r.type)).toEqual(['kpis', 'row', 'full', 'kpis']);
    expect(runs[1]!.type === 'row' && runs[1]!.widgets.length).toBe(2);
  });
  it('move up / down swaps with the neighbour; first and last stay', () => {
    const list = [{ id: 'a', seq: 10 }, { id: 'b', seq: 20 }, { id: 'c', seq: 30 }];
    expect(moveTarget(list, 'b', 'up')?.id).toBe('a');
    expect(moveTarget(list, 'b', 'down')?.id).toBe('c');
    expect(moveTarget(list, 'a', 'up')).toBeNull();
    expect(moveTarget(list, 'c', 'down')).toBeNull();
  });
});

describe('dashboard_home result', () => {
  it('accepts a designed layout (sizes, notes, layout ref) and the legacy shape', () => {
    const base = { district: { id: '00000000-0000-4000-8000-000000000001', code: 'x', name_en: 'X', name_te: null, status: 'pilot' },
      can: { figures_read: true, figures_create: false, figures_verify: true } };
    const legacy = dashboardHomeSchema.parse({ ...base, dashboard: { key: 'k', template: 'district_overview', name_en: 'K', name_te: null,
      widgets: [{ seq: 10, kind: 'kpi', indicator_code: 'a.b' }] } });
    expect(legacy.dashboard?.layout).toBeNull();
    expect(legacy.dashboard?.widgets[0]?.size).toBeNull();
    expect(legacy.can.design).toBe(false);
    const designed = dashboardHomeSchema.parse({ ...base, can: { ...base.can, design: true }, dashboard: { key: 'k', template: 'district_overview',
      name_en: 'K', name_te: null, layout: { layout_id: '00000000-0000-4000-8000-000000000002', version_id: '00000000-0000-4000-8000-000000000003',
        version_no: 2, scope: 'district' },
      widgets: [{ id: '00000000-0000-4000-8000-000000000004', seq: 20, kind: 'text_note', size: 'medium', body_en: 'Hello', body_te: 'నమస్తే' }] } });
    expect(designed.dashboard?.layout?.scope).toBe('district');
    expect(designed.dashboard?.widgets[0]?.body_te).toBe('నమస్తే');
  });
});

describe('designer forms', () => {
  const fd = (o: Record<string, string | string[]>) => {
    const f = new FormData();
    for (const [k, v] of Object.entries(o)) for (const x of Array.isArray(v) ? v : [v]) f.append(k, x);
    return f;
  };
  const ids = { district: 'abc', layoutId: '00000000-0000-4000-8000-000000000001', versionId: '00000000-0000-4000-8000-000000000002' };
  it('reads a widget form: multi-value fields, only the kind\'s settings keys, trimmed text', () => {
    const p = parseWidgetForm(fd({ ...ids, kind: 'targets_board', size: 'large', indicatorCode: pick('pair', 'programme'), categories: [aCategory],
      limit: '12', sectorIndicator: pick('pair', 'sector'), titleEn: '  ' }), KINDS.targets_board, false);
    expect(p.ok).toBe(true);
    if (!p.ok) return;
    expect(p.form.settings).toEqual({ programme_categories: [aCategory], limit: 12 });
    expect(p.form.titleEn).toBeNull();
    expect(p.edit).toBeNull();
    expect(check(draftOf(p.form, KINDS.targets_board))).toBeNull();
  });
  it('a note with Telugu text, and an edit with its row version', () => {
    const p = parseWidgetForm(fd({ ...ids, kind: 'text_note', bodyEn: 'Review', bodyTe: 'సమీక్ష', widgetId: '00000000-0000-4000-8000-000000000009', rowVersion: '3' }),
      KINDS.text_note, true);
    expect(p.ok && p.form.bodyTe).toBe('సమీక్ష');
    expect(p.ok && p.edit).toEqual({ widgetId: '00000000-0000-4000-8000-000000000009', rowVersion: 3 });
  });
  it('refuses a bad code, a bad limit and an unknown kind', () => {
    expect(parseWidgetForm(fd({ ...ids, kind: 'kpi', indicatorCode: 'DROP TABLE' }), KINDS.kpi, false).ok).toBe(false);
    expect(parseWidgetForm(fd({ ...ids, kind: 'targets_board', limit: 'x' }), KINDS.targets_board, false).ok).toBe(false);
    expect(parseWidgetForm(fd({ ...ids, kind: 'iframe' }), undefined, false).ok).toBe(false);
    expect(parseWidgetForm(fd({ ...ids, kind: 'kpi', sub: ['a.b', 'not a code'] }), KINDS.kpi, false)).toMatchObject({ ok: false, fields: { sub: expect.any(String) } });
  });
  it('publish needs the explicit confirmation', () => {
    expect(publishSchema.safeParse({ ...ids, rowVersion: '2' }).success).toBe(false);
    expect(publishSchema.safeParse({ ...ids, rowVersion: '2', confirm: 'yes' }).success).toBe(true);
  });
  it('maps problems to their field and database refusals to plain messages (never SQL text)', () => {
    expect(problemField('indicator_shape')).toBe('indicatorCode');
    expect(problemField('setting_value')).toBe('settings');
    expect(problemField('body_required')).toBe('bodyEn');
    expect(problemOf('dashboards: the widget is not valid (indicator_dimension)')).toBe('indicator_dimension');
    expect(problemOf('something else (nope)')).toBeNull();
    expect(designErrorKey('22023', 'dashboards: the widget is not valid (too_many)')).toBe('dashboardDesigner.problems.too_many');
    expect(designErrorKey('22023', 'dashboards: publish or discard the open draft first (draft_open)')).toBe('dashboardDesigner.errors.draft_open');
    expect(designErrorKey('22023', 'dashboards: a version needs at least one widget to be published')).toBe('dashboardDesigner.errors.empty');
    expect(designErrorKey('42501', 'dashboards: widgets change only in a draft; a published version is fixed')).toBe('dashboardDesigner.errors.published_fixed');
    expect(designErrorKey('42501', 'x')).toBe('dashboardDesigner.errors.forbidden');
    expect(designErrorKey('40001')).toBe('dashboardDesigner.errors.stale');
    expect(designErrorKey(undefined)).toBe('dashboardDesigner.errors.unavailable');
  });
});

describe('messages', () => {
  const keys = (o: unknown, p = ''): string[] => (typeof o === 'object' && o !== null
    ? Object.entries(o).flatMap(([k, v]) => keys(v, p ? `${p}.${k}` : k)) : [p]);
  it('te and en have the same dashboardDesigner keys, and every widget problem has a message', () => {
    expect(keys(te.dashboardDesigner).sort()).toEqual(keys(en.dashboardDesigner).sort());
    for (const k of ['kind', 'size', 'indicator_shape', 'too_many', 'too_many_widgets', 'text_length']) expect(en.dashboardDesigner.problems).toHaveProperty(k);
  });
  it('the section sends its namespace to the browser', () => {
    expect(SECTION_NAMESPACES.dashboards).toContain('dashboardDesigner');
  });
});
