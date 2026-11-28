import { districtCodeSchema } from '@serp/auth';
import {
  BRANDING_ACCENTS, BRANDING_KEYS, CONTACT_KEYS, DISTRICT_STATUSES, DOMAIN_STATUSES, MAINTENANCE_MODES, MODULE_STATUSES,
} from '@serp/db/platform';
import { z } from 'zod';

/**
 * Platform Control forms (DATABASE_DESIGN §3.5): Zod schemas of the server actions, mirroring the database checks
 * (core.district_profile_problem, portal.platform_*), which decide again. Branding and contact are edited as named fields,
 * never as raw JSON. Messages are i18n keys (`platform.validation.*`, `platform.errors.*`). Pure: unit-tested in
 * test/platform-forms.test.ts.
 */
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 1) {
    ctx.addIssue({ code: 'custom', message: 'platform.validation.invalid' });
    return z.NEVER;
  }
  return n;
});
const reqInt = optInt.refine((v) => v !== null, 'platform.validation.invalid');
const optText = (max: number) =>
  z.string().trim().max(max, 'platform.validation.length').optional().transform((v) => (v ? v : null));
const reason = z.string({ error: 'platform.validation.reason' }).trim().min(3, 'platform.validation.reason').max(500, 'platform.validation.length');
const moduleKey = z.string().regex(/^[a-z][a-z0-9-]*$/, 'platform.validation.invalid').max(60);
const flagKey = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/, 'platform.validation.invalid').max(120);
const PHONE = /^[0-9 +()-]{3,20}$/;
const EMAIL = /^[^@\s]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/;
const HOSTNAME = /^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$/;

export const districtProfileSchema = z.object({
  district: districtCodeSchema,
  rowVersion: reqInt,
  nameEn: z.string({ error: 'platform.validation.nameEn' }).trim().min(2, 'platform.validation.nameEn').max(120, 'platform.validation.length'),
  nameTe: optText(200),
  defaultLocale: z.enum(['te', 'en'], { error: 'platform.validation.invalid' }),
  accent: z.union([z.enum(BRANDING_ACCENTS), z.literal('')], { error: 'platform.validation.invalid' }).optional().transform((v) => v || null),
  tagline_en: optText(160),
  tagline_te: optText(320),
  address_en: optText(300),
  address_te: optText(600),
  phone: optText(20).refine((v) => v === null || PHONE.test(v), 'platform.validation.phone'),
  email: optText(254).refine((v) => v === null || EMAIL.test(v), 'platform.validation.email'),
  hours_en: optText(120),
  hours_te: optText(240),
});
export type DistrictProfileForm = z.infer<typeof districtProfileSchema>;

/** The branding / contact JSON the database expects: every known key, null to remove it. */
export function profileJson(f: DistrictProfileForm): { branding: string; contact: string } {
  const pick = (keys: readonly string[]) =>
    JSON.stringify(Object.fromEntries(keys.map((k) => [k, (f as unknown as Record<string, string | null>)[k] ?? null])));
  return { branding: pick(BRANDING_KEYS), contact: pick(CONTACT_KEYS) };
}

export const districtStatusSchema = z.object({
  district: districtCodeSchema,
  rowVersion: reqInt,
  status: z.enum(DISTRICT_STATUSES, { error: 'platform.validation.status' }),
  reason,
  confirm: z.string().trim().max(64).optional().transform((v) => v || null),
}).superRefine((v, ctx) => {
  if (v.status === 'suspended' && v.confirm !== v.district) {
    ctx.addIssue({ code: 'custom', path: ['confirm'], message: 'platform.validation.confirmDistrict' });
  }
});

export const domainSaveSchema = z.object({
  district: districtCodeSchema,
  hostname: z.string({ error: 'platform.validation.hostname' }).trim().toLowerCase().min(4, 'platform.validation.hostname')
    .max(253, 'platform.validation.hostname').regex(HOSTNAME, 'platform.validation.hostname'),
  rowVersion: optInt,
  primary: z.string().optional().transform((v) => v === 'on' || v === 'true'),
  status: z.enum(DOMAIN_STATUSES, { error: 'platform.validation.invalid' }),
});

