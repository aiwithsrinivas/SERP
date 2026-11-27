import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { closesBySource, type TaskHistoryRow } from '@serp/db/work';
import { ColChip } from '@/components/collection/parts';
import {
  AcknowledgeForm, AssignForm, NudgeForm, RemoveWatcherButton, StatusActions, WatcherForm,
} from '@/components/work/task-actions';
import { BackLink, WorkNotices, ownerLabel, placeLabel } from '@/components/work/work-view';
import { formatDay } from '@/lib/names';
import { priorityTone, statusTone, taskTitle } from '@/lib/work-view';
import { staffOptions } from '@/server/projects-options';
import { oneTask, requireTasks, taskHistory, taskWatchers } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('record.title') };
}

type T = (key: string, values?: Record<string, string | number>) => string;

const dateTime = (locale: string, iso: string) =>
  new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' }).format(new Date(iso));

/** One line of the history in words. */
function historyText(t: T, locale: string, h: TaskHistoryRow): string {
  const who = h.actor_name ?? (h.by_platform ? t('history.platform') : t('owner.someone'));
  switch (h.kind) {
    case 'created': return t('history.created', { who });
    case 'status': return t('history.status', { who, to: t(`vocab.status.${h.to_value ?? 'open'}`) });
    case 'assigned': return t('history.assigned', { who, to: h.to_name ?? (h.to_value?.startsWith('group:') ? t('owner.group', { permission: h.to_value.slice(6) }) : t('owner.someone')) });
    case 'due': return t('history.due', { who, from: h.from_value ? formatDay(locale, h.from_value) : '—', to: h.to_value ? formatDay(locale, h.to_value) : '—' });
    case 'edited': return t('history.edited', { who });
    case 'watcher': return h.to_value ? t('history.watcherAdded', { who, name: h.to_name ?? t('owner.someone') }) : t('history.watcherRemoved', { who, name: h.from_name ?? t('owner.someone') });
    case 'reminded': return t('history.reminded', { who });
    case 'reminder_before': return t('history.reminderBefore', { n: Number(h.to_value ?? 0) });
    case 'reminder_due': return t('history.reminderDue');
    case 'reminder_overdue': return t('history.reminderOverdue', { n: Math.abs(Number(h.to_value ?? 0)) });
    case 'escalation': return t('history.escalation', {
      level: h.level ?? 1, reason: t(`vocab.reason.${h.reason ?? 'overdue'}`),
      to: h.target_names.length > 0 ? h.target_names.map((n) => n ?? t('owner.someone')).join(', ') : t('history.nobody'),
    });
    default: return h.kind;
  }
}

