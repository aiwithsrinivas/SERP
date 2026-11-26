import { z } from 'zod';
import {
  canSchema, districtHeadSchema, isoDate, isoDateTime, num, opt, optNum, registerColumns, text, uuid,
} from './agri-common';

/**
 * Custom Hiring Centres, slice 1 (DATABASE_DESIGN §14.4.1): the platform vocabulary shared by the portal screens, the
 * portal.chc_* RPC catalogue entries and the Zod result schemas. Client-safe subpath `@serp/db/chc` (zod only, never
 * the secret key). The vocabulary is PLATFORM configuration until the category registry exists (OPEN_DECISIONS #71):
 * no district, mandal or scheme literal.
 */
export const CENTRE_STATUSES = ['proposed', 'operational', 'not_operational', 'closed'] as const;
export const MANAGED_BY_KINDS = ['fpo', 'vo', 'ms', 'other'] as const;
export const EQUIPMENT_TYPES = [
  'tractor', 'power_tiller', 'rotavator', 'cultivator', 'plough', 'disc_harrow', 'seed_drill', 'planter', 'transplanter',
  'sprayer', 'power_weeder', 'reaper', 'harvester', 'thresher', 'trailer', 'other',
] as const;
export const EQUIPMENT_CONDITIONS = ['new', 'good', 'fair', 'poor'] as const;
export const NOT_WORKING_REASONS = ['repair_pending', 'no_driver', 'low_demand', 'registration_pending', 'no_shed', 'decision_pending', 'other'] as const;
export const CHARGE_UNITS = ['hour', 'acre', 'day', 'trip'] as const;
export const HIRE_STATUSES = ['completed', 'cancelled'] as const;
export const MAINTENANCE_KINDS = ['service', 'repair'] as const;
export const CHC_VERIFY_TYPES = ['centre', 'equipment', 'rate', 'hire', 'maintenance'] as const;
export const CHC_REMOVE_TYPES = ['equipment', 'rate', 'hire', 'maintenance'] as const;
/** Tabs of a centre's record page (route segments). */
export const CHC_TABS = ['equipment', 'rates', 'hires', 'maintenance', 'history'] as const;
/**
 * Link role of the institution that runs a centre (inst.institution_types.link_roles; trigger argument of
 * chc.centres.centres_04_institution). Which TYPES have it is configuration (DATABASE_DESIGN §4.5.1).
 */
export const CHC_MANAGER_LINK_ROLE = 'chc_manager';

export type CentreStatus = (typeof CENTRE_STATUSES)[number];
export type ChargeUnit = (typeof CHARGE_UNITS)[number];
export type ChcVerifyType = (typeof CHC_VERIFY_TYPES)[number];
export type ChcRemoveType = (typeof CHC_REMOVE_TYPES)[number];
export type ChcTab = (typeof CHC_TABS)[number];

/**
 * portal.chc_* functions (migration 20261127200100_portal_chc_ifc_rpc.sql; chc_centres and chc_save_centre widened by
 * 20261127400100_portal_register_links_rpc.sql); merged into the portal catalogue.
 */
export const chcRpc = {
  chc_overview: { returns: 'json', args: ['p_district_code'], service: false },
  chc_centres: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  chc_equipment: { returns: 'rows', args: ['p_district_code', 'p_centre_id'], service: false },
  chc_rates: { returns: 'rows', args: ['p_district_code', 'p_centre_id'], service: false },
  chc_hires: { returns: 'rows', args: ['p_district_code', 'p_centre_id'], service: false },
  chc_maintenance: { returns: 'rows', args: ['p_district_code', 'p_centre_id'], service: false },
  chc_save_centre: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_name_en', 'p_name_te', 'p_geo_unit_id', 'p_managed_by_kind', 'p_opened_on',
      'p_committee_formed_on', 'p_committee_size', 'p_committee_note', 'p_status', 'p_notes', 'p_managed_by_institution_id'],
    service: false,
  },
  chc_save_equipment: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_centre_id', 'p_equipment_type', 'p_label', 'p_make', 'p_model',
      'p_specification', 'p_registration_no', 'p_purchase_value', 'p_purchased_on', 'p_condition', 'p_is_working',
      'p_not_working_reason', 'p_not_working_note'],
    service: false,
  },
  chc_save_rate: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_centre_id', 'p_equipment_type', 'p_charge_unit', 'p_rate', 'p_market_rate',
      'p_effective_from', 'p_effective_to', 'p_approved_note'],
    service: false,
  },
  chc_save_hire: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_centre_id', 'p_equipment_id', 'p_hire_date', 'p_quantity', 'p_charge_unit',
      'p_rate', 'p_charges', 'p_amount_received', 'p_requester_name', 'p_requester_village_id', 'p_status', 'p_notes'],
    service: false,
  },
  chc_save_maintenance: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_centre_id', 'p_equipment_id', 'p_kind', 'p_started_on', 'p_completed_on',
      'p_downtime_days', 'p_cost', 'p_description', 'p_done_by'],
    service: false,
  },
  chc_verify: { returns: 'scalar', args: ['p_district_code', 'p_item_type', 'p_id'], service: false },
  chc_remove: { returns: 'scalar', args: ['p_district_code', 'p_item_type', 'p_id', 'p_reason'], service: false },
  chc_history: { returns: 'rows', args: ['p_district_code', 'p_centre_id'], service: false },
} as const;

