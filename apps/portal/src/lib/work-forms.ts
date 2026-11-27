import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { OWNER_RULE_KINDS, RECURRENCE_KINDS, RULE_CHANNELS, STATUS_ACTIONS, TASK_PRIORITIES, parseDayList } from '@serp/db/work';
import { z } from 'zod';
import { formObject, todayIST, type FormFields } from './website-forms';

/**
 * Zod schemas of the task forms (server actions validate with these; the database validates again, DATABASE_DESIGN §8.1.1).
 * Messages are i18n keys (`tasks.validation.*`). Pure: unit-tested in test/work-forms.test.ts.
 */
export { formObject, todayIST };
export type { FormFields };

const V = (key: string) => `tasks.validation.${key}`;

const optText = (max: number) => z.string().trim().max(max, V('tooLong')).optional().transform((v) => (v ? v : null));
const reqText = (max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).max(max, V('tooLong'));
const optUuid = z.union([uuidSchema, z.literal('')]).optional().transform((v) => (v ? v : null));
const reqUuid = z.string({ error: V('required') }).trim().min(1, V('required')).pipe(uuidSchema);
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`));
const reqDate = z.string({ error: V('required') }).trim().min(1, V('required')).refine(isDate, V('date'));
const optDate = z.string().trim().optional().transform((v) => (v ? v : null)).refine((v) => v === null || isDate(v), V('date'));
const optInt = z.string().trim().optional().transform((v, ctx) => {
  if (!v) return null;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) { ctx.addIssue({ code: 'custom', message: V('invalid') }); return z.NEVER; }
  return n;
});
const intIn = (min: number, max: number) => z.string({ error: V('required') }).trim().min(1, V('required')).transform((v, ctx) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n < min || n > max) { ctx.addIssue({ code: 'custom', message: V('range') }); return z.NEVER; }
  return n;
});
const PERMISSION = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;
const KEY = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$/;

const base = { district: districtCodeSchema, id: optUuid, rowVersion: optInt };

/** Where to go back after an action: only paths below the district's tasks section. */
export function safeTaskPath(district: string, value: string | undefined | null): string {
  const root = `/d/${district}/tasks`;
  if (!value || !(value === root || value.startsWith(`${root}/`)) || /[?#\\]|\.\./.test(value)) return root;
  return value;
}

// ---------------------------------------------------------------------------------------------
// Task
// ---------------------------------------------------------------------------------------------
export const taskFormSchema = z.object({
  ...base,
  titleEn: reqText(200),
  titleTe: optText(300),
  description: optText(4000),
  dueOn: reqDate,
  priority: z.enum(TASK_PRIORITIES, { error: V('required') }),
  mandalId: optUuid,
  villageId: optUuid,
  districtUnitId: reqUuid,
  ownerUserId: optUuid,
}).superRefine((v, ctx) => {
  if (!v.id && v.dueOn < todayIST()) ctx.addIssue({ code: 'custom', path: ['dueOn'], message: V('past') });
}).transform((v) => ({ ...v, geoUnitId: v.villageId ?? v.mandalId ?? v.districtUnitId }));
export type TaskForm = z.infer<typeof taskFormSchema>;

export const statusFormSchema = z.object({
  district: districtCodeSchema,
  id: reqUuid,
  rowVersion: optInt,
  status: z.enum(STATUS_ACTIONS, { error: V('required') }),
  note: optText(1000),
  blockedReason: optText(1000),
}).superRefine((v, ctx) => {
  if (v.status === 'blocked' && !v.blockedReason) ctx.addIssue({ code: 'custom', path: ['blockedReason'], message: V('blockedReason') });
  if (v.status === 'cancelled' && !v.note) ctx.addIssue({ code: 'custom', path: ['note'], message: V('cancelNote') });
});
export type StatusForm = z.infer<typeof statusFormSchema>;

export const assignFormSchema = z.object({ district: districtCodeSchema, id: reqUuid, rowVersion: optInt, ownerUserId: reqUuid });
export const watcherFormSchema = z.object({ district: districtCodeSchema, taskId: reqUuid, userId: reqUuid, note: optText(300) });
export const removeWatcherSchema = z.object({ district: districtCodeSchema, taskId: reqUuid, id: reqUuid });
export const nudgeFormSchema = z.object({
  district: districtCodeSchema, taskId: reqUuid, kind: z.enum(['remind', 'escalate']), note: optText(500),
});
export const ackFormSchema = z.object({
  district: districtCodeSchema, escalationId: reqUuid, note: optText(500), back: z.string().optional(),
});

// ---------------------------------------------------------------------------------------------
// Template
// ---------------------------------------------------------------------------------------------
export const templateFormSchema = z.object({
  ...base,
  code: z.string({ error: V('required') }).trim().min(1, V('required')).max(80, V('tooLong')).regex(KEY, V('code')),
  titleEn: reqText(200),
  titleTe: optText(300),
  descriptionEn: optText(2000),
  descriptionTe: optText(3000),
  freq: z.enum(RECURRENCE_KINDS, { error: V('required') }),
  day: z.string().trim().optional(),
  weekday: z.string().trim().optional(),
  on: optDate,
  leadDays: intIn(0, 60),
  ownerKind: z.enum(OWNER_RULE_KINDS, { error: V('required') }),
  ownerPermission: z.string({ error: V('required') }).trim().min(1, V('required')).regex(PERMISSION, V('invalid')),
  formKey: z.string().trim().max(120, V('tooLong')).optional().transform((v) => (v ? v : null))
    .refine((v) => v === null || PERMISSION.test(v), V('formKey')),
  priority: z.enum(TASK_PRIORITIES, { error: V('required') }),
  reminderDays: z.string().trim().max(40, V('tooLong')).optional().transform((v) => (v ? v : null))
    .refine((v) => v === null || parseDayList(v) !== null, V('days')),
  mandalId: optUuid,
  villageId: optUuid,
  districtUnitId: reqUuid,
  validFrom: optDate,
  validTo: optDate,
  noteEn: optText(1000),
}).superRefine((v, ctx) => {
  const n = (s: string | undefined) => (s && /^\d+$/.test(s) ? Number(s) : NaN);
  if (v.freq === 'monthly' && !(n(v.day) >= 1 && n(v.day) <= 31)) ctx.addIssue({ code: 'custom', path: ['day'], message: V('day') });
  if (v.freq === 'weekly' && !(n(v.weekday) >= 1 && n(v.weekday) <= 7)) ctx.addIssue({ code: 'custom', path: ['weekday'], message: V('required') });
  if (v.freq === 'once' && !v.on) ctx.addIssue({ code: 'custom', path: ['on'], message: V('required') });
  if (v.validFrom && v.validTo && v.validTo <= v.validFrom) ctx.addIssue({ code: 'custom', path: ['validTo'], message: V('period') });
}).transform((v) => ({
  ...v,
  day: v.freq === 'monthly' ? Number(v.day) : null,
  weekday: v.freq === 'weekly' ? Number(v.weekday) : null,
  on: v.freq === 'once' ? v.on : null,
  geoUnitId: v.villageId ?? v.mandalId ?? v.districtUnitId,
}));
export type TemplateForm = z.infer<typeof templateFormSchema>;

export const templateToggleSchema = z.object({ district: districtCodeSchema, id: reqUuid, enabled: z.enum(['true', 'false']) });

// ---------------------------------------------------------------------------------------------
// Reminder rules (district override): "inherit" = null (the platform default applies)
// ---------------------------------------------------------------------------------------------
const triState = z.enum(['inherit', 'yes', 'no']).optional().transform((v) => (v === 'yes' ? 'true' : v === 'no' ? 'false' : null));
export const ruleFormSchema = z.object({
  district: districtCodeSchema,
  rowVersion: optInt,
  beforeMode: z.enum(['inherit', 'set']).optional().transform((v) => v ?? 'inherit'),
  beforeDays: z.string().trim().max(40, V('tooLong')).optional().transform((v) => v ?? ''),
  overdueDaily: triState,
  holidayShift: triState,
  channelsMode: z.enum(['inherit', 'set']).optional().transform((v) => v ?? 'inherit'),
  channels: z.array(z.enum(RULE_CHANNELS)).optional().transform((v) => v ?? []),
  note: optText(1000),
}).superRefine((v, ctx) => {
  if (v.beforeMode === 'set' && parseDayList(v.beforeDays) === null) ctx.addIssue({ code: 'custom', path: ['beforeDays'], message: V('days') });
  if (v.channelsMode === 'set' && v.channels.length === 0) ctx.addIssue({ code: 'custom', path: ['channels'], message: V('channels') });
}).transform((v) => ({
  ...v,
  beforeDays: v.beforeMode === 'set' ? (parseDayList(v.beforeDays) ?? []).join(',') : null,
  channels: v.channelsMode === 'set' ? v.channels.join(',') : null,
}));
export type RuleForm = z.infer<typeof ruleFormSchema>;

/** Form data with repeated fields (the channel checkboxes) as arrays. */
export function ruleFormObject(fd: FormData): Record<string, unknown> {
  return { ...formObject(fd), channels: fd.getAll('channels').map(String) };
}

/** Field errors of a failed parse, keyed by input name (the first message of each). */
export function workFieldErrors(error: z.ZodError): Record<string, string> {
  const out: Record<string, string> = {};
  for (const issue of error.issues) {
    const key = String(issue.path[0] ?? 'form');
    out[key] ??= issue.message;
  }
  return out;
}

/** A refusal from the database as an i18n key (never the SQL text, GOVERNMENT_COMPLIANCE §3). */
export function workErrorKey(code: string | undefined, message = ''): string {
  const E = (k: string) => `tasks.errors.${k}`;
  switch (code) {
    case '42501':
      if (/set by the Super Admin|channel/i.test(message)) return E('locked');
      if (/cancels/i.test(message)) return E('cancel_forbidden');
      return E('forbidden');
    case '40001': return E('stale');
    case '23505': return E('duplicate');
    case 'P0002': return E('not_found');
    case '23503': return E('not_found');
    case '23514':
      if (/owner|watcher|role/i.test(message)) return E('owner');
      return E('invalid');
    case '22023':
      if (/past/i.test(message)) return E('past_due');
      if (/why the task is blocked/i.test(message)) return E('blocked_reason');
      if (/cancelling needs a note/i.test(message)) return E('cancel_note');
      if (/sending its form|not done by sending/i.test(message)) return E('form_task');
      if (/milestone/i.test(message)) return E('milestone_task');
      if (/reopened|closed|cancelled|already done/i.test(message)) return E('closed');
      if (/already has this status/i.test(message)) return E('same_status');
      if (/top of the ladder/i.test(message)) return E('top');
      if (/escalated today/i.test(message)) return E('already_today');
      if (/permission/i.test(message)) return E('permission');
      if (/place/i.test(message)) return E('place');
      if (/reminder days|numbers/i.test(message)) return E('days');
      return E('invalid');
    case '23502': case '22P02': case '22007': case '22008': case '22003':
      return E('invalid');
    default: return E('unavailable');
  }
}

export const WORK_ERROR_KEYS = ['forbidden', 'stale', 'duplicate', 'not_found', 'invalid', 'owner', 'past_due', 'blocked_reason', 'cancel_note',
  'cancel_forbidden', 'form_task', 'milestone_task', 'closed', 'same_status', 'top', 'already_today', 'permission', 'place', 'days', 'locked',
  'unavailable'] as const;

/** `?error=` on a redirect back to a page: only known keys are shown. */
export function workErrorParam(value: string | undefined): string | null {
  return value && (WORK_ERROR_KEYS as readonly string[]).includes(value) ? `tasks.errors.${value}` : null;
}
