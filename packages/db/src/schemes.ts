import { z } from 'zod';
import { TRUST_LEVELS, INDICATOR_UNITS, progressPct } from './dashboard';

/**
 * Scheme catalogue, district programmes and targets slice 1 (DATABASE_DESIGN §14.1.3): the portal.scheme_* /
 * portal.target_* catalogue entries, the Zod result schemas and the pure view logic shared by the portal screens.
 * Client-safe (no secret, no server import): client components import it as `@serp/db/schemes`.
 * No programme, district or role literal lives here; vocabularies are platform codes (like the trust levels).
 */

/** Catalogue entries spread into portalRpc (rpc.ts). Arguments are strings or null on both transports (ADR-22). */
export const schemesRpc = {
  scheme_overview: { returns: 'json', args: ['p_district_code'], service: false },
  scheme_catalogue: { returns: 'rows', args: ['p_district_code', 'p_programme_code'], service: false },
  scheme_set_district: {
    returns: 'scalar',
    args: ['p_district_code', 'p_programme_code', 'p_status', 'p_local_name_en', 'p_local_name_te', 'p_note_en', 'p_row_version'],
    service: false,
  },
  scheme_targets: { returns: 'rows', args: ['p_district_code', 'p_programme_code', 'p_financial_year', 'p_id'], service: false },
  scheme_achievement: { returns: 'rows', args: ['p_district_code', 'p_programme_code', 'p_financial_year', 'p_quarter'], service: false },
  target_save: {
    returns: 'scalar',
    args: ['p_district_code', 'p_programme_code', 'p_geo_unit_id', 'p_financial_year', 'p_quarter', 'p_target_value', 'p_source_note_en',
      'p_source_note_te', 'p_id', 'p_row_version'],
    service: false,
  },
  target_verify: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version'], service: false },
  scheme_catalogue_save: {
    returns: 'scalar',
    args: ['p_programme_code', 'p_row_version', 'p_category_code', 'p_name_en', 'p_name_te', 'p_full_name_en', 'p_name_confirmed',
      'p_sector_code', 'p_beneficiary_type', 'p_funding_source_en', 'p_eligibility_summary_en', 'p_eligibility_summary_te',
      'p_facts_source_en', 'p_measure_indicator_code'],
    service: false,
  },
} as const;

// ---------------------------------------------------------------------------------------------
// Vocabulary (platform codes, checked by the database too)
// ---------------------------------------------------------------------------------------------
/** DATABASE_DESIGN §5 beneficiary types (proj.programmes.beneficiary_type check). Labels: i18n schemes.beneficiary.*. */
export const BENEFICIARY_TYPES = ['member', 'shg', 'vo', 'fpo', 'enterprise', 'farmer', 'household'] as const;
export type BeneficiaryType = (typeof BENEFICIARY_TYPES)[number];
export const DISTRICT_STATUSES = ['enabled', 'disabled'] as const;
export type DistrictStatus = (typeof DISTRICT_STATUSES)[number];
export const ACHIEVEMENT_SOURCES = ['aggregate', 'units'] as const;
export const QUARTERS = [1, 2, 3, 4] as const;
/** Filter value for "not supplied by SERP yet" (null facts). */
export const NOT_SUPPLIED = 'none';
/** What the catalogue list may show: every scheme, the ones this district runs, or the others. */
export const RUN_FILTERS = ['all', 'enabled', 'not_enabled'] as const;
export type RunFilter = (typeof RUN_FILTERS)[number];
export const SCHEME_TABS = ['overview', 'targets', 'district'] as const;
export type SchemeTab = (typeof SCHEME_TABS)[number];

// ---------------------------------------------------------------------------------------------
// Result schemas. Dates arrive as strings (PostgREST) or Date objects (PGlite); numerics as numbers or strings.
// ---------------------------------------------------------------------------------------------
const isoDateTime = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? new Date(v).toISOString() : v.toISOString()));
const isoDate = z.union([z.string(), z.date()]).transform((v) => (typeof v === 'string' ? v.slice(0, 10) : v.toISOString().slice(0, 10)));
const opt = <T extends z.ZodType>(t: T) => t.nullable().optional().transform((v) => v ?? null);
const text = opt(z.string());
const num = opt(z.union([z.number(), z.string()]).transform((v) => Number(v)).pipe(z.number().finite()));
const int = opt(z.union([z.number(), z.string()]).transform((v) => Number(v)).pipe(z.number().int()));
const uuid = z.string().uuid();

