import { z } from 'zod';
import {
  canSchema, districtHeadSchema, isoDate, isoDateTime, num, opt, optNum, registerColumns, text, uuid,
} from './agri-common';

/**
 * Integrated Farming Clusters and LSCs, slice 1 (DATABASE_DESIGN §14.5.1): platform vocabulary, the portal.ifc_* RPC
 * catalogue entries and the Zod result schemas. Client-safe subpath `@serp/db/ifc`. Counts only: there is no household
 * record (OPEN_DECISIONS #10). Activity categories and LSC services are platform vocabulary until the category registry
 * exists (OPEN_DECISIONS #71); funding sources are text until proj.programmes exists (OPEN_DECISIONS #74).
 */
export const IFC_PHASES = ['I', 'II', 'III'] as const;
export const PLAN_CATEGORIES = ['agri', 'livestock', 'fishery', 'production', 'marketing', 'service', 'trading', 'other'] as const;
export const TARGET_UNITS = ['households', 'number', 'acres', 'tonnes'] as const;
export const LSC_STATUSES = ['not_started', 'premises_identified', 'operational'] as const;
export const LSC_SERVICES = ['inputs', 'chc_booking', 'advisory', 'aggregation', 'market_linkage'] as const;
export const IFC_VERIFY_TYPES = ['cluster', 'plan_line', 'achievement', 'lsc', 'lsc_service'] as const;
export const IFC_REMOVE_TYPES = ['area', 'plan_line', 'achievement', 'lsc_service'] as const;
/** Tabs of a cluster's record page (route segments). */
export const IFC_TABS = ['plan', 'achievements', 'lsc', 'history'] as const;
/**
 * Link role of a cluster's FPO (inst.institution_types.link_roles; trigger argument of ifc.clusters.clusters_04_institution).
 * Which TYPES have it is configuration (DATABASE_DESIGN §4.5.1).
 */
export const IFC_FPO_LINK_ROLE = 'ifc_fpo';

export type IfcPhase = (typeof IFC_PHASES)[number];
export type LscStatus = (typeof LSC_STATUSES)[number];
export type IfcVerifyType = (typeof IFC_VERIFY_TYPES)[number];
export type IfcRemoveType = (typeof IFC_REMOVE_TYPES)[number];
export type IfcTab = (typeof IFC_TABS)[number];

/**
 * portal.ifc_* functions (migration 20261127200100_portal_chc_ifc_rpc.sql; ifc_clusters and ifc_save_cluster widened by
 * 20261127400100_portal_register_links_rpc.sql); merged into the portal catalogue.
 */
export const ifcRpc = {
  ifc_overview: { returns: 'json', args: ['p_district_code', 'p_quarter_start'], service: false },
  ifc_clusters: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  ifc_areas: { returns: 'rows', args: ['p_district_code', 'p_cluster_id'], service: false },
  ifc_plan: { returns: 'rows', args: ['p_district_code', 'p_cluster_id', 'p_from', 'p_to'], service: false },
  ifc_achievements: { returns: 'rows', args: ['p_district_code', 'p_cluster_id'], service: false },
  ifc_lsc: { returns: 'rows', args: ['p_district_code', 'p_cluster_id'], service: false },
  ifc_lsc_services: { returns: 'rows', args: ['p_district_code', 'p_cluster_id'], service: false },
  ifc_save_cluster: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_cluster_code', 'p_name_en', 'p_name_te', 'p_phase', 'p_geo_unit_id',
      'p_target_households', 'p_covered_households', 'p_covered_as_of', 'p_covered_source', 'p_notes', 'p_linked_fpo_institution_id'],
    service: false,
  },
  ifc_add_area: { returns: 'scalar', args: ['p_district_code', 'p_cluster_id', 'p_area_unit_id'], service: false },
  ifc_save_plan_line: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_cluster_id', 'p_activity_en', 'p_activity_te', 'p_category',
      'p_funding_source', 'p_period_month', 'p_target_value', 'p_target_unit'],
    service: false,
  },
  ifc_save_achievement: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_plan_line_id', 'p_achieved_on', 'p_value', 'p_source_note', 'p_notes'],
    service: false,
  },
  ifc_save_lsc: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_cluster_id', 'p_name_en', 'p_name_te', 'p_status', 'p_services',
      'p_location_unit_id', 'p_location_note', 'p_opened_on'],
    service: false,
  },
  ifc_save_lsc_service: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_lsc_id', 'p_service', 'p_served_on', 'p_households_served', 'p_value_inr',
      'p_description'],
    service: false,
  },
  ifc_verify: { returns: 'scalar', args: ['p_district_code', 'p_item_type', 'p_id'], service: false },
  ifc_remove: { returns: 'scalar', args: ['p_district_code', 'p_item_type', 'p_id', 'p_reason'], service: false },
  ifc_history: { returns: 'rows', args: ['p_district_code', 'p_cluster_id'], service: false },
} as const;

