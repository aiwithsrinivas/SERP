import { z } from 'zod';
import { WIDGET_KINDS, WIDGET_SIZES, layoutRefSchema, widgetSchema, type Indicator, type Programme, type Widget, type WidgetKind, type WidgetSize } from './dashboard';

/**
 * Dashboard designer (DATABASE_DESIGN §14.1.5; migration 20261201400100_portal_dashboard_design_rpc.sql): the
 * portal.dashboard_design_* catalogue entries, their Zod result schemas and the pure designer logic shared by the screens
 * and the tests: the widget check that mirrors config.dashboard_widget_problem (the database decides again), the layout
 * resolver (district variant > state template > configured widgets) and the run planner that turns a widget list into
 * rows of the page. Client-safe (zod only). No indicator, programme, district or role literal: the catalogue and the
 * registries are data.
 */
export const dashboardDesignRpc = {
  dashboard_design_catalogue: { returns: 'rows', args: [], service: false },
  dashboard_design_overview: { returns: 'rows', args: ['p_district_code'], service: false },
  dashboard_design_layout: { returns: 'json', args: ['p_district_code', 'p_layout_id'], service: false },
  dashboard_design_widgets: { returns: 'rows', args: ['p_district_code', 'p_version_id'], service: false },
  dashboard_design_preview: { returns: 'json', args: ['p_district_code', 'p_version_id'], service: false },
  dashboard_design_start_draft: { returns: 'scalar', args: ['p_district_code', 'p_layout_id'], service: false },
  dashboard_design_create_variant: { returns: 'scalar', args: ['p_district_code', 'p_dashboard_key'], service: false },
  dashboard_design_add_widget: {
    returns: 'scalar',
    args: ['p_district_code', 'p_version_id', 'p_kind', 'p_size', 'p_indicator_code', 'p_of_indicator_code', 'p_sub_indicator_codes',
      'p_programme_code', 'p_settings', 'p_title_en', 'p_title_te', 'p_body_en', 'p_body_te'],
    service: false,
  },
  dashboard_design_update_widget: {
    returns: 'scalar',
    args: ['p_district_code', 'p_widget_id', 'p_row_version', 'p_size', 'p_indicator_code', 'p_of_indicator_code', 'p_sub_indicator_codes',
      'p_programme_code', 'p_settings', 'p_title_en', 'p_title_te', 'p_body_en', 'p_body_te'],
    service: false,
  },
  dashboard_design_move_widget: { returns: 'scalar', args: ['p_district_code', 'p_widget_id', 'p_direction'], service: false },
  dashboard_design_remove_widget: { returns: 'void', args: ['p_district_code', 'p_widget_id'], service: false },
  dashboard_design_publish: { returns: 'scalar', args: ['p_district_code', 'p_version_id', 'p_row_version', 'p_change_note'], service: false },
  dashboard_design_restore: { returns: 'scalar', args: ['p_district_code', 'p_version_id'], service: false },
  dashboard_design_discard: { returns: 'void', args: ['p_district_code', 'p_version_id', 'p_row_version'], service: false },
} as const;

// ---------------------------------------------------------------------------------------------
// Vocabulary (platform code, like the widget kinds)
// ---------------------------------------------------------------------------------------------
export const VERSION_STATUSES = ['draft', 'published', 'superseded'] as const;
export type VersionStatus = (typeof VERSION_STATUSES)[number];
export const LAYOUT_SCOPES = ['state', 'district'] as const;
export type LayoutScope = (typeof LAYOUT_SCOPES)[number];
/** Settings keys the portal knows how to edit (config.dashboard_widget_kinds.settings_keys). */
export const SETTING_KEYS = ['programme_categories', 'limit', 'sector_indicator', 'programme_category'] as const;
export type SettingKey = (typeof SETTING_KEYS)[number];
/** The widget problem codes of config.dashboard_widget_problem plus the per-layout limits (i18n dashboardDesigner.problems.*). */
export const WIDGET_PROBLEMS = [
  'kind', 'size', 'indicator_required', 'indicator_not_allowed', 'indicator_unknown', 'indicator_shape', 'indicator_dimension',
  'programme_required', 'programme_unknown', 'programme_not_allowed', 'of_not_allowed', 'of_unknown', 'sub_count', 'sub_duplicate',
  'sub_unknown', 'sub_dimension', 'setting_unknown', 'setting_value', 'setting_required', 'title_not_allowed', 'title_required',
  'body_not_allowed', 'body_required', 'too_many', 'too_many_widgets', 'text_length',
] as const;
export type WidgetProblem = (typeof WIDGET_PROBLEMS)[number];
export const MAX_WIDGETS = 40;
export const TEXT_LIMITS = { title_en: 120, title_te: 240, body_en: 2000, body_te: 4000 } as const;

