import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  historyRowSchema, inboxRowSchema, permissionOptionSchema, previewRowSchema, reminderRulesSchema, savedTaskSchema, taskRowSchema,
  templateRowSchema, watcherRowSchema, workOverviewSchema,
  type InboxRow, type PermissionOption, type PreviewRow, type ReminderRules, type TaskHistoryRow, type TaskRow, type TemplateRow,
  type WatcherRow, type WorkOverview,
} from '@serp/db/work';
import { permissionOf } from '@/lib/nav';
import type { RuleForm, StatusForm, TaskForm, TemplateForm } from '@/lib/work-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Task data access (DATABASE_DESIGN §8.1.1): typed calls of the portal.work_* functions. Every result is validated with Zod;
 * RLS and the guards of work.* decide every row and step. What a screen offers comes from the overview's can flags and each
 * row's can_* columns, computed in the database from permission codes (never a role name).
 */
export interface TaskSession extends DistrictSession {
  overview: WorkOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const workOverview = cache(async (be: Backend, district: string): Promise<WorkOverview | null> => {
  const raw = await be.rpc('work_overview', { p_district_code: district });
  return raw === null ? null : workOverviewSchema.parse(raw);
});

/** `/d/[district]/tasks/…`: the district must be the user's and the user needs My tasks (the menu entry's permission). */
export async function requireTasks(district: string): Promise<TaskSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permissionOf('work.tasks'))) forbidden();
  const overview = await workOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const listTasks = cache(async (be: Backend, district: string, scope: 'mine' | 'team'): Promise<TaskRow[]> =>
  taskRowSchema.array().parse(await be.rpc('work_tasks', { p_district_code: district, p_scope: scope, p_id: null })));
export const oneTask = cache(async (be: Backend, district: string, id: string): Promise<TaskRow | null> =>
  taskRowSchema.array().parse(await be.rpc('work_tasks', { p_district_code: district, p_scope: null, p_id: id }))[0] ?? null);
export const taskHistory = cache(async (be: Backend, district: string, id: string): Promise<TaskHistoryRow[]> =>
  historyRowSchema.array().parse(await be.rpc('work_task_history', { p_district_code: district, p_task_id: id })));
export const taskWatchers = cache(async (be: Backend, district: string, id: string): Promise<WatcherRow[]> =>
  watcherRowSchema.array().parse(await be.rpc('work_watchers', { p_district_code: district, p_task_id: id })));
export const inbox = cache(async (be: Backend, district: string): Promise<InboxRow[]> =>
  inboxRowSchema.array().parse(await be.rpc('work_inbox', { p_district_code: district })));
export const listTemplates = cache(async (be: Backend, district: string): Promise<TemplateRow[]> =>
  templateRowSchema.array().parse(await be.rpc('work_templates', { p_district_code: district, p_id: null })));
export const oneTemplate = cache(async (be: Backend, district: string, id: string): Promise<TemplateRow | null> =>
  templateRowSchema.array().parse(await be.rpc('work_templates', { p_district_code: district, p_id: id }))[0] ?? null);
export const templatePreview = cache(async (be: Backend, district: string, id: string, count = 6): Promise<PreviewRow[]> =>
  previewRowSchema.array().parse(await be.rpc('work_template_preview', { p_district_code: district, p_id: id, p_count: String(count) })));
export const permissionOptions = cache(async (be: Backend, district: string): Promise<PermissionOption[]> =>
  permissionOptionSchema.array().parse(await be.rpc('work_permission_options', { p_district_code: district })));
export const reminderRules = cache(async (be: Backend, district: string): Promise<ReminderRules | null> => {
  const raw = await be.rpc('work_reminder_rules', { p_district_code: district });
  return raw === null ? null : reminderRulesSchema.parse(raw);
});

export async function saveTask(be: Backend, f: TaskForm): Promise<string> {
  const rows = await be.rpc('work_save_task', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_title_en: f.titleEn, p_title_te: f.titleTe,
    p_description: f.description, p_due_on: f.dueOn, p_priority: f.priority, p_geo_unit_id: f.geoUnitId, p_project_id: null,
    p_owner_user_id: f.id ? null : f.ownerUserId,
  });
  return savedTaskSchema.array().length(1).parse(rows)[0]!.saved_id;
}

export async function setStatus(be: Backend, f: StatusForm): Promise<void> {
  await be.rpc('work_set_status', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_status: f.status, p_note: f.note, p_blocked_reason: f.blockedReason,
  });
}

export async function assignTask(be: Backend, district: string, id: string, rowVersion: number | null, ownerUserId: string): Promise<void> {
  await be.rpc('work_assign', { p_district_code: district, p_id: id, p_row_version: s(rowVersion), p_owner_user_id: ownerUserId });
}

export async function addWatcher(be: Backend, district: string, taskId: string, userId: string, note: string | null): Promise<void> {
  await be.rpc('work_add_watcher', { p_district_code: district, p_task_id: taskId, p_user_id: userId, p_note: note });
}

export async function removeWatcher(be: Backend, district: string, id: string): Promise<void> {
  await be.rpc('work_remove_watcher', { p_district_code: district, p_id: id });
}

export async function nudge(be: Backend, district: string, taskId: string, kind: 'remind' | 'escalate', note: string | null): Promise<void> {
  await be.rpc(kind === 'remind' ? 'work_remind' : 'work_escalate', { p_district_code: district, p_task_id: taskId, p_note: note });
}

export async function acknowledge(be: Backend, district: string, escalationId: string, note: string | null): Promise<void> {
  await be.rpc('work_acknowledge', { p_district_code: district, p_escalation_id: escalationId, p_note: note });
}

export async function saveTemplate(be: Backend, f: TemplateForm): Promise<string> {
  const rows = await be.rpc('work_save_template', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_code: f.code, p_title_en: f.titleEn, p_title_te: f.titleTe,
    p_description_en: f.descriptionEn, p_description_te: f.descriptionTe, p_freq: f.freq, p_day: s(f.day), p_weekday: s(f.weekday),
    p_on: f.on, p_lead_days: s(f.leadDays), p_owner_kind: f.ownerKind, p_owner_permission: f.ownerPermission, p_form_key: f.formKey,
    p_priority: f.priority, p_reminder_before_days: f.reminderDays, p_geo_unit_id: f.geoUnitId, p_valid_from: f.validFrom,
    p_valid_to: f.validTo, p_note_en: f.noteEn,
  });
  return savedTaskSchema.array().length(1).parse(rows)[0]!.saved_id;
}

export async function setTemplateEnabled(be: Backend, district: string, id: string, enabled: boolean): Promise<void> {
  await be.rpc('work_set_template_enabled', { p_district_code: district, p_id: id, p_enabled: String(enabled) });
}

export async function saveRule(be: Backend, f: RuleForm): Promise<void> {
  await be.rpc('work_save_reminder_rule', {
    p_district_code: f.district, p_row_version: s(f.rowVersion), p_before_days: f.beforeDays, p_overdue_daily: f.overdueDaily,
    p_holiday_shift: f.holidayShift, p_channels: f.channels, p_note: f.note,
  });
}
