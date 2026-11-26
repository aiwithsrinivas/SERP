import { districtCodeSchema, uuidSchema } from '@serp/auth';
import {
  COMPLETENESS_FILTERS, COMPLIANCE_STATUSES, INSTITUTION_STATUSES, LEGAL_FORMS, MEETING_FREQUENCIES, RECORD_TABS, REGISTRY_TRUST_LEVELS,
  type RecordTab,
} from '@serp/db/institutions';
import { z } from 'zod';

/**
 * Zod schemas of the Institution Registry forms and list filters (server actions validate with these; the database
 * validates again, DATABASE_DESIGN §4.5). Messages are i18n keys (`institutions.validation.*`). Pure: unit-tested in
 * test/institutions-forms.test.ts.
 */
const V = (key: string) => `institutions.validation.${key}`;

/** The date in India today. */
export function todayIST(now: Date = new Date()): string {
  return new Date(now.getTime() + 5.5 * 3_600_000).toISOString().slice(0, 10);
}

const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`))
  && new Date(`${v}T00:00:00Z`).toISOString().slice(0, 10) === v;
const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'))
  .refine((v) => v === null || v <= todayIST(), V('future'));
const optInt = (max: number) => z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v.replace(/[ ,]/g, ''));
  if (!Number.isInteger(n) || n < 0 || n > max) {
    ctx.addIssue({ code: 'custom', message: V('wholeNumber') });
    return z.NEVER;
  }
  return n;
});
const optMoney = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v.replace(/[ ,]/g, ''));
  if (!Number.isFinite(n) || n < 0 || n > 1e14) {
    ctx.addIssue({ code: 'custom', message: V('number') });
    return z.NEVER;
  }
  return Math.round(n * 100) / 100;
});
const optBool = z.enum(['', 'yes', 'no']).optional().transform((v) => (v === 'yes' ? true : v === 'no' ? false : null));
const officialCode = z.string().trim().max(60, V('tooLong')).optional().transform((v) => (v ? v : null))
  .refine((v) => v === null || !/[\u0000-\u001f\u007f]/.test(v), V('invalid'));
const typeCode = z.string().regex(/^[a-z][a-z0-9_]*$/, V('required'));

export type FormFields = Record<string, string | undefined>;

export function formObject(fd: FormData): FormFields {
  const out: FormFields = {};
  for (const [k, v] of fd.entries()) if (typeof v === 'string' && !(k in out)) out[k] = v;
  return out;
}

export const shgDetailsSchema = z.object({
  membersCount: optInt(1000),
  membersAsOf: optDate,
  grade: optText(20),
  meetingFrequency: z.union([z.enum(MEETING_FREQUENCIES), z.literal('')]).optional().transform((v) => (v ? v : null)),
  bankLinked: optBool,
}).superRefine((v, ctx) => {
  if (v.membersCount !== null && !v.membersAsOf) ctx.addIssue({ code: 'custom', path: ['membersAsOf'], message: V('asOfRequired') });
});

export const fpoDetailsSchema = z.object({
  legalForm: z.union([z.enum(LEGAL_FORMS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  shareholdersCount: optInt(1_000_000),
  womenShareholdersCount: optInt(1_000_000),
  shareholdersAsOf: optDate,
  shareCapital: optMoney,
  commodities: optText(600),
  ceoInPlace: optBool,
  turnover: optMoney,
  turnoverFy: z.string().trim().optional().transform((v) => (v ? v : null))
    .refine((v) => v === null || /^\d{4}-\d{2}$/.test(v), V('financialYear')),
}).superRefine((v, ctx) => {
  if ((v.shareholdersCount !== null || v.womenShareholdersCount !== null) && !v.shareholdersAsOf) {
    ctx.addIssue({ code: 'custom', path: ['shareholdersAsOf'], message: V('asOfRequired') });
  }
  if (v.womenShareholdersCount !== null && v.shareholdersCount !== null && v.womenShareholdersCount > v.shareholdersCount) {
    ctx.addIssue({ code: 'custom', path: ['womenShareholdersCount'], message: V('womenMoreThanAll') });
  }
  if (v.turnover !== null && !v.turnoverFy) ctx.addIssue({ code: 'custom', path: ['turnoverFy'], message: V('financialYear') });
});

export const institutionFormSchema = z.object({
  district: districtCodeSchema,
  id: optUuid,
  rowVersion: z.string().trim().optional().transform((v) => (v && /^\d+$/.test(v) ? Number(v) : null)),
  type: typeCode,
  detailsKind: z.enum(['', 'shg', 'fpo']).optional().transform((v) => (v ? v : null)),
  nameEn: reqText(200),
  nameTe: optText(200),
  officialCode,
  formedOn: optDate,
  status: z.enum(INSTITUTION_STATUSES, { error: V('required') }),
  placeLevel: z.enum(['district', 'mandal', 'village']).optional(),
  districtUnitId: optUuid,
  mandalId: optUuid,
  villageId: optUuid,
  parentId: optUuid,
}).passthrough().transform((v, ctx) => {
  const geoUnitId = v.placeLevel === 'district' ? v.districtUnitId : v.villageId ?? v.mandalId;
  if (!geoUnitId) {
    ctx.addIssue({ code: 'custom', path: [v.placeLevel === 'district' ? 'placeLevel' : 'mandalId'], message: V('placeRequired') });
    return z.NEVER;
  }
  let details: Record<string, unknown> | null = null;
  const raw = v as Record<string, unknown>;
  if (v.detailsKind === 'shg') {
    const d = shgDetailsSchema.safeParse(raw);
    if (!d.success) {
      for (const issue of d.error.issues) ctx.addIssue({ code: 'custom', path: issue.path, message: issue.message });
      return z.NEVER;
    }
    details = {
      members_count: d.data.membersCount, members_as_of: d.data.membersAsOf, grade: d.data.grade,
      meeting_frequency: d.data.meetingFrequency, bank_linked: d.data.bankLinked,
    };
  } else if (v.detailsKind === 'fpo') {
    const d = fpoDetailsSchema.safeParse(raw);
    if (!d.success) {
      for (const issue of d.error.issues) ctx.addIssue({ code: 'custom', path: issue.path, message: issue.message });
      return z.NEVER;
    }
    details = {
      legal_form: d.data.legalForm, shareholders_count: d.data.shareholdersCount, women_shareholders_count: d.data.womenShareholdersCount,
      shareholders_as_of: d.data.shareholdersAsOf, share_capital_inr: d.data.shareCapital,
      commodities: (d.data.commodities ?? '').split(',').map((c) => c.trim()).filter(Boolean).slice(0, 20),
      ceo_in_place: d.data.ceoInPlace, turnover_inr: d.data.turnover, turnover_fy: d.data.turnoverFy,
    };
  }
  return {
    district: v.district, id: v.id, rowVersion: v.rowVersion, type: v.type, nameEn: v.nameEn, nameTe: v.nameTe,
    officialCode: v.officialCode, formedOn: v.formedOn, status: v.status, geoUnitId, parentId: v.parentId, details,
  };
});
export type InstitutionForm = z.infer<typeof institutionFormSchema>;

export const registrationFormSchema = z.object({
  district: districtCodeSchema,
  institutionId: uuidSchema,
  id: optUuid,
  rowVersion: z.string().trim().optional().transform((v) => (v && /^\d+$/.test(v) ? Number(v) : null)),
  registrationType: z.string().regex(/^[a-z][a-z0-9_]*$/, V('required')),
  authority: optText(200),
  number: optText(100),
  registeredOn: optDate,
  validUntil: z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date')),
  complianceStatus: z.enum(COMPLIANCE_STATUSES, { error: V('required') }),
  note: optText(500),
  remove: z.enum(['', 'yes']).optional().transform((v) => v === 'yes'),
}).superRefine((v, ctx) => {
  if (v.validUntil && v.registeredOn && v.validUntil < v.registeredOn) ctx.addIssue({ code: 'custom', path: ['validUntil'], message: V('dateOrder') });
  if (v.number && /[\u0000-\u001f\u007f]/.test(v.number)) ctx.addIssue({ code: 'custom', path: ['number'], message: V('invalid') });
});
export type RegistrationForm = z.infer<typeof registrationFormSchema>;

export const verifyFormSchema = z.object({
  district: districtCodeSchema,
  item: z.enum(['institution', 'registration']),
  id: uuidSchema,
  institutionId: uuidSchema,
  action: z.enum(['verify', 'unverify']),
});

// ---------------------------------------------------------------------------------------------
// List filters (from the query string; anything unknown is dropped)
// ---------------------------------------------------------------------------------------------
export interface ListFilters {
  q: string | null;
  mandal: string | null;
  status: string | null;
  completeness: string | null;
  trust: string | null;
  page: number;
}

export const PAGE_SIZE = 50;

export function listFilters(params: Record<string, string | string[] | undefined>): ListFilters {
  const one = (k: string) => {
    const v = params[k];
    return typeof v === 'string' ? v.trim() : null;
  };
  const q = one('q');
  const mandal = one('mandal');
  const status = one('status');
  const completeness = one('completeness');
  const trust = one('trust');
  const page = Number(one('page') ?? '1');
  return {
    q: q ? q.slice(0, 100) : null,
    mandal: mandal && uuidSchema.safeParse(mandal).success ? mandal : null,
    status: status && (INSTITUTION_STATUSES as readonly string[]).includes(status) ? status : null,
    completeness: completeness && (COMPLETENESS_FILTERS as readonly string[]).includes(completeness) ? completeness : null,
    trust: trust && (REGISTRY_TRUST_LEVELS as readonly string[]).includes(trust) ? trust : null,
    page: Number.isInteger(page) && page >= 1 && page <= 10_000 ? page : 1,
  };
}

export function recordTab(value: string | string[] | undefined): RecordTab {
  return typeof value === 'string' && (RECORD_TABS as readonly string[]).includes(value) ? (value as RecordTab) : 'overview';
}

/** First issue per field, as i18n keys. */
export function fieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('institutions.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function institutionErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      if (/own change/i.test(message)) return 'institutions.errors.own_change';
      return 'institutions.errors.forbidden';
    case '40001': return 'institutions.errors.stale';
    case '23505': return /registration/i.test(message) ? 'institutions.errors.duplicate_registration' : 'institutions.errors.duplicate_code';
    case '23514':
      if (/across districts/i.test(message)) return 'institutions.errors.cross_district';
      if (/cannot be/i.test(message)) return 'institutions.errors.parent_not_allowed';
      return 'institutions.errors.invalid';
    case 'P0002': return 'institutions.errors.not_found';
    case '23503': return 'institutions.errors.not_found';
    case '22023':
      if (/parent/i.test(message)) return 'institutions.errors.parent_not_allowed';
      if (/placed at|place/i.test(message)) return 'institutions.errors.place';
      if (/future/i.test(message)) return 'institutions.errors.future';
      if (/already verified|not verified/i.test(message)) return 'institutions.errors.wrong_state';
      return 'institutions.errors.invalid';
    case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'institutions.errors.invalid';
    default: return 'institutions.errors.unavailable';
  }
}

export const INSTITUTION_ERROR_KEYS = [
  'forbidden', 'own_change', 'stale', 'duplicate_code', 'duplicate_registration', 'cross_district', 'parent_not_allowed', 'invalid',
  'not_found', 'place', 'future', 'wrong_state', 'unavailable',
] as const;
export function errorParam(value: string | string[] | undefined): string | null {
  return typeof value === 'string' && (INSTITUTION_ERROR_KEYS as readonly string[]).includes(value) ? `institutions.errors.${value}` : null;
}

/** Where to return after an action: a record page of this district only (no open redirect). */
export function recordPath(district: string, id: string, tab?: RecordTab): string {
  return `/d/${district}/institutions/${id}${tab && tab !== 'overview' ? `?tab=${tab}` : ''}`;
}
