import { districtCodeSchema, uuidSchema } from '@serp/auth';
import {
  ABOUT_PAGE_SLUGS, FIGURE_UNITS, OFFICE_KINDS, PAGE_KINDS, PERSON_KINDS, POLICY_PAGE_SLUGS, POST_KINDS, PUBLIC_FIGURE_INDICATORS,
  SCHEME_CATEGORIES, WEBSITE_ITEM_TYPES, WORKFLOW_ACTIONS,
} from '@serp/db/website';
import { z } from 'zod';

/**
 * Zod schemas of the Website Manager forms (server actions validate with these; the database validates again,
 * DATABASE_DESIGN §10.2). Messages are i18n keys (`website.validation.*`). Pure: unit-tested in test/website-forms.test.ts.
 */
const V = (key: string) => `website.validation.${key}`;

export type FormFields = Record<string, string | undefined>;

/** FormData → plain object of trimmed-later strings (files and repeated keys are ignored). */
export function formObject(fd: FormData): FormFields {
  const out: FormFields = {};
  for (const [k, v] of fd.entries()) if (typeof v === 'string' && !(k in out)) out[k] = v;
  return out;
}

/** The date in India today (closing dates and as-of dates are calendar dates in IST). */
export function todayIST(now: Date = new Date()): string {
  return new Date(now.getTime() + 5.5 * 3_600_000).toISOString().slice(0, 10);
}

const optText = (max: number) =>
  z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) =>
  z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) {
    ctx.addIssue({ code: 'custom', message: V('invalid') });
    return z.NEVER;
  }
  return n;
});
const sortOrder = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return 100;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0 || n > 9999) {
    ctx.addIssue({ code: 'custom', message: V('number') });
    return z.NEVER;
  }
  return n;
});
const optPhone = z.string().trim().optional().transform((v) => (v ? v : null))
  .refine((v) => v === null || /^[0-9 +()-]{3,20}$/.test(v), V('phone'));
const optEmail = z.string().trim().optional().transform((v) => (v ? v.toLowerCase() : null))
  .refine((v) => v === null || (v.length <= 254 && z.email().safeParse(v).success), V('email'));
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'));
const reqDate = z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date'));
/** `<input type="datetime-local">` value, read as India time. */
const optDateTime = z.string().trim().optional().transform((v) => (v ? v : null))
  .refine((v) => v === null || /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(v), V('date'))
  .transform((v) => (v ? `${v}:00+05:30` : null));
const intent = z.enum(['draft', 'submit']).optional().transform((v) => v === 'submit');

const base = {
  district: districtCodeSchema,
  id: optUuid,
  rowVersion: optInt,
  sortOrder,
  intent,
};

export const officeFormSchema = z.object({
  ...base,
  kind: z.enum(OFFICE_KINDS, { error: V('required') }),
  geoUnitId: optUuid,
  nameEn: reqText(200),
  nameTe: optText(200),
  addressEn: optText(500),
  addressTe: optText(500),
  phone: optPhone,
  email: optEmail,
  hoursEn: optText(200),
  hoursTe: optText(200),
  servicesEn: optText(1000),
  servicesTe: optText(1000),
}).superRefine((v, ctx) => {
  if (v.kind === 'mandal' && !v.geoUnitId) ctx.addIssue({ code: 'custom', path: ['geoUnitId'], message: V('mandalRequired') });
}).transform((v) => ({ ...v, geoUnitId: v.kind === 'drda' ? null : v.geoUnitId }));
export type OfficeForm = z.infer<typeof officeFormSchema>;

export const personFormSchema = z.object({
  ...base,
  kind: z.enum(PERSON_KINDS, { error: V('required') }),
  designationEn: reqText(200),
  designationTe: optText(200),
  nameEn: optText(200),
  nameTe: optText(200),
  organisationEn: optText(200),
  organisationTe: optText(200),
  officePhone: optPhone,
});
export type PersonForm = z.infer<typeof personFormSchema>;

