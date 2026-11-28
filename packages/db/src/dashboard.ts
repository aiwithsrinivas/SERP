import { z } from 'zod';

/**
 * PD dashboard slice 1 (DATABASE_DESIGN §14.1.1): the portal.dashboard_* / portal.aggregate_* catalogue entries, the Zod
 * result schemas and the pure view logic shared by the portal screens. Client-safe (no secret, no server import), so
 * client components import it as `@serp/db/dashboard`, never the package root.
 * No indicator, programme, district or role literal lives here: what a tile shows comes from config.dashboard_widgets.
 */

/** Catalogue entries spread into portalRpc (rpc.ts). Arguments are strings or null on both transports (ADR-22). */
export const dashboardRpc = {
  dashboard_home: { returns: 'json', args: ['p_district_code'], service: false },
  dashboard_page: { returns: 'json', args: ['p_district_code', 'p_template'], service: false },
  dashboard_values: { returns: 'rows', args: ['p_district_code'], service: false },
  dashboard_indicators: { returns: 'rows', args: [], service: false },
  dashboard_programmes: { returns: 'rows', args: [], service: false },
  aggregate_reports: { returns: 'rows', args: ['p_district_code', 'p_scope', 'p_id'], service: false },
  aggregate_create: {
    returns: 'scalar',
    args: ['p_district_code', 'p_indicator_code', 'p_programme_code', 'p_sector_code', 'p_value', 'p_target_value',
      'p_achieved_value', 'p_as_of', 'p_period_label', 'p_source_note_en', 'p_source_note_te'],
    service: false,
  },
  aggregate_verify: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version'], service: false },
  // Editable figures (migration 20261129100000): history of a key, correct a reported row in place, withdraw with a reason.
  aggregate_history: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  aggregate_correct: {
    returns: 'scalar',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_value', 'p_target_value', 'p_achieved_value', 'p_as_of',
      'p_period_label', 'p_source_note_en', 'p_source_note_te'],
    service: false,
  },
  aggregate_withdraw: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version', 'p_reason'], service: false },
} as const;

// ---------------------------------------------------------------------------------------------
// Vocabulary (platform code, like widget kinds; never district data)
// ---------------------------------------------------------------------------------------------
export const TRUST_LEVELS = ['reference', 'reported', 'verified', 'approved', 'published'] as const;
export type TrustLevel = (typeof TRUST_LEVELS)[number];
// indicator_table and text_note: added by the dashboard designer (DATABASE_DESIGN §14.1.5; config.dashboard_widget_kinds).
export const WIDGET_KINDS = ['kpi', 'livelihood_sectors', 'entrepreneur_split', 'targets_board', 'credit_linkages', 'fnhw', 'indicator_table', 'text_note'] as const;
/** Widget sizes of a designed layout (config.dashboard_layout_widgets.size): a third, half or the full row on wide screens. */
export const WIDGET_SIZES = ['small', 'medium', 'large'] as const;
export type WidgetSize = (typeof WIDGET_SIZES)[number];
export type WidgetKind = (typeof WIDGET_KINDS)[number];
export const INDICATOR_UNITS = ['count', 'percent', 'inr_crore', 'acres', 'tonnes'] as const;
export type IndicatorUnit = (typeof INDICATOR_UNITS)[number];
export const FIGURE_SCOPES = ['district', 'state'] as const;
export type FigureScope = (typeof FIGURE_SCOPES)[number];
export const QUALITY_FLAGS = ['sources_disagree', 'needs_reconciliation'] as const;
export type QualityFlag = (typeof QUALITY_FLAGS)[number];
/**
 * Livelihood sector codes (SCHEME_CATALOGUE §3) offered when recording a sector figure. Platform vocabulary until the
 * category tree (config.categories) exists, like the content kinds (OPEN_DECISIONS #85). Labels: i18n programmes.sectors.*.
 */
export const SECTOR_CODES = [
  'agriculture', 'horticulture', 'livestock', 'fisheries', 'sericulture', 'apiculture', 'manufacturing', 'services', 'trading',
] as const;
/** Sort orders of the strategic-targets board (prototype: lowest %, largest, A–Z). */
export const TARGET_SORTS = ['lowest', 'largest', 'name'] as const;
export type TargetSort = (typeof TARGET_SORTS)[number];

