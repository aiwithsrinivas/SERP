import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { TASK_BUCKETS } from '@serp/db/work';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { Kpi } from '@/components/agri/kpi';
import { LoadingBlock } from '@/components/loading-block';
import { Collection } from '@/components/collection/collection';
import { AcknowledgeForm } from '@/components/work/task-actions';
import { WorkNotices, taskColumns, taskItem } from '@/components/work/work-view';
import { num } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { taskTitle } from '@/lib/work-view';
import { inbox, listTasks, requireTasks, type TaskSession } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('title') };
}

/**
 * My tasks (CORE_FOUNDATION §14.7.1 "Boards"): the caller's own tasks (as owner, member of the owner group, watcher or escalation
 * target) grouped Overdue · Due today · This week · Later · Waiting · Blocked · Done, the escalations to them (acknowledge here)
 * and the latest reminders: the in-app inbox (no email or SMS provider exists, OPEN_DECISIONS #39).
 */
// helpKey: tasks.my-tasks
export default async function MyTasksPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district } = await params;
  const s = await requireTasks(district);
  return <Suspense fallback={<LoadingBlock />}><MyTasks s={s} district={district} f={await searchParams} /></Suspense>;
}

async function MyTasks({ s, district, f }: { s: TaskSession; district: string; f: { done?: string; error?: string } }) {
  const [t, tc, locale, rows, box] = await Promise.all([
    getTranslations('tasks'), getTranslations('collection'), getLocale(), listTasks(s.be, district, 'mine'), inbox(s.be, district),
  ]);
  const root = `/d/${district}/tasks`;
  const me = s.session.userId;
  const m = s.overview.mine;
  const escalations = box.filter((b) => b.kind === 'escalation' && !b.acknowledged && b.escalation_id);
  const reminders = box.filter((b) => b.kind === 'reminder');
  const groups = TASK_BUCKETS.filter((b) => rows.some((r) => r.bucket === b)).map((b) => ({
    id: b, title: t(`buckets.${b}`), subtitle: t('list.count', { n: rows.filter((r) => r.bucket === b).length }),
  }));
  const items = rows.map((r) => taskItem(t, locale, r, root, me, r.bucket));
  const sorts = [
    { id: 'due', label: t('list.sortDue'), key: 'due', dir: 'asc' as const },
    { id: 'priority', label: t('list.sortPriority'), key: 'priority', dir: 'asc' as const },
    { id: 'title', label: tc('sortName'), key: 'title', dir: 'asc' as const },
  ];
  return (
    <div className="grid gap-5">
      <WorkNotices done={f.done} error={f.error} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {s.overview.can.create ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('new.title')}</Link> : null}
      </div>
      <div className="agri-kpi-grid" data-testid="task-kpis">
        <Kpi testId="kpi-overdue" label={t('kpi.overdue')} value={num(locale, m.overdue)} sub={t('kpi.overdueSub')} />
        <Kpi testId="kpi-today" label={t('kpi.today')} value={num(locale, m.today)} sub={t('kpi.todaySub')} />
        <Kpi testId="kpi-week" label={t('kpi.week')} value={num(locale, m.week)} sub={t('kpi.weekSub')} />
        <Kpi testId="kpi-escalated" label={t('kpi.escalated')} value={num(locale, m.escalated_to_me)} sub={t('kpi.escalatedSub')} />
      </div>

      {escalations.length > 0 ? (
        <section className="card grid gap-3 p-4" aria-labelledby="esc-head" data-testid="escalated-to-me">
          <h2 id="esc-head" className="text-lg font-semibold">{t('inbox.escalated')}</h2>
          <ul className="grid gap-3">
            {escalations.map((e) => {
              const title = taskTitle(locale, e);
              return (
                <li key={e.escalation_id} className="grid gap-2 border-b border-border-subtle pb-3 last:border-0 last:pb-0">
                  <p className="font-medium"><Link href={`${root}/${e.task_id}`} className="link">{title}</Link></p>
                  <p className="text-sm text-muted">
                    {t('inbox.escalationLine', { level: e.level ?? 1, reason: t(`vocab.reason.${e.reason ?? 'overdue'}`), due: formatDay(locale, e.due_on),
                      owner: e.owner_name ?? t('owner.someone') })}
                  </p>
                  {e.note ? <p className="text-sm">{e.note}</p> : null}
                  <AcknowledgeForm district={district} escalationId={e.escalation_id!} back={root} title={title} />
                </li>
              );
            })}
          </ul>
        </section>
      ) : null}

      {reminders.length > 0 ? (
        <section className="card grid gap-2 p-4" aria-labelledby="rem-head" data-testid="reminders">
          <h2 id="rem-head" className="text-lg font-semibold">{t('inbox.reminders')}</h2>
          <ul className="grid gap-1 text-sm">
            {reminders.slice(0, 10).map((r) => (
              <li key={`${r.task_id}-${r.on_date}`}>
                <Link href={`${root}/${r.task_id}`} className="link">{taskTitle(locale, r)}</Link>
                {' · '}{t(`inbox.reminder.${r.reason ?? 'before'}`, { due: formatDay(locale, r.due_on) })}
                {r.note ? ` · ${r.note}` : ''}
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      {rows.length === 0 ? (
        <EmptyState title={t('list.empty')}><p>{t('list.emptyHint')}</p></EmptyState>
      ) : (
        <div data-testid="my-tasks">
          <Collection id="my-tasks" testId="tasks" label={t('title')} level={2} pageSize={12} open="all" groups={groups} items={items}
            columns={taskColumns(t)} sorts={sorts} initialSort="due" />
        </div>
      )}
    </div>
  );
}
