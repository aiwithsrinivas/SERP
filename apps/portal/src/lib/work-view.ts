import type { TaskBucket, TaskPriority, TaskRow, TaskStatus, TemplateRow } from '@serp/db/work';
import type { Tone } from '@/components/collection/parts';

/**
 * Display helpers of the task screens (DATABASE_DESIGN §8.1.1). Pure: unit-tested in test/work-forms.test.ts. Colour is never
 * the only cue: every tone comes with its text (WCAG 1.4.1).
 */
export function statusTone(status: TaskStatus): Tone {
  switch (status) {
    case 'done': return 'ok';
    case 'blocked': return 'bad';
    case 'in_progress': return 'info';
    case 'cancelled': return 'muted';
    default: return 'warn';
  }
}

export function bucketTone(bucket: TaskBucket): Tone {
  switch (bucket) {
    case 'overdue': case 'blocked': return 'bad';
    case 'today': return 'warn';
    case 'done': return 'ok';
    case 'waiting': return 'muted';
    default: return 'info';
  }
}

export function priorityTone(priority: TaskPriority): Tone {
  return priority === 'urgent' ? 'bad' : priority === 'high' ? 'warn' : 'muted';
}

/** The task's title in the interface language. */
export function taskTitle(locale: string, t: Pick<TaskRow, 'title_en' | 'title_te'>): string {
  return locale === 'te' && t.title_te ? t.title_te : t.title_en;
}

export function templateTitle(locale: string, t: Pick<TemplateRow, 'title_en' | 'title_te'>): string {
  return locale === 'te' && t.title_te ? t.title_te : t.title_en;
}

/** Board grouping of the team view: by owner (workload), by mandal, or by overdue bucket. */
export const BOARD_GROUPINGS = ['owner', 'mandal', 'bucket'] as const;
export type BoardGrouping = (typeof BOARD_GROUPINGS)[number];

export function boardGrouping(value: string | undefined): BoardGrouping {
  return (BOARD_GROUPINGS as readonly string[]).includes(value ?? '') ? (value as BoardGrouping) : 'owner';
}

/** Group key of a task on the team board ('group:<permission>' for group-owned tasks, 'district' without a mandal). */
export function boardKey(t: Pick<TaskRow, 'owner_user_id' | 'owner_permission' | 'mandal_id' | 'bucket'>, by: BoardGrouping): string {
  if (by === 'mandal') return t.mandal_id ?? 'district';
  if (by === 'bucket') return t.bucket;
  return t.owner_user_id ?? `group:${t.owner_permission ?? ''}`;
}

/** Open / overdue / blocked counts of a set of tasks (the workload line of a board group). */
export function workload(rows: readonly Pick<TaskRow, 'status' | 'bucket'>[]): { open: number; overdue: number; blocked: number } {
  const open = rows.filter((r) => r.status === 'open' || r.status === 'in_progress' || r.status === 'blocked');
  return { open: open.length, overdue: open.filter((r) => r.bucket === 'overdue').length, blocked: open.filter((r) => r.status === 'blocked').length };
}

export function matchesTask(query: string, t: Pick<TaskRow, 'title_en' | 'title_te' | 'project_code' | 'owner_name'>): boolean {
  const q = query.trim().toLowerCase();
  if (!q) return true;
  return [t.title_en, t.title_te, t.project_code, t.owner_name].some((v) => v?.toLowerCase().includes(q));
}

type Tr = (key: string, values?: Record<string, string | number>) => string;

/** "Monthly on day 5" / "Weekly on Friday" / "Once on 10 Mar 2027" (the date formatted by the caller). */
export function recurrenceText(t: Tr, r: Pick<TemplateRow, 'recurrence'>, formatDate: (iso: string | null) => string): string {
  if (r.recurrence.freq === 'monthly') return t('templates.monthly', { day: r.recurrence.day ?? 1 });
  if (r.recurrence.freq === 'weekly') return t('templates.weekly', { weekday: t(`vocab.weekday.${r.recurrence.weekday ?? 1}`) });
  return t('templates.once', { date: formatDate(r.recurrence.on ?? null) });
}