// ---------------------------------------------------------------------------------------------
// Result schemas. Dates arrive as strings (PostgREST) or Date objects (PGlite); numerics as numbers or strings.
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const num = opt(z.union([z.number(), z.string()]).transform((v) => Number(v)).pipe(z.number().finite()));
const uuid = z.string().uuid();
const trust = z.enum(TRUST_LEVELS);
const flag = opt(z.enum(QUALITY_FLAGS));

export const widgetSchema = z.object({
  seq: z.coerce.number().int(),
  kind: z.enum(WIDGET_KINDS),
  indicator_code: text,
  of_indicator_code: text,
  sub_indicator_codes: z.array(z.string()).nullable().optional().transform((v) => v ?? []),
  programme_code: text,
  settings: z.record(z.string(), z.unknown()).nullable().optional().transform((v) => v ?? {}),
  // From a designed layout (config.dashboard_layout_widgets); absent for config.dashboard_widgets rows.
  id: opt(uuid),
  size: opt(z.enum(WIDGET_SIZES)),
  title_en: text,
  title_te: text,
  body_en: text,
  body_te: text,
});
export type Widget = z.infer<typeof widgetSchema>;

/** The layout version a dashboard was drawn from (null = config.dashboard_widgets, no layout yet). */
export const layoutRefSchema = z.object({
  layout_id: uuid,
  version_id: uuid,
  version_no: z.coerce.number().int(),
  scope: z.enum(['state', 'district']),
  status: z.enum(['draft', 'published', 'superseded']).optional(),
}).nullable().optional().transform((v) => v ?? null);
export type LayoutRef = z.infer<typeof layoutRefSchema>;

export const dashboardHomeSchema = z.object({
  district: z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, status: z.string() }),
  dashboard: z.object({
    key: z.string(), template: z.string(), name_en: z.string(), name_te: text, widgets: z.array(widgetSchema), layout: layoutRefSchema,
  }).nullable(),
  can: z.object({
    figures_read: z.boolean(), figures_create: z.boolean(), figures_verify: z.boolean(),
    /** May open the dashboard designer (dashboard.layout.manage); changing a layout is decided per layout. */
    design: z.boolean().optional().transform((v) => v === true),
  }),
});
export type DashboardHome = z.infer<typeof dashboardHomeSchema>;

/** A section page drawn from configuration (portal.dashboard_page); null = not configured or not permitted. */
export const dashboardPageSchema = z.object({
  key: z.string(), template: z.string(), name_en: z.string(), name_te: text, widgets: z.array(widgetSchema),
}).nullable();
export type DashboardPage = z.infer<typeof dashboardPageSchema>;

export const alternativeSchema = z.object({
  report_id: uuid, value: num, target_value: num, achieved_value: num, trust_level: trust, source_system: z.string(), as_of: isoDate,
});

export const dashboardValueSchema = z.object({
  scope: z.enum(FIGURE_SCOPES),
  report_id: opt(uuid),
  indicator_code: z.string(),
  programme_code: text,
  sector_code: text,
  value: num,
  target_value: num,
  achieved_value: num,
  unit: z.enum(INDICATOR_UNITS),
  trust_level: trust,
  source_system: z.string(),
  source_note_en: text,
  source_note_te: text,
  as_of: isoDate,
  captured_on: opt(isoDate),
  period_label: text,
  quality_flag: flag,
  quality_note_en: text,
  verified_at: opt(isoDateTime),
  alternatives: z.array(alternativeSchema).nullable().optional().transform((v) => v ?? []),
});
export type DashboardValue = z.infer<typeof dashboardValueSchema>;

export const indicatorSchema = z.object({
  code: z.string(),
  category_code: z.string(),
  name_en: z.string(),
  name_te: text,
  definition_en: text,
  definition_te: text,
  definition_note_en: text,
  unit: z.enum(INDICATOR_UNITS),
  shape: z.enum(['value', 'pair']),
  target_label_en: text,
  target_label_te: text,
  achieved_label_en: text,
  achieved_label_te: text,
  direction: z.enum(['up', 'down', 'none']),
  dimension: z.enum(['none', 'programme', 'sector']),
  method: z.enum(['aggregate', 'register']),
  sort_order: z.coerce.number().int(),
});
export type Indicator = z.infer<typeof indicatorSchema>;

