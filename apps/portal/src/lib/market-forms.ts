import { districtCodeSchema, uuidSchema } from '@serp/auth';
import {
  BUYER_TYPES, ENQUIRY_CHANNELS, LATER_STAGES, LOT_KINDS, LOT_STAGES, LOT_STEPS, QTY_PERIODS,
} from '@serp/db/market';
import { z } from 'zod';
import { todayIST } from './website-forms';

/**
 * Zod schemas of the buyer-hub forms (server actions validate with these; the database validates again, DATABASE_DESIGN
 * §14.6.1). Messages are i18n keys (`market.validation.*`). Pure: unit-tested in test/market-forms.test.ts.
 */
const V = (key: string) => `market.validation.${key}`;

export type FormFields = Record<string, string | string[]>;

/** Form data as an object: the first value of each field, except list fields (checkbox groups), which keep every value. */
export function marketFormObject(fd: FormData, lists: readonly string[] = []): FormFields {
  const out: FormFields = {};
  for (const [k, v] of fd.entries()) {
    if (typeof v !== 'string') continue;
    if (lists.includes(k)) out[k] = [...((out[k] as string[] | undefined) ?? []), v];
    else if (!(k in out)) out[k] = v;
  }
  return out;
}

const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const reqUuid = z.string({ error: V('required') }).trim().min(1, V('required')).pipe(uuidSchema);
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'));
const reqDate = z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date'));
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return n;
});
/** Tonnes typed by staff: commas and spaces are accepted ("1,250.5"); at most two decimals; more than zero. */
const tonnes = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const clean = v.replace(/[,\s]/g, '');
  const n = Number(clean);
  if (!Number.isFinite(n) || !/^\d*(\.\d{0,2})?$/.test(clean)) { ctx.addIssue({ code: 'custom', message: V('tonnes') }); return z.NEVER; }
  if (n <= 0) { ctx.addIssue({ code: 'custom', message: V('positive') }); return z.NEVER; }
  if (n > 9_999_999_999) { ctx.addIssue({ code: 'custom', message: V('tooLarge') }); return z.NEVER; }
  return n;
});
const phone = z.string().trim().optional().transform((v) => (v ? v : null))
  .refine((v) => v === null || /^\+?[0-9][0-9 -]{5,19}$/.test(v), V('phone'));
const email = z.string().trim().optional().transform((v) => (v ? v.toLowerCase() : null))
  .refine((v) => v === null || (v.length <= 200 && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v)), V('email'));
const yes = z.string().optional().transform((v) => v === 'on' || v === 'true' || v === 'yes');

const base = { district: districtCodeSchema, id: optUuid, rowVersion: optInt };