export const stageSchema = z.object({
  code: z.string(),
  name_en: z.string(),
  name_te: text,
  counts_as_achievement: z.boolean().nullable().optional().transform((v) => v ?? null),
});
export type Stage = z.infer<typeof stageSchema>;

export const schemeOverviewSchema = z.object({
  district: z.object({ id: uuid, code: z.string(), name_en: z.string(), name_te: text, status: z.string() }),
  financial_year: z.string(),
  enabled_count: z.coerce.number().int(),
  can: z.object({
    read: z.boolean(), manage_catalogue: z.boolean(), enable: z.boolean(), targets_read: z.boolean(), targets_set: z.boolean(),
    targets_verify: z.boolean(), figures_read: z.boolean(),
  }),
});
export type SchemeOverview = z.infer<typeof schemeOverviewSchema>;

export const schemeRowSchema = z.object({
  code: z.string(),
  category_code: z.string(),
  name_en: z.string(),
  name_te: text,
  full_name_en: text,
  name_confirmed: z.boolean(),
  name_note_en: text,
  sector_code: text,
  beneficiary_type: opt(z.enum(BENEFICIARY_TYPES)),
  funding_source_en: text,
  eligibility_summary_en: text,
  eligibility_summary_te: text,
  facts_source_en: text,
  stages: z.array(stageSchema).nullable().optional().transform((v) => v ?? []),
  measure_indicator_code: text,
  sort_order: z.coerce.number().int(),
  record_status: z.string(),
  row_version: z.coerce.number().int(),
  district_status: opt(z.enum(DISTRICT_STATUSES)),
  local_name_en: text,
  local_name_te: text,
  achievement_source: opt(z.enum(ACHIEVEMENT_SOURCES)),
  district_note_en: text,
  district_row_version: int,
  district_updated_at: opt(isoDateTime),
  target_count: z.coerce.number().int(),
});
export type SchemeRow = z.infer<typeof schemeRowSchema>;

export const targetRowSchema = z.object({
  id: uuid,
  programme_code: z.string(),
  geo_unit_id: opt(uuid),
  geo_level: text,
  geo_name_en: text,
  geo_name_te: text,
  financial_year: z.string(),
  quarter: int,
  target_value: z.union([z.number(), z.string()]).transform((v) => Number(v)).pipe(z.number().finite()),
  unit: z.enum(INDICATOR_UNITS),
  source_note_en: z.string(),
  source_note_te: text,
  trust_level: z.enum(TRUST_LEVELS),
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  created_by_name: text,
  created_by_me: z.boolean(),
  updated_at: isoDateTime,
  updated_by_name: text,
  last_changed_by_me: z.boolean(),
  verified_at: opt(isoDateTime),
  verified_by_name: text,
});
export type TargetRecord = z.infer<typeof targetRowSchema>;

export const achievementRowSchema = z.object({
  programme_code: z.string(),
  geo_unit_id: opt(uuid),
  geo_name_en: text,
  geo_name_te: text,
  achieved_value: num,
  unit: z.enum(INDICATOR_UNITS),
  method: z.enum(['aggregate', 'units']),
  trust_level: z.enum(TRUST_LEVELS),
  source_system: z.string(),
  source_note_en: text,
  source_note_te: text,
  as_of: opt(isoDate),
  period_label: text,
  report_id: opt(uuid),
  quality_flag: text,
});
export type AchievementRecord = z.infer<typeof achievementRowSchema>;

// ---------------------------------------------------------------------------------------------
// View logic (pure; Vitest in apps/portal/test/schemes-view.test.ts)
// ---------------------------------------------------------------------------------------------

/** True for YYYY-YY with consecutive years (same rule as proj.valid_financial_year). */
export function isFinancialYear(v: string): boolean {
  const m = /^(20\d{2})-(\d{2})$/.exec(v);
  return m !== null && (Number(m[1]!.slice(2)) + 1) % 100 === Number(m[2]);
}

/** Financial year (from 1 April) of an ISO date: 2026-11-28 → 2026-27. */
export function financialYearOf(isoDay: string): string {
  const y = Number(isoDay.slice(0, 4));
  const m = Number(isoDay.slice(5, 7));
  const start = m >= 4 ? y : y - 1;
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`;
}

/** The year before and after a financial year (for the year switcher). */
export function shiftYear(fy: string, by: number): string {
  const start = Number(fy.slice(0, 4)) + by;
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`;
}

/** Financial years offered when setting a target: this one and the next (never a past year by default). */
export function targetYears(currentFy: string): string[] {
  return [shiftYear(currentFy, -1), currentFy, shiftYear(currentFy, 1)];
}

