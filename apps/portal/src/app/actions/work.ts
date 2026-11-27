'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import {
  ackFormSchema, assignFormSchema, formObject, nudgeFormSchema, removeWatcherSchema, ruleFormObject, ruleFormSchema, safeTaskPath,
  statusFormSchema, taskFormSchema, templateFormSchema, templateToggleSchema, watcherFormSchema, workErrorKey, workFieldErrors,
} from '@/lib/work-forms';
import {
  acknowledge, addWatcher, assignTask, nudge, removeWatcher, requireTasks, saveRule, saveTask, saveTemplate, setStatus, setTemplateEnabled,
} from '@/server/work';

/**
 * Task server actions. Each one validates with Zod, re-checks the district and My tasks on the server and calls one
 * portal.work_* function; the database decides (RLS + the guards of work.*) and its refusal is shown as a plain message,
 * never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface WorkFormState {
  error?: string;
  fields?: Record<string, string>;
}

const failure = (error: unknown): WorkFormState => ({
  error: error instanceof RpcError ? workErrorKey(error.code, error.message) : 'tasks.errors.unavailable',
});
const refresh = (district: string) => revalidatePath(`/d/${district}/tasks`, 'layout');
const taskPath = (d: string, id: string) => `/d/${d}/tasks/${id}`;

export async function saveTaskAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = taskFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  if (!(f.id ? s.overview.can.update : s.overview.can.create)) return { error: 'tasks.errors.forbidden' };
  let id: string;
  try {
    id = await saveTask(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, id)}?done=saved`);
}

export async function setStatusAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = statusFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await setStatus(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, f.id)}?done=${f.status}`);
}

export async function assignAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = assignFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await assignTask(s.be, f.district, f.id, f.rowVersion, f.ownerUserId);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, f.id)}?done=assigned`);
}

export async function addWatcherAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = watcherFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await addWatcher(s.be, f.district, f.taskId, f.userId, f.note);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, f.taskId)}?done=watcher`);
}

export async function removeWatcherAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = removeWatcherSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check' };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await removeWatcher(s.be, f.district, f.id);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, f.taskId)}?done=unwatched`);
}

export async function nudgeAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = nudgeFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await nudge(s.be, f.district, f.taskId, f.kind, f.note);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${taskPath(f.district, f.taskId)}?done=${f.kind === 'remind' ? 'reminded' : 'escalated'}`);
}

export async function acknowledgeAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = ackFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await acknowledge(s.be, f.district, f.escalationId, f.note);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${safeTaskPath(f.district, f.back)}?done=acknowledged`);
}

export async function saveTemplateAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = templateFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  if (!s.overview.can.templates) return { error: 'tasks.errors.forbidden' };
  let id: string;
  try {
    id = await saveTemplate(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`/d/${f.district}/tasks/templates/${id}?done=saved`);
}

export async function toggleTemplateAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = templateToggleSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check' };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  try {
    await setTemplateEnabled(s.be, f.district, f.id, f.enabled === 'true');
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`/d/${f.district}/tasks/templates/${f.id}?done=${f.enabled === 'true' ? 'enabled' : 'disabled'}`);
}

export async function saveRuleAction(_prev: WorkFormState, formData: FormData): Promise<WorkFormState> {
  const parsed = ruleFormSchema.safeParse(ruleFormObject(formData));
  if (!parsed.success) return { error: 'tasks.errors.check', fields: workFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireTasks(f.district);
  if (!s.overview.can.rules) return { error: 'tasks.errors.forbidden' };
  try {
    await saveRule(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`/d/${f.district}/tasks/rules?done=saved`);
}