// ---------------------------------------------------------------------------------------------
// Result schemas
// ---------------------------------------------------------------------------------------------
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const uuid = z.string().uuid();
const int = z.union([z.number(), z.string()]).transform((v) => Number(v)).pipe(z.number().int());
const dateTime = opt(z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString())));
const strings = z.array(z.string()).nullable().optional().transform((v) => v ?? []);

export const widgetKindSchema = z.object({
  code: z.enum(WIDGET_KINDS),
  name_en: z.string(),
  name_te: text,
  description_en: text,
  description_te: text,
  sizes: z.array(z.enum(WIDGET_SIZES)),
  default_size: z.enum(WIDGET_SIZES),
  indicator_mode: z.enum(['required', 'none']),
  indicator_shapes: strings,
  indicator_dimensions: strings,
  of_allowed: z.boolean(),
  sub_min: int,
  sub_max: int,
  sub_dimensions: strings,
  settings_keys: z.array(z.enum(SETTING_KEYS)).nullable().optional().transform((v) => v ?? []),
  settings_required: strings,
  title_mode: z.enum(['none', 'optional', 'required']),
  body_mode: z.enum(['none', 'required']),
  max_per_layout: opt(int),
  sort_order: int,
});
export type WidgetKindDef = z.infer<typeof widgetKindSchema>;

export const overviewRowSchema = z.object({
  dashboard_key: z.string(),
  dashboard_name_en: z.string(),
  dashboard_name_te: text,
  view_permission: z.string(),
  priority: int,
  scope: z.enum(LAYOUT_SCOPES),
  layout_id: opt(uuid),
  published_version_id: opt(uuid),
  published_version_no: opt(int),
  published_at: dateTime,
  published_by_name: text,
  draft_version_id: opt(uuid),
  draft_version_no: opt(int),
  draft_updated_at: dateTime,
  widget_count: opt(int).transform((v) => v ?? 0),
  in_use: z.boolean(),
  can_edit: z.boolean(),
});
export type OverviewRow = z.infer<typeof overviewRowSchema>;

export const versionRowSchema = z.object({
  id: uuid,
  version_no: int,
  status: z.enum(VERSION_STATUSES),
  change_note: text,
  based_on_version_no: opt(int),
  based_on_scope: opt(z.enum(LAYOUT_SCOPES)),
  widget_count: int,
  created_at: dateTime,
  created_by_name: text,
  updated_at: dateTime,
  published_at: dateTime,
  published_by_name: text,
  row_version: int,
});
export type VersionRow = z.infer<typeof versionRowSchema>;

export const layoutDetailSchema = z.object({
  id: uuid,
  scope: z.enum(LAYOUT_SCOPES),
  row_version: int,
  can_edit: z.boolean(),
  in_use: z.boolean(),
  dashboard: z.object({ key: z.string(), template: z.string(), name_en: z.string(), name_te: text, view_permission: z.string() }),
  versions: z.array(versionRowSchema),
}).nullable();
export type LayoutDetail = NonNullable<z.infer<typeof layoutDetailSchema>>;

export const designWidgetSchema = widgetSchema.extend({ id: uuid, row_version: int });
export type DesignWidget = z.infer<typeof designWidgetSchema>;

export const previewSchema = z.object({
  key: z.string(), template: z.string(), name_en: z.string(), name_te: text, layout: layoutRefSchema, widgets: z.array(widgetSchema),
}).nullable();
export type Preview = z.infer<typeof previewSchema>;

