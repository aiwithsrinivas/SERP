import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { ASSIGNMENT_ROLES, EVENT_KINDS, LINK_OBJECT_TYPES, LINK_ROLES, UNIT_KINDS, type Template } from '@serp/db/projects';
import { z } from 'zod';
import { formObject, todayIST, type FormFields } from './website-forms';

/**
 * Zod schemas of the project-spine forms (server actions validate with these; the database validates again, DATABASE_DESIGN
 * §14.1.2). Messages are i18n keys (`projects.validation.*`). Pure: unit-tested in test/projects-forms.test.ts.
 */
export { formObject, todayIST };

const V = (key: string) => `projects.validation.${key}`;

const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const reqUuid = z.string({ error: V('required') }).trim().min(1, V('required')).pipe(uuidSchema);
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'));
const reqDate = z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date'));
const notFuture = (v: string | null) => v === null || v <= todayIST();
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return n;
});

/** A number typed by staff: Indian grouping commas, spaces and ₹ are accepted ("1,25,000"). */
export function parseAmount(v: string): number {
  return Number(v.replace(/[,\s₹]/g, ''));
}
const optNumber = (opts: { min?: number; max?: number; integer?: boolean } = {}) =>
  z.string().trim().optional().transform((v, ctx) => {
    if (!v) return null;
    const n = parseAmount(v);
    if (!Number.isFinite(n)) { ctx.addIssue({ code: 'custom', message: V('number') }); return z.NEVER; }
    if (opts.integer && !Number.isInteger(n)) { ctx.addIssue({ code: 'custom', message: V('wholeNumber') }); return z.NEVER; }
    if (opts.min !== undefined && n < opts.min) { ctx.addIssue({ code: 'custom', message: V('negative') }); return z.NEVER; }
    if (opts.max !== undefined && n > opts.max) { ctx.addIssue({ code: 'custom', message: V('tooLarge') }); return z.NEVER; }
    if (!/^-?\d*(\.\d{0,2})?$/.test(v.replace(/[,\s₹]/g, ''))) { ctx.addIssue({ code: 'custom', message: V('decimals') }); return z.NEVER; }
    return n;
  });
const money = optNumber({ min: 0, max: 999_999_999_999 });

const base = { district: districtCodeSchema, id: optUuid, rowVersion: optInt };

// ---------------------------------------------------------------------------------------------
// Project
// ---------------------------------------------------------------------------------------------
export const projectFormSchema = z.object({
  ...base,
  projectTypeId: optUuid,
  programmeId: optUuid,
  nameEn: reqText(200),
  nameTe: optText(200),
  /** The place: a village, else a mandal, else the whole district (the district unit id, sent by the page). */
  mandalId: optUuid,
  villageId: optUuid,
  districtUnitId: reqUuid,
  description: optText(4000),
  sourceReference: optText(300),
  sanctionedOn: optDate.refine(notFuture, V('future')),
  startDate: reqDate,
  sanctionedAmount: money,
  ownerUserId: optUuid,
}).superRefine((v, ctx) => {
  if (!v.id && !v.projectTypeId) ctx.addIssue({ code: 'custom', path: ['projectTypeId'], message: V('required') });
}).transform((v) => ({ ...v, geoUnitId: v.villageId ?? v.mandalId ?? v.districtUnitId }));
export type ProjectForm = z.infer<typeof projectFormSchema>;

/**
 * District-defined field values (`field_<key>` inputs) checked against the template's project_fields: kind and required.
 * Returns the details object for the database, or field errors (i18n keys) keyed by input name.
 */
export function detailsFromForm(template: Template, fields: FormFields): { details: Record<string, string | number | boolean>; errors: Record<string, string> } {
  const details: Record<string, string | number | boolean> = {};
  const errors: Record<string, string> = {};
  for (const f of template.project_fields) {
    const name = `field_${f.key}`;
    const raw = (fields[name] ?? '').trim();
    if (f.kind === 'boolean') {
      if (raw === 'yes' || raw === 'no') details[f.key] = raw === 'yes';
      else if (f.required) errors[name] = V('required');
      continue;
    }
    if (!raw) {
      if (f.required) errors[name] = V('required');
      continue;
    }
    if (f.kind === 'number') {
      const n = parseAmount(raw);
      if (!Number.isFinite(n)) errors[name] = V('number');
      else details[f.key] = n;
    } else if (f.kind === 'date') {
      if (!isDate(raw)) errors[name] = V('date');
      else details[f.key] = raw;
    } else if (raw.length > 1000) {
      errors[name] = V('tooLong');
    } else {
      details[f.key] = raw;
    }
  }
  return { details, errors };
}

