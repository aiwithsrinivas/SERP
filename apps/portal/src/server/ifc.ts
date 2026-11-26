import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  achievementRowSchema, areaRowSchema, clusterRowSchema, historyEventSchema, ifcOverviewSchema, lscRowSchema, lscServiceRowSchema,
  planLineRowSchema, savedRowSchema, type AchievementRow, type AreaRow, type ClusterRow, type HistoryEvent, type IfcOverview,
  type IfcRemoveType, type IfcVerifyType, type LscRow, type LscServiceRow, type PlanLineRow,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { AchievementForm, AreaForm, ClusterForm, LscForm, LscServiceForm, PlanLineForm } from '@/lib/agri-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * IFC data access (DATABASE_DESIGN §14.5.1): typed calls of the portal.ifc_* functions, validated with Zod. RLS and the
 * trust guard decide every row and step.
 */
export interface IfcSession extends DistrictSession {
  overview: IfcOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const ifcOverview = cache(async (be: Backend, district: string, quarter: string | null): Promise<IfcOverview | null> => {
  const raw = await be.rpc('ifc_overview', { p_district_code: district, p_quarter_start: quarter });
  return raw === null ? null : ifcOverviewSchema.parse(raw);
});

/** `/d/[district]/ifc/…`: the district must be the user's and the user needs the permission (default: the menu entry's). */
export async function requireIfc(district: string, permission = permissionOf('ifc.clusters'), quarter: string | null = null): Promise<IfcSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await ifcOverview(session.be, district, quarter);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const listClusters = cache(async (be: Backend, district: string, id: string | null = null): Promise<ClusterRow[]> =>
  clusterRowSchema.array().parse(await be.rpc('ifc_clusters', { p_district_code: district, p_id: id })));
export async function oneCluster(be: Backend, district: string, id: string): Promise<ClusterRow | null> {
  return (await listClusters(be, district, id))[0] ?? null;
}
export const listAreas = cache(async (be: Backend, district: string, clusterId: string): Promise<AreaRow[]> =>
  areaRowSchema.array().parse(await be.rpc('ifc_areas', { p_district_code: district, p_cluster_id: clusterId })));
export const listPlan = cache(async (be: Backend, district: string, clusterId: string, from: string | null, to: string | null): Promise<PlanLineRow[]> =>
  planLineRowSchema.array().parse(await be.rpc('ifc_plan', { p_district_code: district, p_cluster_id: clusterId, p_from: from, p_to: to })));
export const listAchievements = cache(async (be: Backend, district: string, clusterId: string): Promise<AchievementRow[]> =>
  achievementRowSchema.array().parse(await be.rpc('ifc_achievements', { p_district_code: district, p_cluster_id: clusterId })));
export const clusterLsc = cache(async (be: Backend, district: string, clusterId: string): Promise<LscRow | null> =>
  lscRowSchema.array().parse(await be.rpc('ifc_lsc', { p_district_code: district, p_cluster_id: clusterId }))[0] ?? null);
export const listLscServices = cache(async (be: Backend, district: string, clusterId: string): Promise<LscServiceRow[]> =>
  lscServiceRowSchema.array().parse(await be.rpc('ifc_lsc_services', { p_district_code: district, p_cluster_id: clusterId })));
export async function clusterHistory(be: Backend, district: string, clusterId: string): Promise<HistoryEvent[]> {
  return historyEventSchema.array().parse(await be.rpc('ifc_history', { p_district_code: district, p_cluster_id: clusterId }));
}

const saved = (rows: unknown): string => savedRowSchema.array().length(1).parse(rows)[0]!.saved_id;

export async function saveCluster(be: Backend, f: ClusterForm): Promise<string> {
  return saved(await be.rpc('ifc_save_cluster', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_cluster_code: f.clusterCode, p_name_en: f.nameEn,
    p_name_te: f.nameTe, p_phase: f.phase, p_geo_unit_id: f.geoUnitId, p_target_households: s(f.targetHouseholds),
    p_covered_households: s(f.coveredHouseholds), p_covered_as_of: f.coveredAsOf, p_covered_source: f.coveredSource, p_notes: f.notes,
    p_linked_fpo_institution_id: f.linkedFpoInstitutionId,
  }));
}

export async function addArea(be: Backend, f: AreaForm): Promise<void> {
  await be.rpc('ifc_add_area', { p_district_code: f.district, p_cluster_id: f.clusterId, p_area_unit_id: f.areaUnitId });
}

export async function savePlanLine(be: Backend, f: PlanLineForm): Promise<string> {
  return saved(await be.rpc('ifc_save_plan_line', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_cluster_id: f.clusterId, p_activity_en: f.activityEn,
    p_activity_te: f.activityTe, p_category: f.category, p_funding_source: f.fundingSource, p_period_month: f.periodMonth,
    p_target_value: s(f.targetValue), p_target_unit: f.targetUnit,
  }));
}

export async function saveAchievement(be: Backend, f: AchievementForm): Promise<string> {
  return saved(await be.rpc('ifc_save_achievement', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_plan_line_id: f.planLineId, p_achieved_on: f.achievedOn,
    p_value: s(f.value), p_source_note: f.sourceNote, p_notes: f.notes,
  }));
}

export async function saveLsc(be: Backend, f: LscForm): Promise<string> {
  return saved(await be.rpc('ifc_save_lsc', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_cluster_id: f.clusterId, p_name_en: f.nameEn,
    p_name_te: f.nameTe, p_status: f.status, p_services: f.services.join(','), p_location_unit_id: f.locationUnitId,
    p_location_note: f.locationNote, p_opened_on: f.openedOn,
  }));
}

export async function saveLscService(be: Backend, f: LscServiceForm): Promise<string> {
  return saved(await be.rpc('ifc_save_lsc_service', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_lsc_id: f.lscId, p_service: f.service,
    p_served_on: f.servedOn, p_households_served: s(f.householdsServed), p_value_inr: s(f.valueInr), p_description: f.description,
  }));
}

export async function verifyIfc(be: Backend, district: string, type: IfcVerifyType, id: string): Promise<void> {
  await be.rpc('ifc_verify', { p_district_code: district, p_item_type: type, p_id: id });
}

export async function removeIfc(be: Backend, district: string, type: IfcRemoveType, id: string, reason: string): Promise<void> {
  await be.rpc('ifc_remove', { p_district_code: district, p_item_type: type, p_id: id, p_reason: reason });
}
