import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { FORM_NAME, FORM_PURPOSES, FORM_SCOPES } from '@serp/db/form-builder';
import { formDefinitionSchema } from '@serp/db/forms';
import { z } from 'zod';

/**
 * Zod schemas of the Forms screens' server actions (form builder; DATABASE_DESIGN §7.4.1). The definition rules are
 * @serp/db/forms (the same as config.form_definition_problem, which decides again). Messages are i18n keys
 * (`formBuilder.validation.*`). Pure: unit-tested in test/form-builder-forms.test.ts.
 */
const PERMISSION = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
const FORM_KEY = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;

const req = (max: number) => z.string({ error: 'formBuilder.validation.required' }).trim()
  .min(1, 'formBuilder.validation.required').max(max, 'formBuilder.validation.tooLong');
const opt = (max: number) => z.string().trim().max(max, 'formBuilder.validation.tooLong').optional().transform((v) => v || null);
const rowVersion = z.string().trim().transform((v, ctx) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n < 1) {
    ctx.addIssue({ code: 'custom', message: 'formBuilder.validation.invalid' });
    return z.NEVER;
  }
  return n;
});
/** A JSON text field (the builder posts the definition as JSON in one hidden input). */
const json = (max: number) => z.string().max(max, 'formBuilder.validation.tooLarge').transform((v, ctx) => {
  try {
    return JSON.parse(v) as unknown;
  } catch {
    ctx.addIssue({ code: 'custom', message: 'formBuilder.validation.invalid' });
    return z.NEVER;
  }
});
const definition = json(262_144).transform((v, ctx) => {
  const r = formDefinitionSchema.safeParse(v);
  if (!r.success) {
    ctx.addIssue({ code: 'custom', message: 'formBuilder.validation.definition' });
    return z.NEVER;
  }
  return r.data;
});

export const newFormSchema = z.object({
  district: districtCodeSchema,
  scope: z.enum(FORM_SCOPES, { error: 'formBuilder.validation.required' }),
  name: z.string().trim().toLowerCase().regex(FORM_NAME, 'formBuilder.validation.name'),
  purpose: z.enum(FORM_PURPOSES, { error: 'formBuilder.validation.required' }),
  titleEn: req(200),
  titleTe: req(200),
  descriptionEn: opt(1000),
  descriptionTe: opt(1000),
  readPermission: z.string().regex(PERMISSION, 'formBuilder.validation.required'),
  submitPermission: z.string().regex(PERMISSION, 'formBuilder.validation.required'),
});
export type NewForm = z.infer<typeof newFormSchema>;

export const headerSchema = z.object({
  district: districtCodeSchema,
  key: z.string().regex(FORM_KEY, 'formBuilder.validation.invalid').max(80),
  rowVersion,
  titleEn: req(200),
  titleTe: req(200),
  descriptionEn: opt(1000),
  descriptionTe: opt(1000),
});

export const draftSchema = z.object({
  district: districtCodeSchema,
  key: z.string().regex(FORM_KEY, 'formBuilder.validation.invalid').max(80),
  versionId: uuidSchema,
  rowVersion,
  definition,
  changeNote: opt(500),
  intent: z.enum(['save', 'publish']).default('save'),
  confirmRemoved: z.string().optional().transform((v) => v === 'yes'),
});
export type DraftForm = z.infer<typeof draftSchema>;

export const versionActionSchema = z.object({
  district: districtCodeSchema,
  key: z.string().regex(FORM_KEY, 'formBuilder.validation.invalid').max(80),
  versionId: uuidSchema,
  rowVersion,
});

export const newVersionSchema = z.object({
  district: districtCodeSchema,
  key: z.string().regex(FORM_KEY, 'formBuilder.validation.invalid').max(80),
  changeNote: opt(500),
});

export const activeSchema = z.object({
  district: districtCodeSchema,
  key: z.string().regex(FORM_KEY, 'formBuilder.validation.invalid').max(80),
  rowVersion,
  active: z.enum(['true', 'false']).transform((v) => v === 'true'),
});

/** Body of POST /d/{district}/forms/check (the builder's "Check with the database"). */
export const checkBodySchema = z.object({
  definition: z.unknown(),
  answers: z.record(z.string(), z.unknown()),
  complete: z.boolean(),
});

/** First issue per field, as i18n keys. */
export function formBuilderFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('formBuilder.') ? issue.message : 'formBuilder.validation.invalid';
  }
  return out;
}

/** FormData as an object (first value per key; files ignored). */
export function formFields(fd: FormData): Record<string, string | undefined> {
  const out: Record<string, string | undefined> = {};
  for (const [k, v] of fd.entries()) if (typeof v === 'string' && !(k in out)) out[k] = v;
  return out;
}