// ---------------------------------------------------------------------------------------------
// Unit (and entrepreneur)
// ---------------------------------------------------------------------------------------------
export const unitFormSchema = z.object({
  ...base,
  projectId: reqUuid,
  unitKind: z.enum(UNIT_KINDS, { error: V('required') }),
  label: optText(200),
  mandalId: optUuid,
  villageId: optUuid,
  sectorCode: z.string().trim().regex(/^([a-z][a-z0-9_]{0,39})?$/, V('invalid')).optional().transform((v) => (v ? v : null)),
  activityEn: optText(300),
  activityTe: optText(300),
  enterpriseStatus: z.enum(['', 'new', 'existing']).optional().transform((v) => (v === 'new' ? true : v === 'existing' ? false : null)),
  investmentAmount: money,
  creditAmount: money,
  creditProgrammeId: optUuid,
  startDate: optDate.refine(notFuture, V('future')),
  shgId: optUuid,
  /** Which screen to return to: the entrepreneur pipeline or the project's units. */
  returnTo: z.enum(['project', 'entrepreneurs']).optional().transform((v) => v ?? 'project'),
}).superRefine((v, ctx) => {
  if (!v.mandalId && !v.villageId) ctx.addIssue({ code: 'custom', path: ['mandalId'], message: V('placeRequired') });
  if (v.unitKind === 'individual_enterprise' && !v.id && !v.shgId) ctx.addIssue({ code: 'custom', path: ['shgId'], message: V('shgRequired') });
}).transform((v) => ({ ...v, geoUnitId: (v.villageId ?? v.mandalId) as string, label: v.unitKind === 'individual_enterprise' ? null : v.label }));
export type UnitForm = z.infer<typeof unitFormSchema>;

/** Template rules a unit form must meet before it reaches the database (the database checks them again). */
export function unitTemplateErrors(template: Template, f: Pick<UnitForm, 'unitKind' | 'label' | 'sectorCode'>): Record<string, string> {
  const errors: Record<string, string> = {};
  if (template.unit?.label === 'required' && !f.label) errors.label = V('required');
  if (template.unit?.sector_required && !f.sectorCode) errors.sectorCode = V('required');
  if (f.sectorCode && (template.unit?.sectors ?? []).length > 0 && !template.unit!.sectors.some((s) => s.code === f.sectorCode)) {
    errors.sectorCode = V('invalid');
  }
  return errors;
}

// ---------------------------------------------------------------------------------------------
// Tracking event
// ---------------------------------------------------------------------------------------------
const FIGURE_KEY = /^[a-z][a-z0-9_]{0,39}$/;
/** "Farmers linked" -> "farmers_linked" (the key a figure is stored under). */
export function figureKey(label: string): string {
  return label.trim().toLowerCase().normalize('NFKD').replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').replace(/^(\d)/, 'n_$1').slice(0, 40);
}

