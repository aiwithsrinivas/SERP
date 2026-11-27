import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { monthBounds, SUBJECT_TYPES, VISIT_PURPOSES } from '@serp/db/field';
import { z } from 'zod';
import { formObject, todayIST } from './website-forms';

/**
 * Zod schemas of the field forms (server actions validate with these; answers are checked with @serp/db/forms and the
 * database validates everything again, DATABASE_DESIGN §8.2). Messages are i18n keys (`field.validation.*`,
 * `forms.errors.*`). Pure: unit-tested in test/field.test.ts.
 */
export { formObject, todayIST };

const V = (key: string) => `field.validation.${key}`;
const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const reqUuid = z.string({ error: V('required') }).trim().min(1, V('required')).pipe(uuidSchema);
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return n;
});
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));

/** Subject: kind + id; `institutionId` comes from the institution picker, `subjectId` from the cluster / centre / unit picker. */
const subjectFields = {
  subjectType: z.union([z.enum(SUBJECT_TYPES), z.literal('')]).optional().transform((v) => (v ? v : null)),
  subjectId: optUuid,
  institutionId: optUuid,
  /** The place: a village, else a mandal, else the whole district (the district unit id, sent by the page). */
  mandalId: optUuid,
  villageId: optUuid,
  districtUnitId: reqUuid,
};

type SubjectInput = { subjectType: (typeof SUBJECT_TYPES)[number] | null; subjectId: string | null; institutionId: string | null;
  mandalId: string | null; villageId: string | null; districtUnitId: string };

function resolvePlace<T extends SubjectInput>(v: T, ctx: z.RefinementCtx) {
  const subjectId = v.subjectType === 'institution' ? v.institutionId : v.subjectId;
  if (v.subjectType && !subjectId) ctx.addIssue({ code: 'custom', path: [v.subjectType === 'institution' ? 'institutionId' : 'subjectId'], message: V('required') });
  return { ...v, subjectId: v.subjectType ? subjectId : null, geoUnitId: v.villageId ?? v.mandalId ?? v.districtUnitId };
}

export const visitFormSchema = z.object({
  district: districtCodeSchema,
  id: optUuid,
  rowVersion: optInt,
  visitedOn: z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date')).refine((d) => d <= todayIST(), V('future')),
  purpose: z.enum(VISIT_PURPOSES, { error: V('required') }),
  notes: optText(2000),
  taskId: optUuid,
  clientUuid: optUuid,
  ...subjectFields,
}).transform((v, ctx) => ({
  ...resolvePlace(v, ctx), locationConsent: false, locationPrecision: 'none' as const, latitude: null, longitude: null, accuracyM: null,
}));
export type VisitForm = z.infer<typeof visitFormSchema>;

export const reportFormSchema = z.object({
  district: districtCodeSchema,
  id: optUuid,
  rowVersion: optInt,
  formVersionId: optUuid,
  month: z.string({ error: V('required') }).trim().refine((m) => monthBounds(m) !== null, V('month')),
  intent: z.enum(['draft', 'submit']).optional().transform((v) => v ?? 'draft'),
  answers: z.string().max(200_000, V('tooLong')).optional().transform((v, ctx) => {
    try {
      const parsed: unknown = JSON.parse(v || '{}');
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('not an object');
      return parsed as Record<string, unknown>;
    } catch {
      ctx.addIssue({ code: 'custom', message: V('invalid') });
      return z.NEVER;
    }
  }),
  taskId: optUuid,
  visitId: optUuid,
  clientUuid: optUuid,
  ...subjectFields,
}).superRefine((v, ctx) => {
  if (!v.id && !v.formVersionId) ctx.addIssue({ code: 'custom', path: ['formVersionId'], message: V('required') });
}).transform((v, ctx) => {
  const b = monthBounds(v.month)!;
  return { ...resolvePlace(v, ctx), periodStart: b.start, periodEnd: b.end };
});
export type ReportForm = z.infer<typeof reportFormSchema>;

export const reviewFormSchema = z.object({
  district: districtCodeSchema,
  id: reqUuid,
  decision: z.enum(['accept', 'return'], { error: V('required') }),
  note: optText(1000),
}).superRefine((v, ctx) => {
  if (v.decision === 'return' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('returnNote') });
});
export type ReviewForm = z.infer<typeof reviewFormSchema>;

export const linksFormSchema = z.object({ district: districtCodeSchema, id: reqUuid });

export const evidenceFormSchema = z.object({
  district: districtCodeSchema,
  visitId: optUuid,
  reportId: optUuid,
  caption: optText(200),
  clientUuid: optUuid,
}).superRefine((v, ctx) => {
  if ((v.visitId === null) === (v.reportId === null)) ctx.addIssue({ code: 'custom', path: ['file'], message: V('invalid') });
});

/** Zod issues → { input name: i18n key } (first issue per field). */
export function fieldFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('field.') || issue.message.startsWith('forms.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function fieldErrorKey(code: string | undefined, message = ''): string {
  const E = (k: string) => `field.errors.${k}`;
  switch (code) {
    case '42501':
      if (/review your own/i.test(message)) return E('own_report');
      if (/only the (visitor|reporter|author|uploader)/i.test(message)) return E('not_yours');
      return E('forbidden');
    case '40001': return E('stale');
    case '23505': return E('duplicate');
    case 'P0002': return E('not_found');
    case '23503': return E('subject');
    case '22023':
      if (/^forms: answer/i.test(message)) return E('answers');
      if (/say why/i.test(message)) return E('return_note');
      if (/only a sent report|waiting for review or accepted/i.test(message)) return E('locked');
      if (/larger than the limit/i.test(message)) return E('too_large');
      if (/photos .* PDFs|only photos/i.test(message)) return E('file_type');
      if (/accepted; it takes no more files/i.test(message)) return E('accepted_no_files');
      if (/future/i.test(message)) return E('future');
      if (/only accepted field reports|another period/i.test(message)) return E('link');
      if (/consent/i.test(message)) return E('consent');
      if (/place|subject/i.test(message)) return E('place');
      return E('invalid');
    default:
      return E('unavailable');
  }
}

/** A same-district field path to go back to (open-redirect safe). */
export function safeFieldPath(district: string, value: string | undefined): string {
  const fallback = `/d/${district}/field`;
  if (!value || !/^\/d\/[a-z0-9-]+\/field(\/[a-z0-9/-]*)?$/.test(value)) return fallback;
  if (!value.startsWith(`/d/${district}/`)) return fallback;
  return value;
}
