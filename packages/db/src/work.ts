import { z } from 'zod';
import { districtHeadSchema, isoDate, isoDateTime, num, opt, text, uuid } from './agri-common';

/**
 * Tasks slice 1 (DATABASE_DESIGN §8.1.1; CORE_FOUNDATION §14.7): the task model's fixed vocabulary (sources, statuses,
 * priorities, board buckets, recurrence kinds, owner rules, reminder-rule fields), the portal.work_* RPC catalogue entries,
 * the Zod result schemas and pure helpers. Client-safe subpath `@serp/db/work` (zod only, never the secret key). Task
 * titles, templates, ladders and who owns what are data (configuration and assignments), never literals here.
 */
export const TASK_SOURCES = ['template', 'milestone', 'circular', 'visit_plan', 'visit_followup', 'visit_review', 'due_diligence', 'fund_rule',
  'document', 'assignment', 'manual'] as const;
export const TASK_STATUSES = ['open', 'in_progress', 'blocked', 'done', 'cancelled'] as const;
/** Statuses a person moves a task to from the record (open is the start; done and cancelled are final). */
export const STATUS_ACTIONS = ['in_progress', 'blocked', 'done', 'cancelled'] as const;
export const TASK_PRIORITIES = ['low', 'normal', 'high', 'urgent'] as const;
/** My tasks board columns (CORE_FOUNDATION §14.7.1 "Boards"), in display order. */
export const TASK_BUCKETS = ['overdue', 'today', 'week', 'later', 'waiting', 'blocked', 'done'] as const;
export const RECURRENCE_KINDS = ['monthly', 'weekly', 'once'] as const;
export const OWNER_RULE_KINDS = ['each_holder', 'group'] as const;
export const TASK_PARTS = ['owner', 'watcher', 'target'] as const;
export const ESCALATION_REASONS = ['overdue', 'blocked', 'manual'] as const;
export const HISTORY_KINDS = ['created', 'status', 'assigned', 'due', 'edited', 'watcher', 'reminded', 'reminder_before', 'reminder_due',
  'reminder_overdue', 'escalation'] as const;
/** Fields of a district reminder-rule override the portal edits (the delegation decides which are open to the caller). */
export const RULE_FIELDS = ['before_days', 'overdue_daily', 'holiday_shift', 'channels'] as const;
export const RULE_CHANNELS = ['inapp', 'email', 'sms', 'whatsapp'] as const;
/** Record tabs below a task. */
export const TASK_SCOPES = ['mine', 'team'] as const;

export type TaskSource = (typeof TASK_SOURCES)[number];
export type TaskStatus = (typeof TASK_STATUSES)[number];
export type TaskPriority = (typeof TASK_PRIORITIES)[number];
export type TaskBucket = (typeof TASK_BUCKETS)[number];
export type RecurrenceKind = (typeof RECURRENCE_KINDS)[number];
export type OwnerRuleKind = (typeof OWNER_RULE_KINDS)[number];
export type RuleField = (typeof RULE_FIELDS)[number];
export type RuleChannel = (typeof RULE_CHANNELS)[number];