export const eventFormSchema = z.object({
  district: districtCodeSchema,
  projectId: reqUuid,
  unitId: optUuid,
  kind: z.enum(EVENT_KINDS, { error: V('required') }),
  toStage: z.string().trim().regex(/^([a-z][a-z0-9_]{0,39})?$/, V('invalid')).optional().transform((v) => (v ? v : null)),
  occurredOn: optDate.refine(notFuture, V('future')),
  note: optText(2000),
  reasonCode: z.string().trim().regex(/^([a-z][a-z0-9_]{1,39})?$/, V('invalid')).optional().transform((v) => (v ? v : null)),
  legId: optUuid,
  toLegId: optUuid,
  figureName: optText(60),
  figureValue: optNumber({ min: 0, max: 999_999_999_999 }),
  clientUuid: optUuid,
  returnTo: z.enum(['project', 'unit', 'entrepreneur']).optional().transform((v) => v ?? 'project'),
}).superRefine((v, ctx) => {
  if (v.kind === 'status_change' && !v.toStage) ctx.addIssue({ code: 'custom', path: ['toStage'], message: V('stageRequired') });
  if (v.kind === 'issue' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('issueNote') });
  if (v.kind === 'handover' && (!v.legId || !v.toLegId)) ctx.addIssue({ code: 'custom', path: ['toLegId'], message: V('legsRequired') });
  if (v.kind === 'handover' && v.legId && v.legId === v.toLegId) ctx.addIssue({ code: 'custom', path: ['toLegId'], message: V('legsDiffer') });
  if ((v.figureName === null) !== (v.figureValue === null)) ctx.addIssue({ code: 'custom', path: ['figureValue'], message: V('figurePair') });
  if (v.figureName && !FIGURE_KEY.test(figureKey(v.figureName))) ctx.addIssue({ code: 'custom', path: ['figureName'], message: V('invalid') });
  if (v.kind === 'progress_update' && !v.note && v.figureValue === null) ctx.addIssue({ code: 'custom', path: ['note'], message: V('progressNote') });
}).transform((v) => ({
  ...v,
  quantities: v.figureName && v.figureValue !== null ? { [figureKey(v.figureName)]: v.figureValue } : {},
  toStage: v.kind === 'status_change' ? v.toStage : null,
}));
export type EventForm = z.infer<typeof eventFormSchema>;

export const reviewFormSchema = z.object({
  district: districtCodeSchema,
  id: reqUuid,
  decision: z.enum(['accept', 'return'], { error: V('required') }),
  note: optText(1000),
  back: z.string().optional(),
}).superRefine((v, ctx) => {
  if (v.decision === 'return' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('returnNote') });
});

export const delayFormSchema = z.object({
  district: districtCodeSchema,
  milestoneId: reqUuid,
  reasonCode: z.string().trim().regex(/^([a-z][a-z0-9_]{1,39})?$/, V('invalid')).optional().transform((v) => (v ? v : null)),
  note: optText(1000),
  back: z.string().optional(),
});

// ---------------------------------------------------------------------------------------------
// Assignment and link
// ---------------------------------------------------------------------------------------------
export const assignmentFormSchema = z.object({
  ...base,
  projectId: reqUuid,
  legId: optUuid,
  assigneeUserId: optUuid,
  role: z.enum(ASSIGNMENT_ROLES, { error: V('required') }),
  validFrom: optDate,
  validTo: optDate,
  note: optText(500),
}).superRefine((v, ctx) => {
  if (!v.id && !v.assigneeUserId) ctx.addIssue({ code: 'custom', path: ['assigneeUserId'], message: V('required') });
  if (v.validFrom && v.validTo && v.validTo < v.validFrom) ctx.addIssue({ code: 'custom', path: ['validTo'], message: V('dateOrder') });
});
export type AssignmentForm = z.infer<typeof assignmentFormSchema>;

export const linkFormSchema = z.object({
  district: districtCodeSchema,
  projectId: reqUuid,
  unitId: optUuid,
  objectType: z.enum(LINK_OBJECT_TYPES, { error: V('required') }),
  /** One picker per object type posts its own field; the chosen type decides which is read. */
  institutionId: optUuid,
  mandalId: optUuid,
  villageId: optUuid,
  clusterId: optUuid,
  centreId: optUuid,
  programmeId: optUuid,
  role: z.string({ error: V('required') }).trim().min(1, V('required')),
  membersCovered: optNumber({ min: 0, max: 100_000, integer: true }),
  note: optText(500),
}).superRefine((v, ctx) => {
  if (!(LINK_ROLES[v.objectType] as readonly string[]).includes(v.role)) ctx.addIssue({ code: 'custom', path: ['role'], message: V('invalid') });
}).transform((v, ctx) => {
  const objectId = v.objectType === 'institution' ? v.institutionId
    : v.objectType === 'geo_unit' ? (v.villageId ?? v.mandalId)
      : v.objectType === 'ifc_cluster' ? v.clusterId
        : v.objectType === 'chc_centre' ? v.centreId : v.programmeId;
  if (!objectId) {
    ctx.addIssue({ code: 'custom', path: ['objectId'], message: V('linkObject') });
    return z.NEVER;
  }
  return { ...v, objectId, membersCovered: v.objectType === 'institution' ? v.membersCovered : null };
});
export type LinkForm = z.infer<typeof linkFormSchema>;