export const programmeSchema = z.object({
  code: z.string(),
  category_code: z.string(),
  name_en: z.string(),
  name_te: text,
  full_name_en: text,
  name_confirmed: z.boolean(),
  name_note_en: text,
  sort_order: z.coerce.number().int(),
});
export type Programme = z.infer<typeof programmeSchema>;

export const aggregateRowSchema = z.object({
  scope: z.enum(FIGURE_SCOPES),
  id: uuid,
  indicator_code: z.string(),
  programme_code: text,
  sector_code: text,
  value: num,
  target_value: num,
  achieved_value: num,
  unit: z.enum(INDICATOR_UNITS),
  as_of: isoDate,
  captured_on: isoDate,
  period_label: text,
  source_system: z.string(),
  source_note_en: text,
  source_note_te: text,
  quality_flag: flag,
  quality_note_en: text,
  trust_level: trust,
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  created_by_name: text,
  created_by_me: z.boolean(),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
});
export type AggregateRow = z.infer<typeof aggregateRowSchema>;

/** One row of portal.aggregate_history: every row of a figure's key, withdrawn ones included, newest first. */
export const historyRowSchema = z.object({
  id: uuid,
  scope: z.enum(FIGURE_SCOPES),
  indicator_code: z.string(),
  programme_code: text,
  sector_code: text,
  value: num,
  target_value: num,
  achieved_value: num,
  unit: z.enum(INDICATOR_UNITS),
  as_of: isoDate,
  captured_on: isoDate,
  period_label: text,
  source_system: z.string(),
  source_note_en: text,
  source_note_te: text,
  quality_flag: flag,
  trust_level: trust,
  record_status: z.string(),
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  created_by_name: text,
  created_by_me: z.boolean(),
  corrected_at: opt(isoDateTime),
  corrected_by_name: text,
  corrected_by_me: z.boolean(),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
  withdrawn_at: opt(isoDateTime),
  withdrawn_by_name: text,
  withdrawn_reason: text,
});
export type HistoryRow = z.infer<typeof historyRowSchema>;

// ---------------------------------------------------------------------------------------------
// View logic (pure; Vitest in apps/portal/test/dashboard-view.test.ts)
// ---------------------------------------------------------------------------------------------

/** Key of a figure: indicator × programme × sector (scope kept separately). */
export function figureKey(indicator: string, programme: string | null = null, sector: string | null = null): string {
  return `${indicator}|${programme ?? ''}|${sector ?? ''}`;
}

export interface FigureIndex {
  get(scope: FigureScope, indicator: string, programme?: string | null, sector?: string | null): DashboardValue | null;
  list(scope: FigureScope, indicator: string): DashboardValue[];
  any(scope: FigureScope): boolean;
}

/** Lookup over portal.dashboard_values (one resolved row per scope × key). */
export function indexValues(values: readonly DashboardValue[]): FigureIndex {
  const byKey = new Map<string, DashboardValue>();
  const byIndicator = new Map<string, DashboardValue[]>();
  for (const v of values) {
    byKey.set(`${v.scope}#${figureKey(v.indicator_code, v.programme_code, v.sector_code)}`, v);
    const k = `${v.scope}#${v.indicator_code}`;
    byIndicator.set(k, [...(byIndicator.get(k) ?? []), v]);
  }
  return {
    get: (scope, indicator, programme = null, sector = null) => byKey.get(`${scope}#${figureKey(indicator, programme, sector)}`) ?? null,
    list: (scope, indicator) => byIndicator.get(`${scope}#${indicator}`) ?? [],
    any: (scope) => values.some((v) => v.scope === scope),
  };
}

/** The "main" number of a figure: its value, or achieved for a pair. */
export function mainNumber(v: Pick<DashboardValue, 'value' | 'achieved_value'> | null): number | null {
  if (!v) return null;
  return v.value ?? v.achieved_value ?? null;
}

