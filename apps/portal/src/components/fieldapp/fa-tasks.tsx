'use client';

import { useState } from 'react';
import { useTranslations } from 'next-intl';
import type { OutboxItem } from '@/lib/fieldapp/outbox';
import type { PhoneTask } from '@/lib/fieldapp/field-options';
import { useFieldApp } from './fa-provider';

const BUCKETS = new Set(['overdue', 'today', 'week', 'later', 'waiting', 'blocked', 'done']);

/** The newest outbox item of a kind that carries this task id (what the phone already did about the task). */
function lastFor(items: OutboxItem[], kind: 'task_done' | 'field_report', taskId: string): OutboxItem | null {
  const mine = items.filter((i) => i.kind === kind && i.payload.taskId === taskId);
  return mine.sort((a, b) => b.createdAt.localeCompare(a.createdAt))[0] ?? null;
}

/**
 * My tasks on Today (MOBILE_ARCHITECTURE §6 "Today is a to-do list"): the user's open tasks as of the page's last load
 * (portal.work_tasks, scope mine, owner). A task without a form gets Mark done (outbox kind task_done →
 * portal.work_mark_done, idempotent on client_uuid); a form task gets Send the report, which opens the report screen with
 * the task (its report closes it). What the phone already queued for a task is shown from the outbox, also offline.
 */
export function FaTasks({ tasks, base, district, canMarkDone, canReport }: {
  tasks: PhoneTask[]; base: string; district: string; canMarkDone: boolean; canReport: boolean;
}) {
  const t = useTranslations('fieldApp.home');
  const app = useFieldApp();
  const [busy, setBusy] = useState<string | null>(null);

  async function markDone(task: PhoneTask) {
    setBusy(task.id);
    await app.save('task_done', { taskId: task.id, note: null, title: task.title });
    setBusy(null);
  }

  return (
    <section aria-labelledby="fa-tasks-h" className="grid gap-3" data-testid="fa-tasks">
      <h2 id="fa-tasks-h" className="fa-h2">{t('tasksTitle')}</h2>
      <p className="fa-note">{t('tasksIntro')}</p>
      {tasks.length === 0 ? <p className="fa-card" data-testid="fa-tasks-empty">{t('tasksEmpty')}</p> : (
        <ul className="fa-list">
          {tasks.map((task) => {
            const done = lastFor(app.items, 'task_done', task.id);
            const report = lastFor(app.items, 'field_report', task.id);
            const bucket = BUCKETS.has(task.bucket) ? t(`buckets.${task.bucket}` as 'buckets.today') : null;
            const state = done
              ? done.status === 'attention' ? t('markedAttention') : done.status === 'sent' ? t('markedSent') : t('markedWaiting')
              : report ? report.status === 'attention' ? t('markedAttention') : report.status === 'sent' ? t('reportSent') : t('reportWaiting')
                : null;
            const closedHere = (done && done.status !== 'attention') || (report && report.status !== 'attention');
            return (
              <li key={task.id} className="fa-item" data-testid="fa-task" data-task-id={task.id} data-status={closedHere ? 'sent' : undefined}>
                <h3 className="fa-item-title">{task.title}</h3>
                <p className="fa-item-sub">{bucket ? `${bucket} · ` : ''}{t('due', { date: task.dueOn })}{task.place ? ` · ${task.place}` : ''}</p>
                {state ? <p className="fa-item-sub" role="status" data-testid="fa-task-state">{state}</p> : null}
                {closedHere ? null : task.formKey ? (
                  canReport
                    ? <a className="fa-btn fa-btn-primary" href={`${base}/report?task=${encodeURIComponent(task.id)}`} data-testid="fa-task-report">{t('sendReport')}</a>
                    : <p className="fa-item-sub">{t('closesByReport')}</p>
                ) : task.canMarkDone && canMarkDone ? (
                  <button type="button" className="fa-btn" disabled={busy === task.id} onClick={() => void markDone(task)} data-testid="fa-task-done">
                    {t('markDone')}
                  </button>
                ) : task.milestone ? <p className="fa-item-sub">{t('closesByMilestone')}</p> : null}
              </li>
            );
          })}
        </ul>
      )}
      <a className="fa-link" href={`/d/${district}/tasks`} data-testid="fa-tasks-card">{t('tasksAll')}</a>
    </section>
  );
}