// ---------------------------------------------------------------------------------------------
// Commodities (platform register)
// ---------------------------------------------------------------------------------------------
export const commodityFormSchema = z.object({
  district: districtCodeSchema,
  id: optUuid,
  rowVersion: optInt,
  code: z.string().trim().optional().transform((v) => (v ? v : null)),
  kind: z.union([z.enum(LOT_KINDS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  nameEn: reqText(120),
  nameTe: optText(120),
  sourceNote: optText(300),
  sortOrder: optInt.refine((v) => v === null || v <= 10_000, V('tooLarge')),
  active: yes,
}).superRefine((v, ctx) => {
  if (!v.id) {
    if (!v.code || !/^[a-z][a-z0-9_]{1,39}$/.test(v.code)) ctx.addIssue({ code: 'custom', path: ['code'], message: V('code') });
    if (!v.kind) ctx.addIssue({ code: 'custom', path: ['kind'], message: V('required') });
  }
});
export type CommodityForm = z.infer<typeof commodityFormSchema>;

// ---------------------------------------------------------------------------------------------
// Lots
// ---------------------------------------------------------------------------------------------
const months = z.union([z.string(), z.array(z.string())]).optional().transform((v, ctx) => {
  const list = (Array.isArray(v) ? v : v ? [v] : []).map((s) => Number(s));
  if (list.length === 0) { ctx.addIssue({ code: 'custom', message: V('months') }); return z.NEVER; }
  if (list.some((n) => !Number.isInteger(n) || n < 1 || n > 12)) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return [...new Set(list)].sort((a, b) => a - b);
});
/** One certification per line, as written on the certificate (up to 10, each up to 80 characters). */
const certifications = z.string().optional().transform((v, ctx) => {
  const list = [...new Set((v ?? '').split(/\r?\n/).map((s) => s.trim()).filter(Boolean))];
  if (list.length > 10 || list.some((s) => s.length > 80)) { ctx.addIssue({ code: 'custom', message: V('certifications') }); return z.NEVER; }
  return list;
});

export const lotFormSchema = z.object({
  ...base,
  kind: z.enum(LOT_KINDS, { error: V('required') }),
  commodityId: reqUuid,
  mandalId: optUuid,
  villageId: optUuid,
  variety: optText(120),
  stage: z.union([z.enum(LOT_STAGES), z.literal('')]).optional().transform((v) => (v ? v : null)),
  qtyLow: tonnes,
  qtyHigh: tonnes,
  qty: tonnes,
  qtyPer: z.union([z.enum(QTY_PERIODS), z.literal('')]).optional().transform((v) => (v ? v : null)),
  capacityText: optText(300),
  months,
  seasonYear: z.string({ error: V('required') }).trim().refine((v) => /^\d{4}$/.test(v) && Number(v) >= 2020 && Number(v) <= 2100, V('year'))
    .transform(Number),
  grade: optText(120),
  certifications,
  packing: optText(200),
  linkPage: z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || /^[a-z0-9-]{1,40}$/.test(v), V('pageKey')),
  notes: optText(2000),
}).superRefine((v, ctx) => {
  if (!v.mandalId && !v.villageId) ctx.addIssue({ code: 'custom', path: ['mandalId'], message: V('placeRequired') });
  if (v.kind === 'service') {
    if (!v.capacityText) ctx.addIssue({ code: 'custom', path: ['capacityText'], message: V('capacityRequired') });
    return;
  }
  if (!v.stage) { ctx.addIssue({ code: 'custom', path: ['stage'], message: V('required') }); return; }
  if (v.stage === 'expected') {
    if (v.qtyLow === null) ctx.addIssue({ code: 'custom', path: ['qtyLow'], message: V('rangeRequired') });
    if (v.qtyHigh === null) ctx.addIssue({ code: 'custom', path: ['qtyHigh'], message: V('rangeRequired') });
    if (v.qtyLow !== null && v.qtyHigh !== null && v.qtyLow > v.qtyHigh) ctx.addIssue({ code: 'custom', path: ['qtyHigh'], message: V('rangeOrder') });
  } else if (v.qty === null) {
    ctx.addIssue({ code: 'custom', path: ['qty'], message: V('stockRequired') });
  }
}).transform((v) => ({
  ...v,
  geoUnitId: (v.villageId ?? v.mandalId) as string,
  // The quantity rule: a range for an expected harvest, exact tonnes for stock in hand, a capacity for a service.
  stage: v.kind === 'service' ? null : v.stage,
  qtyLow: v.kind !== 'service' && v.stage === 'expected' ? v.qtyLow : null,
  qtyHigh: v.kind !== 'service' && v.stage === 'expected' ? v.qtyHigh : null,
  qty: v.kind !== 'service' && v.stage === 'stock' ? v.qty : null,
  capacityText: v.kind === 'service' ? v.capacityText : null,
}));
export type LotForm = z.infer<typeof lotFormSchema>;

export const lotStepSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  step: z.enum(LOT_STEPS),
  note: optText(500),
}).superRefine((v, ctx) => {
  if (v.step === 'withdraw' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('reasonRequired') });
});

export const reasonSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  reason: reqText(500),
  back: z.string().optional(),
});

export const producerFormSchema = z.object({
  district: districtCodeSchema,
  lotId: uuidSchema,
  institutionId: z.string({ error: V('producerRequired') }).trim().min(1, V('producerRequired')).pipe(uuidSchema),
  shareT: tonnes,
  note: optText(500),
});
export type ProducerForm = z.infer<typeof producerFormSchema>;

// ---------------------------------------------------------------------------------------------
// Buyers and enquiries
// ---------------------------------------------------------------------------------------------
export const buyerFormSchema = z.object({
  ...base,
  name: reqText(200),
  buyerType: z.enum(BUYER_TYPES, { error: V('required') }),
  place: optText(200),
  contactPhone: phone,
  contactEmail: email,
  website: z.string().trim().optional().transform((v) => (v ? v : null))
    .refine((v) => v === null || (v.length <= 300 && /^https:\/\/[^\s]+$/.test(v)), V('website')),
  notes: optText(2000),
  active: yes,
});
export type BuyerForm = z.infer<typeof buyerFormSchema>;