/** Achieved as a share of target, 0–100+ (one decimal); null when there is no target to compare with. */
export function progressPct(achieved: number | null, target: number | null): number | null {
  if (achieved === null || target === null || target <= 0) return null;
  return Math.round((achieved / target) * 1000) / 10;
}

/** Plain facts about a target row, no threshold (thresholds are configuration, not code). */
export type TargetState = 'not_active' | 'not_started' | 'in_progress' | 'met';
export function targetState(target: number | null, achieved: number | null): TargetState {
  if (target === null || target <= 0) return 'not_active';
  if (achieved === null || achieved <= 0) return 'not_started';
  return achieved >= target ? 'met' : 'in_progress';
}

export interface TargetRow {
  programme: Programme;
  figure: DashboardValue | null;
  target: number | null;
  achieved: number | null;
  pct: number | null;
  state: TargetState;
}

/** Board rows for the programmes of the given categories (registry order), each with its resolved figure. */
export function targetRows(programmes: readonly Programme[], categories: readonly string[], index: FigureIndex,
  indicator: string, scope: FigureScope = 'district'): TargetRow[] {
  return programmes
    .filter((p) => categories.includes(p.category_code))
    .map((programme) => {
      const figure = index.get(scope, indicator, programme.code);
      const target = figure?.target_value ?? null;
      const achieved = figure?.achieved_value ?? null;
      return { programme, figure, target, achieved, pct: progressPct(achieved, target), state: targetState(target, achieved) };
    });
}

/**
 * Sorts board rows: `lowest` = lowest progress first (rows without a target last), `largest` = most identified first,
 * `name` = A–Z by the displayed name. Stable for equal keys (registry order).
 */
export function sortTargets<T extends Pick<TargetRow, 'pct' | 'target'> & { name: string }>(rows: readonly T[], sort: TargetSort, locale = 'en'): T[] {
  const indexed = rows.map((r, i) => ({ r, i }));
  const cmp = (a: { r: T; i: number }, b: { r: T; i: number }): number => {
    if (sort === 'name') return a.r.name.localeCompare(b.r.name, locale) || a.i - b.i;
    if (sort === 'largest') return (b.r.target ?? -1) - (a.r.target ?? -1) || a.i - b.i;
    const pa = a.r.pct ?? Number.POSITIVE_INFINITY;
    const pb = b.r.pct ?? Number.POSITIVE_INFINITY;
    return pa - pb || (b.r.target ?? -1) - (a.r.target ?? -1) || a.i - b.i;
  };
  return indexed.sort(cmp).map((x) => x.r);
}

export interface BoardSummary {
  programmes: number;
  withFigure: number;
  notStarted: number;
  notActive: number;
  met: number;
}

/**
 * Counts over board rows. No identified/achieved totals: SERP does not state one unit for every programme (households,
 * units, members), so adding them up would produce a number nobody published (CLAUDE.md principle 7).
 */
export function summarise(rows: readonly TargetRow[]): BoardSummary {
  const withFigure = rows.filter((r) => r.figure !== null);
  return {
    programmes: rows.length,
    withFigure: withFigure.length,
    notStarted: withFigure.filter((r) => r.state === 'not_started').length,
    notActive: withFigure.filter((r) => r.state === 'not_active').length,
    met: withFigure.filter((r) => r.state === 'met').length,
  };
}

/** Narrow a widget setting to a list of strings (settings are jsonb configuration). */
export function settingList(settings: Record<string, unknown>, key: string): string[] {
  const v = settings[key];
  return Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string') : typeof v === 'string' ? [v] : [];
}
export function settingNumber(settings: Record<string, unknown>, key: string, fallback: number): number {
  const v = settings[key];
  return typeof v === 'number' && Number.isFinite(v) && v > 0 ? Math.floor(v) : fallback;
}

/** Lowest trust level among figures (a section is only as trusted as its weakest figure); null when none. */
export function lowestTrust(levels: readonly TrustLevel[]): TrustLevel | null {
  if (levels.length === 0) return null;
  return levels.reduce((a, b) => (TRUST_LEVELS.indexOf(a) <= TRUST_LEVELS.indexOf(b) ? a : b));
}
