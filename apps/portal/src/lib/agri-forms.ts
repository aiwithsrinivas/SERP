import { districtCodeSchema, uuidSchema } from '@serp/auth';
import {
  CENTRE_STATUSES, CHARGE_UNITS, CHC_REMOVE_TYPES, CHC_VERIFY_TYPES, EQUIPMENT_CONDITIONS, EQUIPMENT_TYPES, HIRE_STATUSES,
  MAINTENANCE_KINDS, MANAGED_BY_KINDS, NOT_WORKING_REASONS,
} from '@serp/db/chc';
import {
  IFC_PHASES, IFC_REMOVE_TYPES, IFC_VERIFY_TYPES, LSC_SERVICES, LSC_STATUSES, PLAN_CATEGORIES, TARGET_UNITS,
} from '@serp/db/ifc';
import { z } from 'zod';
import { formObject, todayIST } from './website-forms';

/**
 * Zod schemas of the CHC and IFC forms (server actions validate with these; the database validates again, DATABASE_DESIGN
 * §14.4.1 / §14.5.1). Messages are i18n keys (`chc.validation.*`, shared by both modules). Pure: unit-tested in
 * test/agri-forms.test.ts.
 */
export { formObject, todayIST };
export type { FormFields } from './website-forms';

const V = (key: string) => `chc.validation.${key}`;

const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const reqUuid = z.string({ error: V('required') }).trim().min(1, V('required')).pipe(uuidSchema);
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'));
const reqDate = z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date'));
const notFuture = (v: string | null) => v === null || v <= todayIST();

/** A number typed by staff: Indian grouping commas and spaces are accepted ("1,25,000"). */
function parseNumber(v: string): number {
  return Number(v.replace(/[,\s₹]/g, ''));
}
const optNumber = (opts: { min?: number; max?: number; integer?: boolean; decimals?: number } = {}) =>
  z.string().trim().optional().transform((v, ctx) => {
    if (!v) return null;
    const n = parseNumber(v);
    if (!Number.isFinite(n)) { ctx.addIssue({ code: 'custom', message: V('number') }); return z.NEVER; }
    if (opts.integer && !Number.isInteger(n)) { ctx.addIssue({ code: 'custom', message: V('wholeNumber') }); return z.NEVER; }
    if (opts.min !== undefined && n < opts.min) { ctx.addIssue({ code: 'custom', message: V(opts.min > 0 ? 'positive' : 'negative') }); return z.NEVER; }
    if (opts.max !== undefined && n > opts.max) { ctx.addIssue({ code: 'custom', message: V('tooLarge') }); return z.NEVER; }
    if (opts.decimals !== undefined && !new RegExp(`^-?\\d*(\\.\\d{0,${opts.decimals}})?$`).test(v.replace(/[,\s₹]/g, ''))) {
      ctx.addIssue({ code: 'custom', message: V('decimals') }); return z.NEVER;
    }
    return n;
  });
const required = <T>(schema: z.ZodType<T | null>) => schema.refine((v) => v !== null, V('required')).transform((v) => v as T);
const money = optNumber({ min: 0, max: 99_999_999_999, decimals: 2 });
const count = optNumber({ min: 0, max: 100_000, integer: true });
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return n;
});

const base = { district: districtCodeSchema, id: optUuid, rowVersion: optInt };

/** A place picked with the mandal → village picker: the village when chosen, else the mandal. */
const place = { mandalId: optUuid, villageId: optUuid };

