import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  centreRowSchema, chcOverviewSchema, equipmentRowSchema, hireRowSchema, historyEventSchema, maintenanceRowSchema, rateRowSchema,
  savedRowSchema, type CentreRow, type ChcOverview, type ChcRemoveType, type ChcVerifyType, type EquipmentRow, type HireRow,
  type HistoryEvent, type MaintenanceRow, type RateRow,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { CentreForm, EquipmentForm, HireForm, MaintenanceForm, RateForm } from '@/lib/agri-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * CHC data access (DATABASE_DESIGN §14.4.1): typed calls of the portal.chc_* functions. Every result is validated with
 * Zod; RLS and the trust guard in the database decide every row and step.
 */
export interface ChcSession extends DistrictSession {
  overview: ChcOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const chcOverview = cache(async (be: Backend, district: string): Promise<ChcOverview | null> => {
  const raw = await be.rpc('chc_overview', { p_district_code: district });
  return raw === null ? null : chcOverviewSchema.parse(raw);
});

/** `/d/[district]/chc/…`: the district must be the user's and the user needs the permission (default: the menu entry's). */
export async function requireChc(district: string, permission = permissionOf('chc.centres')): Promise<ChcSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await chcOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const listCentres = cache(async (be: Backend, district: string, id: string | null = null): Promise<CentreRow[]> =>
  centreRowSchema.array().parse(await be.rpc('chc_centres', { p_district_code: district, p_id: id })));

export async function oneCentre(be: Backend, district: string, id: string): Promise<CentreRow | null> {
  return (await listCentres(be, district, id))[0] ?? null;
}

export const listEquipment = cache(async (be: Backend, district: string, centreId: string): Promise<EquipmentRow[]> =>
  equipmentRowSchema.array().parse(await be.rpc('chc_equipment', { p_district_code: district, p_centre_id: centreId })));
export const listRates = cache(async (be: Backend, district: string, centreId: string): Promise<RateRow[]> =>
  rateRowSchema.array().parse(await be.rpc('chc_rates', { p_district_code: district, p_centre_id: centreId })));
export const listHires = cache(async (be: Backend, district: string, centreId: string): Promise<HireRow[]> =>
  hireRowSchema.array().parse(await be.rpc('chc_hires', { p_district_code: district, p_centre_id: centreId })));
export const listMaintenance = cache(async (be: Backend, district: string, centreId: string): Promise<MaintenanceRow[]> =>
  maintenanceRowSchema.array().parse(await be.rpc('chc_maintenance', { p_district_code: district, p_centre_id: centreId })));
export async function centreHistory(be: Backend, district: string, centreId: string): Promise<HistoryEvent[]> {
  return historyEventSchema.array().parse(await be.rpc('chc_history', { p_district_code: district, p_centre_id: centreId }));
}

const saved = (rows: unknown): string => savedRowSchema.array().length(1).parse(rows)[0]!.saved_id;

export async function saveCentre(be: Backend, f: CentreForm): Promise<string> {
  return saved(await be.rpc('chc_save_centre', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_name_en: f.nameEn, p_name_te: f.nameTe,
    p_geo_unit_id: f.geoUnitId, p_managed_by_kind: f.managedByKind, p_opened_on: f.openedOn, p_committee_formed_on: f.committeeFormedOn,
    p_committee_size: s(f.committeeSize), p_committee_note: f.committeeNote, p_status: f.status, p_notes: f.notes,
    p_managed_by_institution_id: f.managedByInstitutionId,
  }));
}

export async function saveEquipment(be: Backend, f: EquipmentForm): Promise<string> {
  return saved(await be.rpc('chc_save_equipment', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_centre_id: f.centreId, p_equipment_type: f.equipmentType,
    p_label: f.label, p_make: f.make, p_model: f.model, p_specification: f.specification, p_registration_no: f.registrationNo,
    p_purchase_value: s(f.purchaseValue), p_purchased_on: f.purchasedOn, p_condition: f.condition, p_is_working: s(f.working),
    p_not_working_reason: f.notWorkingReason, p_not_working_note: f.notWorkingNote,
  }));
}

export async function saveRate(be: Backend, f: RateForm): Promise<string> {
  return saved(await be.rpc('chc_save_rate', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_centre_id: f.centreId, p_equipment_type: f.equipmentType,
    p_charge_unit: f.chargeUnit, p_rate: s(f.rate), p_market_rate: s(f.marketRate), p_effective_from: f.effectiveFrom,
    p_effective_to: f.effectiveTo, p_approved_note: f.approvedNote,
  }));
}

export async function saveHire(be: Backend, f: HireForm): Promise<string> {
  return saved(await be.rpc('chc_save_hire', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_centre_id: f.centreId, p_equipment_id: f.equipmentId,
    p_hire_date: f.hireDate, p_quantity: s(f.quantity), p_charge_unit: f.chargeUnit, p_rate: s(f.rate), p_charges: s(f.charges),
    p_amount_received: s(f.amountReceived), p_requester_name: f.requesterName, p_requester_village_id: f.requesterVillageId,
    p_status: f.status, p_notes: f.notes,
  }));
}

export async function saveMaintenance(be: Backend, f: MaintenanceForm): Promise<string> {
  return saved(await be.rpc('chc_save_maintenance', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_centre_id: f.centreId, p_equipment_id: f.equipmentId,
    p_kind: f.kind, p_started_on: f.startedOn, p_completed_on: f.completedOn, p_downtime_days: s(f.downtimeDays), p_cost: s(f.cost),
    p_description: f.description, p_done_by: f.doneBy,
  }));
}

export async function verifyChc(be: Backend, district: string, type: ChcVerifyType, id: string): Promise<void> {
  await be.rpc('chc_verify', { p_district_code: district, p_item_type: type, p_id: id });
}

export async function removeChc(be: Backend, district: string, type: ChcRemoveType, id: string, reason: string): Promise<void> {
  await be.rpc('chc_remove', { p_district_code: district, p_item_type: type, p_id: id, p_reason: reason });
}