export const endLinkSchema = z.object({ district: districtCodeSchema, id: reqUuid, back: z.string().optional() });

// ---------------------------------------------------------------------------------------------
// Errors and paths
// ---------------------------------------------------------------------------------------------
/** First issue per field, as i18n keys. */
export function projFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? '_');
    out[key] ??= issue.message.startsWith('projects.') ? issue.message : V('invalid');
  }
  return out;
}

/** A database refusal reduced to a message key (never the raw SQL message). */
export function projErrorKey(code: string | undefined, message = ''): string {
  const E = (k: string) => `projects.errors.${k}`;
  switch (code) {
    case '42501':
      if (/review your own/i.test(message)) return E('own_update');
      return E('forbidden');
    case '40001': return E('stale');
    case '23505':
      if (/pending_status|one_pending/i.test(message)) return E('pending_exists');
      if (/links_current/i.test(message)) return E('link_exists');
      return E('duplicate');
    case 'P0002': return E('not_found');
    case '22023':
      if (/next stage is/i.test(message)) return E('stage_order');
      if (/delay reason/i.test(message)) return E('delay_reason');
      if (/reason is required|needs a reason/i.test(message)) return E('reason_required');
      if (/needs a note/i.test(message)) return E('note_required');
      if (/already at this stage/i.test(message)) return E('same_stage');
      if (/stage has changed/i.test(message)) return E('stage_moved');
      if (/future/i.test(message)) return E('future');
      if (/say why/i.test(message)) return E('return_note');
      if (/only a pending/i.test(message)) return E('already_reviewed');
      if (/handed over/i.test(message)) return E('handed_over');
      if (/late milestone/i.test(message)) return E('not_late');
      if (/needs its SHG/i.test(message)) return E('shg_required');
      if (/sector/i.test(message)) return E('sector');
      if (/label/i.test(message)) return E('label');
      if (/place|in your scope|of this district/i.test(message)) return E('place');
      return E('invalid');
    case '23514':
      if (/institution link|links:/i.test(message)) return E('link');
      if (/inside|outside/i.test(message)) return E('outside_place');
      if (/owner/i.test(message)) return E('owner_overlap');
      if (/no current role/i.test(message)) return E('assignee');
      return E('invalid');
    case '23503': return E('not_found');
    case '23502': case '22P02': case '22007': case '22008': case '22003':
      return E('invalid');
    default: return E('unavailable');
  }
}

/** Message keys a page may show from `?error=` (anything else is ignored). */
export const PROJ_ERROR_KEYS = [
  'forbidden', 'own_update', 'stale', 'pending_exists', 'link_exists', 'duplicate', 'not_found', 'stage_order', 'delay_reason',
  'reason_required', 'note_required', 'same_stage', 'stage_moved', 'future', 'return_note', 'already_reviewed', 'handed_over', 'not_late',
  'shg_required', 'sector', 'label', 'place', 'link', 'outside_place', 'owner_overlap', 'assignee', 'invalid', 'unavailable',
] as const;
export function projErrorParam(value: string | undefined): string | null {
  return (PROJ_ERROR_KEYS as readonly string[]).includes(value ?? '') ? `projects.errors.${value}` : null;
}

/** Where to return after a step: a path inside this district's projects or entrepreneurs section only (no open redirect). */
export function safeProjPath(district: string, value: string | undefined): string {
  const fallback = `/d/${district}/projects`;
  if (!value || !/^\/d\/[a-z0-9-]+\/(projects|entrepreneurs)(\/[a-z0-9/-]*)?$/.test(value)) return fallback;
  if (!value.startsWith(`/d/${district}/`)) return fallback;
  return value;
}