/** A task's record: details, what the caller may do (from the row's can_* columns), watchers and the history. 404 if not visible. */
// helpKey: tasks.my-tasks
export default async function TaskPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireTasks(district);
  const [t, locale, task] = await Promise.all([getTranslations('tasks'), getLocale(), oneTask(s.be, district, id)]);
  if (!task) notFound();
  const [history, watchers, staff] = await Promise.all([
    taskHistory(s.be, district, id), taskWatchers(s.be, district, id),
    task.can_assign || task.can_update ? staffOptions(s.be, district, locale) : Promise.resolve([]),
  ]);
  const f = await searchParams;
  const me = s.session.userId;
  const root = `/d/${district}/tasks`;
  const here = `${root}/${id}`;
  const title = taskTitle(locale, task);
  return (
    <div className="grid gap-5">
      <BackLink href={root} label={t('backTo', { section: t('tabs.mine') })} />
      <WorkNotices done={f.done} error={f.error} />
      <div className="grid gap-1">
        <div className="flex flex-wrap items-center gap-3">
          <h1 className="text-2xl font-semibold">{title}</h1>
          <span data-testid="task-status"><ColChip tone={statusTone(task.status)}>{t(`vocab.status.${task.status}`)}</ColChip></span>
          {task.priority !== 'normal' ? <ColChip tone={priorityTone(task.priority)}>{t(`vocab.priority.${task.priority}`)}</ColChip> : null}
        </div>
        <p className="text-sm text-muted">{t(`vocab.source.${task.source_type}`)}{task.project_code ? ` · ${task.project_code}` : ''}</p>
      </div>

      <div className="grid gap-5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="details-head">
          <h2 id="details-head" className="text-lg font-semibold">{t('record.details')}</h2>
          <dl className="kv" data-testid="task-details">
            <dt>{t('fields.due')}</dt>
            <dd>{formatDay(locale, task.due_on)}{task.days_overdue > 0 ? <> · <span className="pill" data-tone="bad">{t('cards.overdueBy', { n: task.days_overdue })}</span></> : null}</dd>
            <dt>{t('fields.owner')}</dt><dd data-testid="task-owner">{ownerLabel(t, task, me)}</dd>
            <dt>{t('fields.place')}</dt><dd>{placeLabel(t, locale, task)}</dd>
            {task.project_id ? <><dt>{t('fields.project')}</dt>
              <dd><Link href={`/d/${district}/projects/${task.project_id}`} className="link">{task.project_code}</Link></dd></> : null}
            {task.form_key ? <><dt>{t('fields.formKey')}</dt><dd>{t('record.byForm')} (<code>{task.form_key}</code>)</dd></> : null}
            {task.status === 'blocked' ? <><dt>{t('fields.blockedReason')}</dt><dd>{task.blocked_reason}</dd></> : null}
            {task.status_note ? <><dt>{t('fields.note')}</dt><dd>{task.status_note}</dd></> : null}
            {task.completed_at ? <><dt>{t('fields.completed')}</dt>
              <dd>{dateTime(locale, task.completed_at)}{task.completed_by_name ? ` · ${task.completed_by_name}` : ''}
                {task.completed_by_ref ? ` · ${t(task.completed_by_ref.startsWith('field.reports:') ? 'record.byReport' : 'record.byMilestone')}` : ''}</dd></> : null}
            {task.letter_due ? <><dt>{t('fields.letterDue')}</dt><dd>{formatDay(locale, task.letter_due)}</dd></> : null}
            <dt>{t('fields.created')}</dt><dd>{dateTime(locale, task.created_at)}{task.created_by_name ? ` · ${task.created_by_name}` : ''}</dd>
          </dl>
          {task.description ? <p className="whitespace-pre-line text-sm">{task.description}</p> : null}
          {task.checklist.length > 0 ? (
            <ul className="grid gap-1 text-sm" aria-label={t('fields.checklist')}>
              {task.checklist.map((c, i) => <li key={i}>{c.done ? '✓' : '○'} {c.text}</li>)}
            </ul>
          ) : null}
        </section>

        <section className="card grid content-start gap-3 p-4" aria-labelledby="actions-head">
          <h2 id="actions-head" className="text-lg font-semibold">{t('record.actions')}</h2>
          {task.can_status ? (
            <>
              {closesBySource(task) ? <p className="text-sm text-muted">{task.form_key ? t('record.closesByForm') : t('record.closesByMilestone')}</p> : null}
              <StatusActions district={district} id={task.id} rowVersion={task.row_version} status={task.status} title={title}
                canDone={!closesBySource(task)} canCancel={task.can_update} />
            </>
          ) : <p className="text-sm text-muted">{task.status === 'done' || task.status === 'cancelled' ? t('record.closed') : t('record.readOnly')}</p>}
          {task.can_update ? (
            <div className="row-actions">
              <Link href={`${here}/edit`} className="btn btn-ghost btn-sm" data-testid="task-edit">{t('record.edit')}</Link>
              <NudgeForm district={district} taskId={task.id} kind="remind" />
              <NudgeForm district={district} taskId={task.id} kind="escalate" />
            </div>
          ) : null}
          {task.can_assign ? (
            <AssignForm district={district} id={task.id} rowVersion={task.row_version} people={staff} current={task.owner_user_id} />
          ) : null}
        </section>
      </div>

      <section className="card grid gap-3 p-4" aria-labelledby="watch-head" data-testid="task-watchers">
        <h2 id="watch-head" className="text-lg font-semibold">{t('watchers.title')}</h2>
        {watchers.length === 0 ? <p className="text-sm text-muted">{t('watchers.none')}</p> : (
          <ul className="grid gap-2">
            {watchers.map((w) => (
              <li key={w.id} className="flex flex-wrap items-center gap-3 text-sm">
                <span>{w.name ?? t('owner.someone')}{w.note ? ` · ${w.note}` : ''}</span>
                {task.can_update ? <RemoveWatcherButton district={district} taskId={task.id} id={w.id} name={w.name ?? t('owner.someone')} /> : null}
              </li>
            ))}
          </ul>
        )}
        {task.can_update ? <WatcherForm district={district} taskId={task.id} people={staff} /> : null}
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="hist-head" data-testid="task-history">
        <h2 id="hist-head" className="text-lg font-semibold">{t('history.title')}</h2>
        <p className="text-xs text-muted">{t('history.inAppOnly')}</p>
        <ol className="grid gap-3">
          {history.map((h, i) => (
            <li key={`${h.at}-${i}`} className="grid gap-1 border-b border-border-subtle pb-2 last:border-0" data-kind={h.kind}>
              <p className="text-sm">{historyText(t, locale, h)}</p>
              <p className="text-xs text-muted">{dateTime(locale, h.at)}</p>
              {h.note && h.kind !== 'status' ? <p className="text-sm">{h.note}</p> : null}
              {h.kind === 'status' && h.note ? <p className="text-sm">{h.note.startsWith('field.reports:') ? t('record.byReport') : h.note.startsWith('proj.milestones:') ? t('record.byMilestone') : h.note}</p> : null}
              {h.kind === 'escalation' && h.acknowledged_at ? (
                <p className="text-sm text-muted">{t('history.acknowledged', { who: h.acknowledged_by_name ?? t('owner.someone'), at: dateTime(locale, h.acknowledged_at) })}</p>
              ) : null}
              {h.can_acknowledge && h.escalation_id ? <AcknowledgeForm district={district} escalationId={h.escalation_id} back={here} title={title} /> : null}
            </li>
          ))}
        </ol>
      </section>
    </div>
  );
}