/** portal.work_* functions (migration 20261130100200_portal_work_rpc.sql); merged into the portal catalogue. */
export const workRpc = {
  work_overview: { returns: 'json', args: ['p_district_code'], service: false },
  work_tasks: { returns: 'rows', args: ['p_district_code', 'p_scope', 'p_id'], service: false },
  work_task_history: { returns: 'rows', args: ['p_district_code', 'p_task_id'], service: false },
  work_watchers: { returns: 'rows', args: ['p_district_code', 'p_task_id'], service: false },
  work_inbox: { returns: 'rows', args: ['p_district_code'], service: false },
  work_save_task: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_title_en', 'p_title_te', 'p_description', 'p_due_on', 'p_priority', 'p_geo_unit_id',
      'p_project_id', 'p_owner_user_id'],
    service: false,
  },
  work_set_status: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version', 'p_status', 'p_note', 'p_blocked_reason'], service: false },
  /** Mark done from the field app's outbox, idempotent on the phone's client_uuid (migration 20261130800000_field_work_links.sql). */
  work_mark_done: { returns: 'rows', args: ['p_district_code', 'p_id', 'p_note', 'p_client_uuid'], service: false },
  work_assign: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_row_version', 'p_owner_user_id'], service: false },
  work_add_watcher: { returns: 'scalar', args: ['p_district_code', 'p_task_id', 'p_user_id', 'p_note'], service: false },
  work_remove_watcher: { returns: 'scalar', args: ['p_district_code', 'p_id'], service: false },
  work_remind: { returns: 'scalar', args: ['p_district_code', 'p_task_id', 'p_note'], service: false },
  work_escalate: { returns: 'scalar', args: ['p_district_code', 'p_task_id', 'p_note'], service: false },
  work_acknowledge: { returns: 'scalar', args: ['p_district_code', 'p_escalation_id', 'p_note'], service: false },
  work_templates: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  work_save_template: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_code', 'p_title_en', 'p_title_te', 'p_description_en', 'p_description_te', 'p_freq',
      'p_day', 'p_weekday', 'p_on', 'p_lead_days', 'p_owner_kind', 'p_owner_permission', 'p_form_key', 'p_priority', 'p_reminder_before_days',
      'p_geo_unit_id', 'p_valid_from', 'p_valid_to', 'p_note_en'],
    service: false,
  },
  work_set_template_enabled: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_enabled'], service: false },
  work_template_preview: { returns: 'rows', args: ['p_district_code', 'p_id', 'p_count'], service: false },
  work_permission_options: { returns: 'rows', args: ['p_district_code'], service: false },
  work_reminder_rules: { returns: 'json', args: ['p_district_code'], service: false },
  work_save_reminder_rule: {
    returns: 'scalar',
    args: ['p_district_code', 'p_row_version', 'p_before_days', 'p_overdue_daily', 'p_holiday_shift', 'p_channels', 'p_note'],
    service: false,
  },
  /** The task job (work.run_due), service role only: the protected route POST /api/jobs/work (OPEN_DECISIONS #225). */
  work_run_due: { returns: 'json', args: ['p_now'], service: true },
} as const;

// ---------------------------------------------------------------------------------------------
// Result schemas
// ---------------------------------------------------------------------------------------------
const bool = z.boolean().nullable().optional().transform((v) => v === true);
const int = z.coerce.number().int();
const intArray = z.array(z.coerce.number().int()).nullable().optional().transform((v) => v ?? null);

export const workOverviewSchema = z.object({
  district: districtHeadSchema,
  today: isoDate,
  district_unit_id: opt(uuid),
  mine: z.object({ open: num, overdue: num, today: num, week: num, blocked: num, escalated_to_me: num }),
  can: z.object({
    read: z.boolean(), create: z.boolean(), update: z.boolean(), assign: z.boolean(), templates: z.boolean(), templates_read: z.boolean(),
    rules: z.boolean(), rules_read: z.boolean(),
  }),
});
export type WorkOverview = z.infer<typeof workOverviewSchema>;

const checklistSchema = z.array(z.object({ text: z.string(), done: bool })).nullable().optional().transform((v) => v ?? []);

export const taskRowSchema = z.object({
  id: uuid, title_en: z.string(), title_te: text, description: text, source_type: z.enum(TASK_SOURCES), source_id: opt(uuid), period_key: text,
  project_id: opt(uuid), project_code: text, project_name_en: text, project_name_te: text, owner_user_id: opt(uuid), owner_name: text,
  owner_permission: text, my_part: opt(z.enum(TASK_PARTS)), due_on: isoDate, letter_due: opt(isoDate), priority: z.enum(TASK_PRIORITIES),
  status: z.enum(TASK_STATUSES), blocked_reason: text, blocked_since: opt(isoDateTime), status_note: text, checklist: checklistSchema,
  form_key: text, waits_for_task_id: opt(uuid), waiting: bool, completed_at: opt(isoDateTime), completed_by_name: text, completed_by_ref: text,
  geo_unit_id: uuid, place_level: text, place_name_en: text, place_name_te: text, mandal_id: opt(uuid), mandal_name_en: text,
  mandal_name_te: text, days_overdue: int, bucket: z.enum(TASK_BUCKETS), escalation_level: int, escalation_open: bool, escalated_to_me: bool,
  last_reminded_on: opt(isoDate), template_code: text, can_status: bool, can_update: bool, can_assign: bool, row_version: int,
  created_at: isoDateTime, created_by_name: text, updated_at: isoDateTime,
});
export type TaskRow = z.infer<typeof taskRowSchema>;

export const historyRowSchema = z.object({
  at: isoDateTime, kind: z.enum(HISTORY_KINDS), level: opt(int), from_value: text, to_value: text, from_name: text, to_name: text, note: text,
  actor_name: text, by_platform: bool, target_names: z.array(z.string().nullable()).nullable().optional().transform((v) => v ?? []),
  escalation_id: opt(uuid),
  reason: opt(z.enum(ESCALATION_REASONS)), acknowledged_at: opt(isoDateTime), acknowledged_by_name: text, can_acknowledge: bool,
});
export type TaskHistoryRow = z.infer<typeof historyRowSchema>;