export const enquiryFormSchema = z.object({
  ...base,
  lotId: optUuid,
  commodityId: optUuid,
  buyerId: optUuid,
  organisation: reqText(200),
  buyerType: z.enum(BUYER_TYPES, { error: V('required') }),
  contactName: optText(120),
  contactPhone: phone,
  contactEmail: email,
  channel: z.enum(ENQUIRY_CHANNELS, { error: V('required') }),
  receivedOn: reqDate.refine((v) => v <= todayIST(), V('future')),
  quantityT: tonnes,
  deliveryPlace: optText(200),
  preferredFrom: optDate,
  preferredTo: optDate,
  qualityRequirements: optText(1000),
  consent: yes,
  notes: optText(2000),
}).superRefine((v, ctx) => {
  if (!v.lotId && !v.commodityId) ctx.addIssue({ code: 'custom', path: ['commodityId'], message: V('lotOrCommodity') });
  if (!v.id) {
    if (!v.contactPhone && !v.contactEmail) ctx.addIssue({ code: 'custom', path: ['contactPhone'], message: V('contactRequired') });
    if (!v.consent) ctx.addIssue({ code: 'custom', path: ['consent'], message: V('consentRequired') });
  }
  if (v.preferredFrom && v.preferredTo && v.preferredTo < v.preferredFrom) {
    ctx.addIssue({ code: 'custom', path: ['preferredTo'], message: V('dateOrder') });
  }
});
export type EnquiryForm = z.infer<typeof enquiryFormSchema>;

export const noteStepSchema = z.object({ district: districtCodeSchema, id: uuidSchema, note: optText(500) });

export const stageStepSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  stage: z.enum(LATER_STAGES),
  note: optText(500),
}).superRefine((v, ctx) => {
  if (v.stage === 'closed' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('reasonRequired') });
});

export const matchFormSchema = z.object({
  district: districtCodeSchema,
  enquiryId: uuidSchema,
  institutionId: z.string({ error: V('producerRequired') }).trim().min(1, V('producerRequired')).pipe(uuidSchema),
  lotId: optUuid,
  qtyT: tonnes,
  note: optText(500),
});
export type MatchForm = z.infer<typeof matchFormSchema>;

export const revealSchema = z.object({ district: districtCodeSchema, kind: z.enum(['enquiry', 'buyer']), id: uuidSchema });

// ---------------------------------------------------------------------------------------------
// Errors and return paths
// ---------------------------------------------------------------------------------------------
/** First issue per field, as i18n keys. */
export function marketFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('market.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function marketErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      if (/check a lot you entered/i.test(message)) return 'market.errors.own_entry';
      if (/checked a lot cannot also publish/i.test(message)) return 'market.errors.own_check';
      return 'market.errors.forbidden';
    case '40001': return 'market.errors.stale';
    case '23505': return 'market.errors.duplicate';
    case 'P0002': return 'market.errors.not_found';
    case '22023':
      if (/withdraw a published lot/i.test(message)) return 'market.errors.published';
      if (/checked before it is published/i.test(message)) return 'market.errors.unchecked';
      if (/already checked/i.test(message)) return 'market.errors.already_checked';
      if (/call the buyer back/i.test(message)) return 'market.errors.buyer_unchecked';
      if (/at least one/i.test(message)) return 'market.errors.no_match';
      if (/after the introduction|before the introduction/i.test(message)) return 'market.errors.introduced';
      if (/future/i.test(message)) return 'market.errors.future';
      if (/in your scope|of this district/i.test(message)) return 'market.errors.place';
      if (/cannot go from|already at this stage/i.test(message)) return 'market.errors.stage';
      return 'market.errors.invalid';
    case '23514':
      return /institution link/i.test(message) ? 'market.errors.link' : 'market.errors.invalid';
    case '23502': case '22P02': case '22007': case '22008': case '22003':
      return 'market.errors.invalid';
    default: return 'market.errors.unavailable';
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const MARKET_ERROR_KEYS = [
  'forbidden', 'own_entry', 'own_check', 'stale', 'duplicate', 'not_found', 'published', 'unchecked', 'already_checked', 'buyer_unchecked',
  'no_match', 'introduced', 'future', 'place', 'stage', 'link', 'invalid', 'unavailable',
] as const;
export function marketErrorParam(value: string | undefined): string | null {
  return (MARKET_ERROR_KEYS as readonly string[]).includes(value ?? '') ? `market.errors.${value}` : null;
}

/** Outcomes a page may confirm from `?done=`. */
export const MARKET_DONE_KEYS = [
  'check', 'uncheck', 'publish', 'withdraw', 'removed', 'producer', 'producer_removed', 'buyer_checked', 'matched', 'match_removed',
  'introduced', 'stage',
] as const;
export function marketDoneParam(value: string | undefined): string | null {
  return (MARKET_DONE_KEYS as readonly string[]).includes(value ?? '') ? `market.done.${value}` : null;
}

/** Where to return after a step: a path inside this district's market section only (no open redirect). */
export function safeMarketPath(district: string, value: string | undefined): string {
  const root = `/d/${district}/market`;
  if (!value || !/^\/d\/[a-z0-9-]+\/market(\/[a-z0-9/-]*)?$/.test(value) || !value.startsWith(root)) return root;
  return value;
}