const money = z.object({ count: num, charges: num, revenue: num });

export const chcOverviewSchema = z.object({
  district: districtHeadSchema,
  period: z.object({ today: isoDate, month_start: isoDate, fy_start: isoDate }),
  centres: z.object({ total: num, proposed: num, operational: num, not_operational: num, closed: num, verified: num }),
  equipment: z.object({ total: num, working: num, not_working: num }),
  not_working_reasons: z.array(z.object({ reason: text, n: num })),
  hires: z.object({ month: money, year: money }),
  by_mandal: z.array(z.object({ mandal_id: uuid, name_en: z.string(), name_te: text, centres: num, equipment: num, working: num })),
  can: canSchema,
});
export type ChcOverview = z.infer<typeof chcOverviewSchema>;

export const centreRowSchema = z.object({
  id: uuid,
  name_en: z.string(),
  name_te: text,
  geo_unit_id: uuid,
  place_level: text,
  place_name_en: text,
  place_name_te: text,
  mandal_id: opt(uuid),
  mandal_name_en: text,
  mandal_name_te: text,
  managed_by_kind: opt(z.enum(MANAGED_BY_KINDS)),
  managed_by_institution_id: opt(uuid),
  opened_on: opt(isoDate),
  committee_formed_on: opt(isoDate),
  committee_size: optNum,
  committee_note: text,
  status: z.enum(CENTRE_STATUSES),
  notes: text,
  equipment_total: num,
  equipment_working: num,
  hires_month: num,
  revenue_month: num,
  revenue_year: num,
  created_at: isoDateTime,
  ...registerColumns,
  // The linked institution (null when not linked, or when the caller cannot read it: RLS).
  managed_by_name_en: text,
  managed_by_name_te: text,
  managed_by_type: text,
  managed_by_official_code: text,
  managed_by_status: text,
});
export type CentreRow = z.infer<typeof centreRowSchema>;

export const equipmentRowSchema = z.object({
  id: uuid,
  centre_id: uuid,
  equipment_type: z.string(),
  label: z.string(),
  make: text,
  model: text,
  specification: text,
  registration_no: text,
  purchase_value: optNum,
  purchased_on: opt(isoDate),
  condition: opt(z.enum(EQUIPMENT_CONDITIONS)),
  is_working: z.boolean(),
  not_working_reason: text,
  not_working_note: text,
  unit_id: opt(uuid),
  hires_total: num,
  ...registerColumns,
});
export type EquipmentRow = z.infer<typeof equipmentRowSchema>;

export const rateRowSchema = z.object({
  id: uuid,
  centre_id: uuid,
  equipment_type: z.string(),
  charge_unit: z.enum(CHARGE_UNITS),
  rate: num,
  market_rate: optNum,
  effective_from: isoDate,
  effective_to: opt(isoDate),
  approved_note: text,
  in_force: z.boolean(),
  ...registerColumns,
});
export type RateRow = z.infer<typeof rateRowSchema>;

export const hireRowSchema = z.object({
  id: uuid,
  centre_id: uuid,
  equipment_id: uuid,
  equipment_label: text,
  equipment_type: text,
  hire_date: isoDate,
  quantity: num,
  charge_unit: z.enum(CHARGE_UNITS),
  rate: optNum,
  charges: num,
  amount_received: num,
  requester_name: text,
  requester_village_id: opt(uuid),
  village_name_en: text,
  village_name_te: text,
  status: z.enum(HIRE_STATUSES),
  notes: text,
  ...registerColumns,
});
export type HireRow = z.infer<typeof hireRowSchema>;

export const maintenanceRowSchema = z.object({
  id: uuid,
  centre_id: uuid,
  equipment_id: uuid,
  equipment_label: text,
  kind: z.enum(MAINTENANCE_KINDS),
  started_on: isoDate,
  completed_on: opt(isoDate),
  downtime_days: optNum,
  cost: optNum,
  description: z.string(),
  done_by: text,
  ...registerColumns,
});
export type MaintenanceRow = z.infer<typeof maintenanceRowSchema>;

export { historyEventSchema, savedRowSchema, TRUST_LEVELS } from './agri-common';
export type { HistoryEvent, SavedRow, TrustLevel } from './agri-common';