export const watcherRowSchema = z.object({ id: uuid, user_id: uuid, name: text, note: text, created_at: isoDateTime });
export type WatcherRow = z.infer<typeof watcherRowSchema>;

export const inboxRowSchema = z.object({
  kind: z.enum(['escalation', 'reminder']), task_id: uuid, title_en: z.string(), title_te: text, due_on: isoDate, status: z.enum(TASK_STATUSES),
  on_date: isoDate, level: opt(int), reason: text, escalation_id: opt(uuid), acknowledged: bool, note: text, owner_name: text,
});
export type InboxRow = z.infer<typeof inboxRowSchema>;

export const templateRowSchema = z.object({
  id: uuid, is_example: z.boolean(), code: z.string(), title_en: z.string(), title_te: text, description_en: text, description_te: text,
  recurrence: z.object({ freq: z.enum(RECURRENCE_KINDS), day: z.number().optional(), weekday: z.number().optional(), on: z.string().optional() }),
  freq: z.enum(RECURRENCE_KINDS), lead_days: int, owner_kind: z.enum(OWNER_RULE_KINDS), owner_permission: z.string(), form_key: text,
  priority: z.enum(TASK_PRIORITIES), reminder_before_days: intArray, enabled: z.boolean(), valid_from: opt(isoDate), valid_to: opt(isoDate),
  geo_unit_id: opt(uuid), place_level: text, place_name_en: text, place_name_te: text, note_en: text, open_tasks: num, next_due: opt(isoDate),
  row_version: int, updated_at: isoDateTime, updated_by_name: text,
});
export type TemplateRow = z.infer<typeof templateRowSchema>;

export const previewRowSchema = z.object({ period_key: z.string(), due_on: isoDate, created_on: isoDate });
export type PreviewRow = z.infer<typeof previewRowSchema>;

export const permissionOptionSchema = z.object({
  code: z.string(), module_key: z.string(), description: text, role_names: z.array(z.string()).nullable().transform((v) => v ?? []),
});
export type PermissionOption = z.infer<typeof permissionOptionSchema>;

const ladderSchema = z.array(z.object({
  level: int, after_days: int,
  targets: z.array(z.object({ kind: z.enum(['project_owner', 'nearest', 'district']), permission: z.string().optional() })),
}));
const ruleValues = {
  before_days: intArray, overdue_daily: z.boolean().nullable().optional().transform((v) => v ?? null),
  holiday_shift: z.boolean().nullable().optional().transform((v) => v ?? null), ladder: ladderSchema.nullable().optional().transform((v) => v ?? null),
  blocked_days: opt(int), ack_hold_days: opt(int),
  channels: z.array(z.enum(RULE_CHANNELS)).nullable().optional().transform((v) => v ?? null),
};
export const reminderRulesSchema = z.object({
  platform: z.object({ ...ruleValues, note: text }),
  district: z.object({ ...ruleValues, note: text, row_version: int, updated_at: isoDateTime, updated_by_name: text }).nullable(),
  effective: z.object(ruleValues),
  limits: z.object({ fields: z.array(z.string()), channels: z.array(z.string()) }),
});
export type ReminderRules = z.infer<typeof reminderRulesSchema>;

export const savedTaskSchema = z.object({ saved_id: uuid });
/** portal.work_mark_done: the task, its status and whether the phone's client_uuid was already received. */
export const markedDoneSchema = z.object({ task_id: uuid, status: z.enum(TASK_STATUSES), duplicate: z.boolean() });
export type MarkedDone = z.infer<typeof markedDoneSchema>;

// ---------------------------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------------------------
/** "2, 1, 0" → [2, 1, 0] (unique, largest first); null for text that is not 0-6 numbers between 0 and 30. */
export function parseDayList(value: string): number[] | null {
  const v = value.trim();
  if (v === '') return [];
  if (!/^\d{1,2}(\s*,\s*\d{1,2}){0,5}$/.test(v)) return null;
  const days = v.split(',').map((x) => Number(x.trim()));
  if (days.some((d) => d > 30) || new Set(days).size !== days.length) return null;
  return days.sort((a, b) => b - a);
}

/** [2, 1, 0] → "2, 1, 0". */
export function formatDayList(days: readonly number[] | null | undefined): string {
  return (days ?? []).join(', ');
}

/** True when a task is closed by its report (form) or by its milestone, so it is not marked done by hand. */
export function closesBySource(t: Pick<TaskRow, 'form_key' | 'source_type'>): boolean {
  return t.form_key !== null || t.source_type === 'milestone';
}