/** Key of a place: the district (null) or a mandal id. */
const placeKey = (geo: string | null) => geo ?? 'district';

export interface PlaceRow {
  key: string;
  geoUnitId: string | null;
  nameEn: string | null;
  nameTe: string | null;
  target: TargetRecord | null;
  achievement: AchievementRecord | null;
  /** Achieved as a share of target; null when there is no target, no achievement or the units differ. */
  pct: number | null;
  sameUnit: boolean;
}

/**
 * Target vs achievement by place for one scheme and one period (quarter null = the year): the district row first, then
 * every mandal that has a target or an achievement, by name. Never adds targets or achievements up (each place stands on
 * its own source), and compares only when both are in the same unit.
 */
export function placeRows(targets: readonly TargetRecord[], achievements: readonly AchievementRecord[], quarter: number | null, locale = 'en'): PlaceRow[] {
  const map = new Map<string, PlaceRow>();
  const get = (geo: string | null, en: string | null, te: string | null) => {
    const key = placeKey(geo);
    let row = map.get(key);
    if (!row) {
      row = { key, geoUnitId: geo, nameEn: en, nameTe: te, target: null, achievement: null, pct: null, sameUnit: true };
      map.set(key, row);
    }
    return row;
  };
  get(null, null, null);
  for (const t of targets) if (t.quarter === quarter) get(t.geo_unit_id, t.geo_name_en, t.geo_name_te).target = t;
  for (const a of achievements) get(a.geo_unit_id, a.geo_name_en, a.geo_name_te).achievement = a;
  for (const row of map.values()) {
    row.sameUnit = !row.target || !row.achievement || row.target.unit === row.achievement.unit;
    row.pct = row.target && row.achievement && row.sameUnit ? progressPct(row.achievement.achieved_value, row.target.target_value) : null;
  }
  const name = (r: PlaceRow) => (locale === 'te' ? r.nameTe ?? r.nameEn : r.nameEn) ?? '';
  return [...map.values()].sort((a, b) => (a.geoUnitId === null ? -1 : b.geoUnitId === null ? 1 : name(a).localeCompare(name(b), locale)));
}

export interface CatalogueFilters {
  category: string | null;
  sector: string | null;
  beneficiary: string | null;
  run: RunFilter;
  q: string;
}

/** URL parameters of the catalogue list (unknown values fall back to "all"). */
export function catalogueFilters(params: Record<string, string | undefined>, categories: readonly string[], sectors: readonly string[]): CatalogueFilters {
  const pick = (v: string | undefined, allowed: readonly string[]) => (v && (allowed.includes(v) || v === NOT_SUPPLIED) ? v : null);
  return {
    category: params.category && categories.includes(params.category) ? params.category : null,
    sector: pick(params.sector, sectors),
    beneficiary: pick(params.beneficiary, BENEFICIARY_TYPES),
    run: (RUN_FILTERS as readonly string[]).includes(params.run ?? '') ? (params.run as RunFilter) : 'all',
    q: (params.q ?? '').trim().slice(0, 80),
  };
}

const matchFact = (value: string | null, filter: string | null) => filter === null || (filter === NOT_SUPPLIED ? value === null : value === filter);

/** Applies the catalogue filters (search on the English, Telugu and local names and the code). */
export function filterCatalogue<T extends Pick<SchemeRow, 'code' | 'category_code' | 'sector_code' | 'beneficiary_type' | 'district_status' | 'name_en' | 'name_te' | 'full_name_en' | 'local_name_en' | 'local_name_te'>>(
  rows: readonly T[], f: CatalogueFilters): T[] {
  const q = f.q.toLocaleLowerCase();
  return rows.filter((r) => (f.category === null || r.category_code === f.category)
    && matchFact(r.sector_code, f.sector) && matchFact(r.beneficiary_type, f.beneficiary)
    && (f.run === 'all' || (f.run === 'enabled' ? r.district_status === 'enabled' : r.district_status !== 'enabled'))
    && (q === '' || [r.code, r.name_en, r.name_te, r.full_name_en, r.local_name_en, r.local_name_te]
      .some((x) => (x ?? '').toLocaleLowerCase().includes(q))));
}

/** The name a district uses for a scheme: its local label first, else the state name (Telugu when present). */
export function schemeLabel(locale: string, r: Pick<SchemeRow, 'name_en' | 'name_te' | 'local_name_en' | 'local_name_te'>): string {
  if (locale === 'te') return r.local_name_te ?? r.name_te ?? r.local_name_en ?? r.name_en;
  return r.local_name_en ?? r.name_en;
}