export const ifcOverviewSchema = z.object({
  district: districtHeadSchema,
  quarter: z.object({ start: isoDate, end: isoDate }),
  clusters: z.object({
    total: num, phase_i: num, phase_ii: num, phase_iii: num.default(0), target_households: num, covered_households: num, with_covered_count: num, verified: num,
  }),
  lsc: z.object({ not_started: num, premises_identified: num, operational: num }),
  by_mandal: z.array(z.object({
    mandal_id: uuid, name_en: z.string(), name_te: text, clusters: num, phase_i: num, phase_ii: num, phase_iii: num.default(0), target_households: num,
    covered_households: num,
  })),
  progress: z.array(z.object({
    cluster_id: uuid, cluster_code: z.string(), name_en: z.string(), name_te: text, phase: z.enum(IFC_PHASES), lines: num,
    progress: optNum, progress_verified: optNum,
  })),
  can: canSchema,
});
export type IfcOverview = z.infer<typeof ifcOverviewSchema>;

export const clusterRowSchema = z.object({
  id: uuid,
  cluster_code: z.string(),
  name_en: z.string(),
  name_te: text,
  phase: z.enum(IFC_PHASES),
  geo_unit_id: uuid,
  mandal_name_en: text,
  mandal_name_te: text,
  linked_fpo_institution_id: opt(uuid),
  target_households: optNum,
  covered_households: optNum,
  covered_as_of: opt(isoDate),
  covered_source: text,
  notes: text,
  areas: num,
  lsc_id: opt(uuid),
  lsc_status: opt(z.enum(LSC_STATUSES)),
  quarter_lines: num,
  quarter_progress: optNum,
  quarter_progress_verified: optNum,
  created_at: isoDateTime,
  ...registerColumns,
  // The linked FPO (null when not linked, or when the caller cannot read it: RLS).
  linked_fpo_name_en: text,
  linked_fpo_name_te: text,
  linked_fpo_type: text,
  linked_fpo_official_code: text,
  linked_fpo_status: text,
});
export type ClusterRow = z.infer<typeof clusterRowSchema>;

export const areaRowSchema = z.object({
  id: uuid,
  area_unit_id: uuid,
  level: text,
  name_en: text,
  name_te: text,
  parent_name_en: text,
  parent_name_te: text,
  trust_level: z.string(),
  created_at: isoDateTime,
});
export type AreaRow = z.infer<typeof areaRowSchema>;

export const planLineRowSchema = z.object({
  id: uuid,
  cluster_id: uuid,
  activity_en: z.string(),
  activity_te: text,
  category: z.string(),
  funding_source: text,
  period_month: isoDate,
  target_value: num,
  target_unit: z.enum(TARGET_UNITS),
  achieved: num,
  achieved_verified: num,
  entries: num,
  ...registerColumns,
});
export type PlanLineRow = z.infer<typeof planLineRowSchema>;

export const achievementRowSchema = z.object({
  id: uuid,
  plan_line_id: uuid,
  activity_en: text,
  activity_te: text,
  period_month: opt(isoDate),
  target_unit: opt(z.enum(TARGET_UNITS)),
  achieved_on: isoDate,
  value: num,
  source_note: z.string(),
  notes: text,
  created_at: isoDateTime,
  ...registerColumns,
});
export type AchievementRow = z.infer<typeof achievementRowSchema>;

export const lscRowSchema = z.object({
  id: uuid,
  cluster_id: uuid,
  name_en: z.string(),
  name_te: text,
  status: z.enum(LSC_STATUSES),
  services: z.array(z.string()).nullable().transform((v) => v ?? []),
  location_unit_id: opt(uuid),
  location_name_en: text,
  location_name_te: text,
  location_note: text,
  opened_on: opt(isoDate),
  service_entries: num,
  households_served: num,
  ...registerColumns,
});
export type LscRow = z.infer<typeof lscRowSchema>;

export const lscServiceRowSchema = z.object({
  id: uuid,
  lsc_id: uuid,
  service: z.string(),
  served_on: isoDate,
  households_served: optNum,
  value_inr: optNum,
  description: text,
  ...registerColumns,
});
export type LscServiceRow = z.infer<typeof lscServiceRowSchema>;

/** First day of the financial-year quarter containing an ISO date (Apr–Jun, Jul–Sep, Oct–Dec, Jan–Mar). */
export function quarterStart(isoDay: string): string {
  const [y, m] = isoDay.split('-').map(Number) as [number, number];
  const qm = Math.floor((m - 1) / 3) * 3 + 1;
  return `${y}-${String(qm).padStart(2, '0')}-01`;
}

/** The three months (first days) of the quarter starting at `start`. */
export function quarterMonths(start: string): [string, string, string] {
  const [y, m] = start.split('-').map(Number) as [number, number];
  const at = (k: number) => {
    const mm = m - 1 + k;
    return `${y + Math.floor(mm / 12)}-${String((mm % 12) + 1).padStart(2, '0')}-01`;
  };
  return [at(0), at(1), at(2)];
}

/** Last day of the quarter starting at `start`. */
export function quarterEnd(start: string): string {
  const [, , third] = quarterMonths(start);
  const [y, m] = third.split('-').map(Number) as [number, number];
  return new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10);
}

/** Moves a quarter start by `n` quarters. */
export function shiftQuarter(start: string, n: number): string {
  const [y, m] = start.split('-').map(Number) as [number, number];
  const mm = m - 1 + n * 3;
  const year = y + Math.floor(mm / 12);
  const month = ((mm % 12) + 12) % 12 + 1;
  return `${year}-${String(month).padStart(2, '0')}-01`;
}

export { historyEventSchema, savedRowSchema, TRUST_LEVELS } from './agri-common';
export type { HistoryEvent, SavedRow, TrustLevel } from './agri-common';