// ---------------------------------------------------------------------------------------------
// The widget check (mirror of config.dashboard_widget_problem; Vitest in apps/portal/test/dashboard-design.test.ts)
// ---------------------------------------------------------------------------------------------
export interface WidgetDraft {
  kind: WidgetKind;
  size: WidgetSize | null;
  indicator_code: string | null;
  of_indicator_code: string | null;
  sub_indicator_codes: readonly string[];
  programme_code: string | null;
  settings: Record<string, unknown>;
  title_en: string | null;
  title_te: string | null;
  body_en: string | null;
  body_te: string | null;
}

export interface Registry {
  indicators: ReadonlyMap<string, Pick<Indicator, 'code' | 'shape' | 'dimension'>>;
  programmes: readonly Pick<Programme, 'code' | 'category_code'>[];
}

const blank = (v: string | null | undefined) => (v ?? '').trim() === '';

/** The first rule a widget breaks (same order as the database), or null. Unknown / inactive registry rows are absent. */
export function widgetProblem(w: WidgetDraft, kind: WidgetKindDef | undefined, reg: Registry): WidgetProblem | null {
  if (!kind || kind.code !== w.kind) return 'kind';
  if (!w.size || !kind.sizes.includes(w.size)) return 'size';
  const ind = w.indicator_code ? reg.indicators.get(w.indicator_code) : undefined;
  if (kind.indicator_mode === 'none') {
    if (w.indicator_code) return 'indicator_not_allowed';
  } else {
    if (!w.indicator_code) return 'indicator_required';
    if (!ind) return 'indicator_unknown';
    if (!kind.indicator_shapes.includes(ind.shape)) return 'indicator_shape';
    if (!kind.indicator_dimensions.includes(ind.dimension)) return 'indicator_dimension';
  }
  if (kind.indicator_mode === 'required' && ind?.dimension === 'programme' && kind.indicator_dimensions.includes('none')) {
    if (!w.programme_code) return 'programme_required';
    if (!reg.programmes.some((p) => p.code === w.programme_code)) return 'programme_unknown';
  } else if (w.programme_code) {
    return 'programme_not_allowed';
  }
  if (w.of_indicator_code) {
    if (!kind.of_allowed) return 'of_not_allowed';
    if (reg.indicators.get(w.of_indicator_code)?.dimension !== 'none') return 'of_unknown';
  }
  const subs = w.sub_indicator_codes;
  if (subs.length < kind.sub_min || subs.length > kind.sub_max) return 'sub_count';
  if (new Set(subs).size !== subs.length) return 'sub_duplicate';
  for (const code of subs) {
    const sub = reg.indicators.get(code);
    if (!sub) return 'sub_unknown';
    if (!kind.sub_dimensions.includes(sub.dimension)) return 'sub_dimension';
  }
  const categories = new Set(reg.programmes.map((p) => p.category_code));
  for (const [key, raw] of Object.entries(w.settings)) {
    if (!(kind.settings_keys as readonly string[]).includes(key)) return 'setting_unknown';
    if (key === 'programme_categories' || key === 'programme_category') {
      const list = typeof raw === 'string' ? [raw] : raw;
      if (!Array.isArray(list) || list.length === 0 || list.length > 10) return 'setting_value';
      if (list.some((c) => typeof c !== 'string' || !categories.has(c))) return 'setting_value';
    } else if (key === 'limit') {
      if (typeof raw !== 'number' || !Number.isInteger(raw) || raw < 1 || raw > 50) return 'setting_value';
    } else if (key === 'sector_indicator') {
      if (typeof raw !== 'string' || reg.indicators.get(raw)?.dimension !== 'sector') return 'setting_value';
    }
  }
  for (const key of kind.settings_required) if (!(key in w.settings)) return 'setting_required';
  if (kind.title_mode === 'none' && (!blank(w.title_en) || !blank(w.title_te))) return 'title_not_allowed';
  if (kind.title_mode === 'required' && blank(w.title_en)) return 'title_required';
  if (kind.body_mode === 'none' && (!blank(w.body_en) || !blank(w.body_te))) return 'body_not_allowed';
  if (kind.body_mode === 'required' && blank(w.body_en)) return 'body_required';
  for (const [key, max] of Object.entries(TEXT_LIMITS)) {
    if ((w[key as keyof typeof TEXT_LIMITS] ?? '').trim().length > max) return 'text_length';
  }
  return null;
}

