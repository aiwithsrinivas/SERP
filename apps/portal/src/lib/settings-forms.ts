import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { DELEGATION_EFFECTS, DELEGATION_SCOPES, SETTING_SCOPES, type SettingDefinition, type SettingValue } from '@serp/db/settings';
import { z } from 'zod';

/**
 * The typed settings editor and the Settings / Designations / Delegation forms (DATABASE_DESIGN §7.1-§7.3). The editor's
 * rules come from the setting's definition (config.setting_definitions), never from a key list in code, and mirror the
 * database check core.setting_value_problem, which decides again. Messages are i18n keys (`settings.validation.*`,
 * `settings.errors.*`). Pure: unit-tested in test/settings-forms.test.ts.
 */
export type SettingInputError = 'required' | 'type' | 'range' | 'length' | 'format' | 'allowed' | 'not_editable';
export type SettingInput = { ok: true; value: SettingValue } | { ok: false; error: SettingInputError };

const HTTPS = /^https:\/\/[A-Za-z0-9.-]+(:[0-9]{1,5})?(\/\S*)?$/;
const PHONE = /^[0-9 +()-]{3,20}$/;
const INTEGER = /^-?\d+$/;
const NUMBER = /^-?\d+(\.\d+)?$/;

function allowed(def: SettingDefinition, value: SettingValue): boolean {
  return !def.allowed_values || def.allowed_values.some((a) => a === value);
}

/** Text from the form → the JSON value to store, or the first rule it breaks. Empty means "not set" where allowed. */
export function parseSettingInput(def: SettingDefinition, raw: string | null | undefined): SettingInput {
  if (def.value_type === 'json') return { ok: false, error: 'not_editable' };
  const text = (raw ?? '').trim();
  if (text === '') return def.nullable ? { ok: true, value: null } : { ok: false, error: 'required' };

  let value: SettingValue;
  switch (def.value_type) {
    case 'boolean':
      if (text !== 'true' && text !== 'false') return { ok: false, error: 'type' };
      value = text === 'true';
      break;
    case 'integer':
    case 'number': {
      if (!(def.value_type === 'integer' ? INTEGER : NUMBER).test(text)) return { ok: false, error: 'type' };
      const n = Number(text);
      if (!Number.isFinite(n)) return { ok: false, error: 'type' };
      if ((def.min_value !== null && n < def.min_value) || (def.max_value !== null && n > def.max_value)) return { ok: false, error: 'range' };
      value = n;
      break;
    }
    default: {
      if (def.max_length !== null && text.length > def.max_length) return { ok: false, error: 'length' };
      if (def.value_type === 'url' && !HTTPS.test(text)) return { ok: false, error: 'format' };
      if (def.value_type === 'phone' && !PHONE.test(text)) return { ok: false, error: 'format' };
      value = text;
    }
  }
  if (!allowed(def, value)) return { ok: false, error: 'allowed' };
  return { ok: true, value };
}

/** The stored value as the editor's starting text (null → empty). */
export function settingInputText(value: SettingValue): string {
  if (value === null) return '';
  if (typeof value === 'string') return value;
  if (typeof value === 'number' || typeof value === 'boolean') return String(value);
  return JSON.stringify(value);
}

const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 1) {
    ctx.addIssue({ code: 'custom', message: 'settings.validation.invalid' });
    return z.NEVER;
  }
  return n;
});
const settingKey = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/, 'settings.validation.invalid');

export const settingSaveSchema = z.object({
  district: districtCodeSchema,
  key: settingKey,
  scope: z.enum(SETTING_SCOPES),
  value: z.string().max(2000, 'settings.validation.length').optional(),
  rowVersion: optInt,
});
export type SettingSaveForm = z.infer<typeof settingSaveSchema>;

export const settingResetSchema = z.object({
  district: districtCodeSchema,
  key: settingKey,
  rowVersion: optInt.refine((v) => v !== null, 'settings.validation.invalid'),
});

export const designationConfirmSchema = z.object({
  district: districtCodeSchema,
  code: z.string().regex(/^[a-z][a-z0-9_]*$/, 'settings.validation.invalid').max(60),
  roleKey: z.union([z.string().regex(/^[a-z][a-z0-9_]*$/), z.literal('')]).optional().transform((v) => v || null),
  rowVersion: optInt.refine((v) => v !== null, 'settings.validation.invalid'),
});

const reason = z.string({ error: 'settings.validation.reason' }).trim().min(3, 'settings.validation.reason').max(500, 'settings.validation.length');

/** Change a row (id + version: effect and reason) or add one (capability, role, scope, effect, reason). */
export const delegationSaveSchema = z.object({
  district: districtCodeSchema,
  id: z.union([uuidSchema, z.literal('')]).optional().transform((v) => v || null),
  rowVersion: optInt,
  capability: z.string().regex(/^[a-z][a-z0-9_.:-]*$/, 'settings.validation.capability').max(120).optional().or(z.literal('')).transform((v) => v || null),
  roleId: z.union([uuidSchema, z.literal('')]).optional().transform((v) => v || null),
  scope: z.enum(DELEGATION_SCOPES).optional().or(z.literal('')).transform((v) => v || null),
  effect: z.enum(DELEGATION_EFFECTS, { error: 'settings.validation.effect' }),
  reason,
}).superRefine((v, ctx) => {
  if (v.id) {
    if (v.rowVersion === null) ctx.addIssue({ code: 'custom', path: ['rowVersion'], message: 'settings.validation.invalid' });
    return;
  }
  if (!v.capability) ctx.addIssue({ code: 'custom', path: ['capability'], message: 'settings.validation.capability' });
  if (!v.roleId) ctx.addIssue({ code: 'custom', path: ['roleId'], message: 'settings.validation.role' });
  if (!v.scope) ctx.addIssue({ code: 'custom', path: ['scope'], message: 'settings.validation.scope' });
});
export type DelegationSaveForm = z.infer<typeof delegationSaveSchema>;

export const delegationRemoveSchema = z.object({
  district: districtCodeSchema,
  id: uuidSchema,
  rowVersion: optInt.refine((v) => v !== null, 'settings.validation.invalid'),
  reason,
});

/** First issue per field, as i18n keys. */
export function settingsFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('settings.') ? issue.message : 'settings.validation.invalid';
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function settingsErrorKey(code: string | undefined, message = ''): string {
  switch (code) {
    case '42501':
      if (/platform-wide/i.test(message)) return 'settings.errors.platform_only';
      if (/not changed in the portal/i.test(message)) return 'settings.errors.not_editable';
      return 'settings.errors.forbidden';
    case '40001': return 'settings.errors.stale';
    case '23505': return 'settings.errors.conflict';
    case 'P0002': return 'settings.errors.not_found';
    case '22023': case '23514': case '22P02': case '22003':
      return 'settings.errors.invalid';
    default: return 'settings.errors.unavailable';
  }
}

/** Formats `formObject` input from FormData (first value per key; files ignored). */
export function formFields(fd: FormData): Record<string, string | undefined> {
  const out: Record<string, string | undefined> = {};
  for (const [k, v] of fd.entries()) if (typeof v === 'string' && !(k in out)) out[k] = v;
  return out;
}