export const postFormSchema = z.object({
  ...base,
  kind: z.enum(POST_KINDS, { error: V('required') }),
  geoUnitId: optUuid,
  titleEn: reqText(300),
  titleTe: optText(300),
  summaryEn: optText(600),
  summaryTe: optText(600),
  bodyEn: optText(20000),
  bodyTe: optText(20000),
  issuedOn: optDate,
  lastDate: optDate,
  eventStartsAt: optDateTime,
  eventEndsAt: optDateTime,
  placeEn: optText(200),
  placeTe: optText(200),
  referenceNo: optText(120),
  consentOn: optDate,
}).superRefine((v, ctx) => {
  if (v.lastDate && v.issuedOn && v.lastDate < v.issuedOn) ctx.addIssue({ code: 'custom', path: ['lastDate'], message: V('dateOrder') });
  if (v.eventStartsAt && v.eventEndsAt && Date.parse(v.eventEndsAt) < Date.parse(v.eventStartsAt)) {
    ctx.addIssue({ code: 'custom', path: ['eventEndsAt'], message: V('dateOrder') });
  }
  if (v.kind === 'story') {
    if (v.consentOn && v.consentOn > todayIST()) ctx.addIssue({ code: 'custom', path: ['consentOn'], message: V('future') });
    if (v.intent && !v.consentOn) ctx.addIssue({ code: 'custom', path: ['consentOn'], message: V('consentRequired') });
  }
}).transform((v) => ({
  ...v,
  lastDate: v.kind === 'announcement' || v.kind === 'tender' ? v.lastDate : null,
  eventStartsAt: v.kind === 'event' ? v.eventStartsAt : null,
  eventEndsAt: v.kind === 'event' ? v.eventEndsAt : null,
  placeEn: v.kind === 'event' ? v.placeEn : null,
  placeTe: v.kind === 'event' ? v.placeTe : null,
  consentOn: v.kind === 'story' ? v.consentOn : null,
}));
export type PostForm = z.infer<typeof postFormSchema>;

const SLUG = /^[a-z0-9]+(-[a-z0-9]+)*$/;

export const pageFormSchema = z.object({
  ...base,
  kind: z.enum(PAGE_KINDS, { error: V('required') }),
  slot: z.string().trim().optional(),
  slug: z.string().trim().toLowerCase().optional(),
  category: z.union([z.enum(SCHEME_CATEGORIES), z.literal('')]).optional().transform((v) => (v ? v : null)),
  titleEn: optText(200),
  summaryEn: optText(500),
  bodyEn: optText(50000),
  titleTe: optText(200),
  summaryTe: optText(500),
  bodyTe: optText(50000),
}).superRefine((v, ctx) => {
  if (v.kind === 'page' && !(ABOUT_PAGE_SLUGS as readonly string[]).includes(v.slot ?? '')) {
    ctx.addIssue({ code: 'custom', path: ['slot'], message: V('required') });
  }
  if (v.kind === 'policy' && !(POLICY_PAGE_SLUGS as readonly string[]).includes(v.slot ?? '')) {
    ctx.addIssue({ code: 'custom', path: ['slot'], message: V('required') });
  }
  if (v.kind === 'scheme' && (!v.slug || !SLUG.test(v.slug) || v.slug.length > 80)) {
    ctx.addIssue({ code: 'custom', path: ['slug'], message: V('slug') });
  }
  if (!v.titleEn && !v.titleTe) ctx.addIssue({ code: 'custom', path: ['titleEn'], message: V('titleRequired') });
  if (!v.titleEn && (v.summaryEn || v.bodyEn)) ctx.addIssue({ code: 'custom', path: ['titleEn'], message: V('titleForText') });
  if (!v.titleTe && (v.summaryTe || v.bodyTe)) ctx.addIssue({ code: 'custom', path: ['titleTe'], message: V('titleForText') });
}).transform((v) => ({
  ...v,
  slug: v.kind === 'scheme' ? (v.slug ?? '') : (v.slot ?? ''),
  category: v.kind === 'scheme' ? v.category : null,
}));
export type PageForm = z.infer<typeof pageFormSchema>;

/** Where to return after an action: a path inside this district's Website section only (no open redirect). */
export function safeWebsitePath(district: string, value: string | undefined): string {
  const root = `/d/${district}/website`;
  if (!value || !/^\/d\/[a-z0-9-]+\/website(\/[a-z0-9/-]*)?$/.test(value) || !value.startsWith(root)) return root;
  return value;
}