/** Whether one more widget of this kind fits the version (40 in all, the kind's max_per_layout). */
export function canAdd(kind: WidgetKindDef, widgets: readonly Pick<Widget, 'kind'>[]): WidgetProblem | null {
  if (widgets.length >= MAX_WIDGETS) return 'too_many_widgets';
  if (kind.max_per_layout !== null && widgets.filter((w) => w.kind === kind.code).length >= kind.max_per_layout) return 'too_many';
  return null;
}

/** Registry indicators a kind accepts as its main indicator / denominator / sub-indicators (registry order kept). */
export function indicatorChoices<T extends Pick<Indicator, 'code' | 'shape' | 'dimension'>>(kind: WidgetKindDef, indicators: readonly T[]) {
  return {
    main: kind.indicator_mode === 'none' ? [] : indicators.filter((i) => kind.indicator_shapes.includes(i.shape) && kind.indicator_dimensions.includes(i.dimension)),
    of: kind.of_allowed ? indicators.filter((i) => i.dimension === 'none') : [],
    sub: kind.sub_max === 0 ? [] : indicators.filter((i) => kind.sub_dimensions.includes(i.dimension)),
    sector: (kind.settings_keys as readonly string[]).includes('sector_indicator') ? indicators.filter((i) => i.dimension === 'sector') : [],
  };
}

/** The size a widget is drawn at: its own, else the kind's default (KPI tiles small, everything else large). */
export function effectiveSize(w: Pick<Widget, 'kind' | 'size'>): WidgetSize {
  if (w.size) return w.size;
  return w.kind === 'kpi' ? 'small' : w.kind === 'text_note' ? 'medium' : 'large';
}

// ---------------------------------------------------------------------------------------------
// Layout resolver and run planner
// ---------------------------------------------------------------------------------------------
export interface LayoutCandidate {
  scope: LayoutScope;
  district: string | null;
  published: boolean;
  active: boolean;
}

/**
 * Which layout a district's viewers see (mirror of config.dashboard_resolved): the live district variant of that district
 * with a published version, else the live state template with one, else none (the configured widgets).
 */
export function resolveLayout<T extends LayoutCandidate>(candidates: readonly T[], district: string): T | null {
  const live = candidates.filter((c) => c.active && c.published);
  return live.find((c) => c.scope === 'district' && c.district === district) ?? live.find((c) => c.scope === 'state') ?? null;
}

/**
 * Rows of the page in order: consecutive KPI tiles form one tile grid (as the District overview has always shown them);
 * consecutive other widgets smaller than the full row share a row; a full-row widget stands alone. With today's seeded
 * layout (five small KPI tiles, then full-row tables) the result is the page as it was before the designer.
 */
export type Run<W> = { type: 'kpis'; widgets: W[] } | { type: 'row'; widgets: W[] } | { type: 'full'; widget: W };
export function planRuns<W extends Pick<Widget, 'kind' | 'size'>>(widgets: readonly W[]): Run<W>[] {
  const runs: Run<W>[] = [];
  for (const w of widgets) {
    const last = runs[runs.length - 1];
    if (w.kind === 'kpi') {
      if (last?.type === 'kpis') last.widgets.push(w);
      else runs.push({ type: 'kpis', widgets: [w] });
    } else if (effectiveSize(w) === 'large') {
      runs.push({ type: 'full', widget: w });
    } else if (last?.type === 'row') {
      last.widgets.push(w);
    } else {
      runs.push({ type: 'row', widgets: [w] });
    }
  }
  return runs;
}

/** The neighbour a widget swaps with when moved (null = already first / last): the same rule as the database. */
export function moveTarget<W extends { id: string; seq: number }>(widgets: readonly W[], id: string, direction: 'up' | 'down'): W | null {
  const sorted = [...widgets].sort((a, b) => a.seq - b.seq);
  const i = sorted.findIndex((w) => w.id === id);
  if (i < 0) return null;
  return sorted[direction === 'up' ? i - 1 : i + 1] ?? null;
}

/** "[problem]" code in a refusal message of the database (`… (indicator_dimension)`), when it is a known one. */
export function problemOf(message: string): WidgetProblem | null {
  const m = /\(([a-z_]+)\)\s*$/.exec(message);
  return m && (WIDGET_PROBLEMS as readonly string[]).includes(m[1]!) ? (m[1] as WidgetProblem) : null;
}