// ---------------------------------------------------------------------------------------------
// CHC
// ---------------------------------------------------------------------------------------------
export const centreFormSchema = z.object({
  ...base,
  ...place,
  nameEn: reqText(200),
  nameTe: optText(200),
  managedByKind: z.union([z.enum(MANAGED_BY_KINDS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  /** The institution that runs the centre (picker; empty = not linked). The database checks district, type and scope. */
  managedByInstitutionId: optUuid,
  openedOn: optDate.refine(notFuture, V('future')),
  committeeFormedOn: optDate.refine(notFuture, V('future')),
  committeeSize: optNumber({ min: 0, max: 100, integer: true }),
  committeeNote: optText(500),
  status: z.enum(CENTRE_STATUSES, { error: V('required') }),
  notes: optText(2000),
}).superRefine((v, ctx) => {
  if (!v.mandalId && !v.villageId) ctx.addIssue({ code: 'custom', path: ['mandalId'], message: V('placeRequired') });
}).transform((v) => ({ ...v, geoUnitId: (v.villageId ?? v.mandalId) as string }));
export type CentreForm = z.infer<typeof centreFormSchema>;

export const equipmentFormSchema = z.object({
  ...base,
  centreId: reqUuid,
  equipmentType: z.enum(EQUIPMENT_TYPES, { error: V('required') }),
  label: reqText(120),
  make: optText(120),
  model: optText(120),
  specification: optText(500),
  registrationNo: optText(30),
  purchaseValue: money,
  purchasedOn: optDate.refine(notFuture, V('future')),
  condition: z.union([z.enum(EQUIPMENT_CONDITIONS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  working: z.enum(['yes', 'no'], { error: V('required') }).transform((v) => v === 'yes'),
  notWorkingReason: z.union([z.enum(NOT_WORKING_REASONS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  notWorkingNote: optText(500),
}).superRefine((v, ctx) => {
  if (!v.working && !v.notWorkingReason) ctx.addIssue({ code: 'custom', path: ['notWorkingReason'], message: V('reasonRequired') });
}).transform((v) => ({
  ...v,
  notWorkingReason: v.working ? null : v.notWorkingReason,
  notWorkingNote: v.working ? null : v.notWorkingNote,
}));
export type EquipmentForm = z.infer<typeof equipmentFormSchema>;

export const rateFormSchema = z.object({
  ...base,
  centreId: reqUuid,
  equipmentType: z.enum(EQUIPMENT_TYPES, { error: V('required') }),
  chargeUnit: z.enum(CHARGE_UNITS, { error: V('required') }),
  rate: required(optNumber({ min: 0.01, max: 9_999_999, decimals: 2 })),
  marketRate: optNumber({ min: 0, max: 9_999_999, decimals: 2 }),
  effectiveFrom: reqDate,
  effectiveTo: optDate,
  approvedNote: optText(300),
}).superRefine((v, ctx) => {
  if (v.effectiveTo && v.effectiveTo < v.effectiveFrom) ctx.addIssue({ code: 'custom', path: ['effectiveTo'], message: V('dateOrder') });
});
export type RateForm = z.infer<typeof rateFormSchema>;

export const hireFormSchema = z.object({
  ...base,
  ...place,
  centreId: reqUuid,
  equipmentId: reqUuid,
  hireDate: reqDate.refine((v) => notFuture(v), V('future')),
  quantity: required(optNumber({ min: 0.01, max: 100_000, decimals: 2 })),
  chargeUnit: z.enum(CHARGE_UNITS, { error: V('required') }),
  rate: money,
  charges: money,
  amountReceived: required(money),
  requesterName: optText(120),
  status: z.enum(HIRE_STATUSES, { error: V('required') }),
  notes: optText(1000),
}).transform((v) => ({ ...v, requesterVillageId: v.villageId }));
export type HireForm = z.infer<typeof hireFormSchema>;

export const maintenanceFormSchema = z.object({
  ...base,
  centreId: reqUuid,
  equipmentId: reqUuid,
  kind: z.enum(MAINTENANCE_KINDS, { error: V('required') }),
  startedOn: reqDate.refine((v) => notFuture(v), V('future')),
  completedOn: optDate.refine(notFuture, V('future')),
  downtimeDays: optNumber({ min: 0, max: 3650, decimals: 1 }),
  cost: money,
  description: reqText(1000),
  doneBy: optText(200),
}).superRefine((v, ctx) => {
  if (v.completedOn && v.completedOn < v.startedOn) ctx.addIssue({ code: 'custom', path: ['completedOn'], message: V('dateOrder') });
});
export type MaintenanceForm = z.infer<typeof maintenanceFormSchema>;

// ---------------------------------------------------------------------------------------------
// IFC
// ---------------------------------------------------------------------------------------------
export const clusterFormSchema = z.object({
  ...base,
  clusterCode: reqText(40).refine((v) => /^[A-Za-z0-9][A-Za-z0-9/_.-]*$/.test(v), V('code')),
  nameEn: reqText(200),
  nameTe: optText(200),
  phase: z.enum(IFC_PHASES, { error: V('required') }),
  geoUnitId: reqUuid,
  targetHouseholds: count,
  coveredHouseholds: count,
  coveredAsOf: optDate.refine(notFuture, V('future')),
  coveredSource: optText(300),
  notes: optText(2000),
  /** The linked FPO (picker; empty = not linked). The database checks district, type and scope. */
  linkedFpoInstitutionId: optUuid,
}).superRefine((v, ctx) => {
  if (v.coveredHouseholds !== null) {
    if (!v.coveredAsOf) ctx.addIssue({ code: 'custom', path: ['coveredAsOf'], message: V('coveredDate') });
    if (!v.coveredSource) ctx.addIssue({ code: 'custom', path: ['coveredSource'], message: V('coveredSource') });
  }
});
export type ClusterForm = z.infer<typeof clusterFormSchema>;

export const areaFormSchema = z.object({
  district: districtCodeSchema,
  clusterId: reqUuid,
  ...place,
}).superRefine((v, ctx) => {
  if (!v.mandalId && !v.villageId) ctx.addIssue({ code: 'custom', path: ['mandalId'], message: V('placeRequired') });
}).transform((v) => ({ ...v, areaUnitId: (v.villageId ?? v.mandalId) as string }));
export type AreaForm = z.infer<typeof areaFormSchema>;

const month = z.string({ error: V('required') }).trim().min(1, V('required'))
  .refine((v) => /^\d{4}-\d{2}$/.test(v) && Number(v.slice(5)) >= 1 && Number(v.slice(5)) <= 12, V('month'))
  .transform((v) => `${v}-01`);

export const planLineFormSchema = z.object({
  ...base,
  clusterId: reqUuid,
  activityEn: reqText(200),
  activityTe: optText(200),
  category: z.enum(PLAN_CATEGORIES, { error: V('required') }),
  fundingSource: optText(200),
  periodMonth: month,
  targetValue: required(optNumber({ min: 0, max: 10_000_000, decimals: 2 })),
  targetUnit: z.enum(TARGET_UNITS, { error: V('required') }),
});
export type PlanLineForm = z.infer<typeof planLineFormSchema>;

export const achievementFormSchema = z.object({
  ...base,
  planLineId: reqUuid,
  achievedOn: reqDate.refine((v) => notFuture(v), V('future')),
  value: required(optNumber({ min: 0.01, max: 10_000_000, decimals: 2 })),
  sourceNote: reqText(300),
  notes: optText(1000),
});
export type AchievementForm = z.infer<typeof achievementFormSchema>;

export const lscFormSchema = z.object({
  ...base,
  ...place,
  clusterId: reqUuid,
  nameEn: reqText(200),
  nameTe: optText(200),
  status: z.enum(LSC_STATUSES, { error: V('required') }),
  services: z.string().optional().transform((v, ctx) => {
    const list = [...new Set((v ?? '').split(',').map((s) => s.trim()).filter(Boolean))];
    if (list.some((s) => !(LSC_SERVICES as readonly string[]).includes(s))) {
      ctx.addIssue({ code: 'custom', message: V('invalid') });
      return z.NEVER;
    }
    return list.sort();
  }),
  locationNote: optText(300),
  openedOn: optDate.refine(notFuture, V('future')),
}).superRefine((v, ctx) => {
  if (v.status === 'operational' && !v.openedOn) ctx.addIssue({ code: 'custom', path: ['openedOn'], message: V('openedRequired') });
}).transform((v) => ({ ...v, locationUnitId: v.villageId ?? v.mandalId }));
export type LscForm = z.infer<typeof lscFormSchema>;

export const lscServiceFormSchema = z.object({
  ...base,
  lscId: reqUuid,
  service: z.enum(LSC_SERVICES, { error: V('required') }),
  servedOn: reqDate.refine((v) => notFuture(v), V('future')),
  householdsServed: count,
  valueInr: money,
  description: optText(1000),
});
export type LscServiceForm = z.infer<typeof lscServiceFormSchema>;

// ---------------------------------------------------------------------------------------------
// Verify and remove (both modules)
// ---------------------------------------------------------------------------------------------
export const chcVerifySchema = z.object({ district: districtCodeSchema, itemType: z.enum(CHC_VERIFY_TYPES), id: uuidSchema, back: z.string().optional() });
export const chcRemoveSchema = z.object({
  district: districtCodeSchema, itemType: z.enum(CHC_REMOVE_TYPES), id: uuidSchema, reason: reqText(500), back: z.string().optional(),
});
export const ifcVerifySchema = z.object({ district: districtCodeSchema, itemType: z.enum(IFC_VERIFY_TYPES), id: uuidSchema, back: z.string().optional() });
export const ifcRemoveSchema = z.object({
  district: districtCodeSchema, itemType: z.enum(IFC_REMOVE_TYPES), id: uuidSchema, reason: reqText(500), back: z.string().optional(),
});

/** Where to return after a step: a path inside this district's CHC or IFC section only (no open redirect). */
export function safeAgriPath(district: string, section: 'chc' | 'ifc', value: string | undefined): string {
  const root = `/d/${district}/${section}`;
  if (!value || !/^\/d\/[a-z0-9-]+\/(chc|ifc)(\/[a-z0-9/-]*)?$/.test(value) || !value.startsWith(root)) return root;
  return value;
}

/** First issue per field, as i18n keys. */
export function agriFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('chc.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function agriErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      return /verify an entry you entered/i.test(message) ? 'chc.errors.own_entry' : 'chc.errors.forbidden';
    case '40001': return 'chc.errors.stale';
    case '23505': return 'chc.errors.duplicate';
    case 'P0002': return 'chc.errors.not_found';
    case '22023':
      if (/only a reported entry/i.test(message)) return 'chc.errors.already_verified';
      if (/has achievements/i.test(message)) return 'chc.errors.in_use';
      if (/overlaps/i.test(message)) return 'chc.errors.rate_overlap';
      if (/no rate in force/i.test(message)) return 'chc.errors.no_rate';
      if (/future/i.test(message)) return 'chc.errors.future';
      if (/in your scope|of this district/i.test(message)) return 'chc.errors.place';
      return 'chc.errors.invalid';
    case '23514':
      return /institution link/i.test(message) ? 'chc.errors.link' : 'chc.errors.invalid';
    case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'chc.errors.invalid';
    default: return 'chc.errors.unavailable';
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const AGRI_ERROR_KEYS = [
  'forbidden', 'own_entry', 'stale', 'duplicate', 'not_found', 'already_verified', 'in_use', 'rate_overlap', 'no_rate', 'future', 'place',
  'link', 'invalid', 'unavailable',
] as const;
export function agriErrorParam(value: string | undefined): string | null {
  return (AGRI_ERROR_KEYS as readonly string[]).includes(value ?? '') ? `chc.errors.${value}` : null;
}