export const transitionFormSchema = z.object({
  district: districtCodeSchema,
  itemType: z.enum(WEBSITE_ITEM_TYPES),
  id: uuidSchema,
  action: z.enum(WORKFLOW_ACTIONS),
  note: optText(500),
  back: z.string().optional(),
}).superRefine((v, ctx) => {
  if ((v.action === 'send_back' || v.action === 'withdraw') && !v.note) {
    ctx.addIssue({ code: 'custom', path: ['note'], message: V('required') });
  }
});
export type TransitionForm = z.infer<typeof transitionFormSchema>;

export const figureFormSchema = z.object({
  district: districtCodeSchema,
  indicatorCode: z.enum(PUBLIC_FIGURE_INDICATORS, { error: V('required') }),
  value: z.string({ error: V('required') }).trim().min(1, V('required')).transform((v, ctx) => {
    const n = Number(v.replace(/,/g, ''));
    if (!Number.isFinite(n)) {
      ctx.addIssue({ code: 'custom', message: V('number') });
      return z.NEVER;
    }
    return n;
  }),
  unit: z.enum(FIGURE_UNITS, { error: V('required') }),
  asOf: reqDate,
  periodLabel: optText(80),
  sourceNoteEn: reqText(500),
  sourceNoteTe: optText(500),
}).superRefine((v, ctx) => {
  if (v.value < 0) ctx.addIssue({ code: 'custom', path: ['value'], message: V('negative') });
  if (v.unit === 'count' && !Number.isInteger(v.value)) ctx.addIssue({ code: 'custom', path: ['value'], message: V('wholeNumber') });
  if (v.unit === 'percent' && v.value > 100) ctx.addIssue({ code: 'custom', path: ['value'], message: V('percent') });
  if (v.asOf > todayIST()) ctx.addIssue({ code: 'custom', path: ['asOf'], message: V('future') });
});
export type FigureForm = z.infer<typeof figureFormSchema>;

export const withdrawFigureSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  reason: reqText(500),
});

export const siteNameSchema = z.object({
  district: districtCodeSchema,
  nameTe: optText(120).refine((v) => v === null || /[ఀ-౿]/.test(v), V('telugu')),
});

export const SITE_SETTING_KEYS = ['public_site.helpline', 'public_site.grievance_url'] as const;
export const siteSettingSchema = z.object({
  district: districtCodeSchema,
  key: z.enum(SITE_SETTING_KEYS),
  value: optText(300),
}).superRefine((v, ctx) => {
  if (v.key === 'public_site.helpline' && v.value && !/^[0-9 +()-]{3,20}$/.test(v.value)) {
    ctx.addIssue({ code: 'custom', path: ['value'], message: V('phone') });
  }
  if (v.key === 'public_site.grievance_url' && v.value && !/^https:\/\/[A-Za-z0-9.-]+(:[0-9]{1,5})?(\/\S*)?$/.test(v.value)) {
    ctx.addIssue({ code: 'custom', path: ['value'], message: V('https') });
  }
});

/** First issue per field, as i18n keys. */
export function fieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('website.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function websiteErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501': return 'website.errors.forbidden';
    case '40001': return 'website.errors.stale';
    case '23505': return 'website.errors.conflict';
    case 'P0002': return 'website.errors.not_found';
    case '22023':
      if (/producer/i.test(message)) return 'website.errors.producer';
      if (/consent/i.test(message)) return 'website.errors.consent';
      if (/cannot be moved|already withdrawn/i.test(message)) return 'website.errors.wrong_status';
      return 'website.errors.invalid';
    case '23514': case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'website.errors.invalid';
    default: return 'website.errors.unavailable';
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const WEBSITE_ERROR_KEYS = ['forbidden', 'stale', 'conflict', 'invalid', 'not_found', 'wrong_status', 'consent', 'unavailable', 'producer'] as const;
export function errorParam(value: string | undefined): string | null {
  return (WEBSITE_ERROR_KEYS as readonly string[]).includes(value ?? '') ? `website.errors.${value}` : null;
}

export { indicatorKey } from './website-view';