export const onboardSchema = z.object({
  district: districtCodeSchema,
  nameTe: optText(200),
  defaultLocale: z.enum(['te', 'en'], { error: 'platform.validation.invalid' }),
  /** Module keys ticked on the form; none ticked = the configured default list. */
  modules: z.array(moduleKey).max(100).default([]),
  useDefaults: z.string().optional().transform((v) => v === 'on' || v === 'true'),
});
export type OnboardForm = z.infer<typeof onboardSchema>;

export const moduleSetSchema = z.object({
  district: districtCodeSchema,
  module: moduleKey,
  status: z.enum(MODULE_STATUSES, { error: 'platform.validation.invalid' }),
  rowVersion: optInt,
  confirm: z.string().trim().max(60).optional().transform((v) => v || null),
}).superRefine((v, ctx) => {
  if (v.status === 'archived' && v.confirm !== v.module) {
    ctx.addIssue({ code: 'custom', path: ['confirm'], message: 'platform.validation.confirmModule' });
  }
});

export const flagSetSchema = z.object({
  district: districtCodeSchema,
  key: flagKey,
  scope: z.enum(['platform', 'district'], { error: 'platform.validation.invalid' }),
  enabled: z.enum(['true', 'false'], { error: 'platform.validation.invalid' }).transform((v) => v === 'true'),
  reason,
  rowVersion: optInt,
});

export const flagResetSchema = z.object({
  district: districtCodeSchema,
  key: flagKey,
  reason,
  rowVersion: reqInt,
});

export const maintenanceSetSchema = z.object({
  district: districtCodeSchema,
  scope: z.enum(['platform', 'district'], { error: 'platform.validation.invalid' }),
  mode: z.enum(MAINTENANCE_MODES, { error: 'platform.validation.invalid' }),
  messageEn: optText(300),
  messageTe: optText(600),
});

export const maintenanceClearSchema = z.object({ district: districtCodeSchema });

/** First value per key; repeated keys (checkbox lists) are collected under `<key>[]`. */
export function formFields(fd: FormData): Record<string, string | string[] | undefined> {
  const out: Record<string, string | string[] | undefined> = {};
  for (const [k, v] of fd.entries()) {
    if (typeof v !== 'string') continue;
    if (k.endsWith('[]')) {
      const name = k.slice(0, -2);
      out[name] = [...((out[name] as string[] | undefined) ?? []), v];
    } else if (!(k in out)) out[k] = v;
  }
  return out;
}

/** First issue per field, as i18n keys. */
export function platformFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('platform.') ? issue.message : 'platform.validation.invalid';
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function platformErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501': return /maintenance|read-only/i.test(message) ? 'platform.errors.maintenance' : 'platform.errors.forbidden';
    case '40001': return 'platform.errors.stale';
    case '23505': return 'platform.errors.hostnameTaken';
    case '23514':
      if (/core module/i.test(message)) return 'platform.errors.coreModule';
      if (/is needed by/i.test(message)) return 'platform.errors.neededBy';
      if (/needs /i.test(message)) return 'platform.errors.needs';
      if (/same in every district|no global row/i.test(message)) return 'platform.errors.flagFixed';
      return 'platform.errors.invalid';
    case 'P0002': return 'platform.errors.notFound';
    case '22023': case '22P02': case '22003':
      if (/type the district code/i.test(message)) return 'platform.validation.confirmDistrict';
      if (/type the module key/i.test(message)) return 'platform.validation.confirmModule';
      if (/already has this status/i.test(message)) return 'platform.errors.sameStatus';
      if (/onboarded/i.test(message)) return 'platform.errors.alreadyOnboarded';
      if (/hostname/i.test(message)) return 'platform.validation.hostname';
      return 'platform.errors.invalid';
    default: return 'platform.errors.unavailable';
  }
}

/** The module named in a dependency refusal ("modules: a needs b, ..."; "modules: a is needed by b, ..."), for the message. */
export function dependencyOf(message: string): string | null {
  const m = /(?:needs|is needed by) ([a-z][a-z0-9-]*)/.exec(message);
  return m ? m[1]! : null;
}
