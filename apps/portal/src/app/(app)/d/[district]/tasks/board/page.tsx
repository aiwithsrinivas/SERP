import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { TASK_BUCKETS } from '@serp/db/work';
import { EmptyState } from '@/components/empty-state';
import { Kpi } from '@/components/agri/kpi';
import { LoadingBlock } from '@/components/loading-block';
import { Collection } from '@/components/collection/collection';
import { ColStats } from '@/components/collection/parts';
import { WorkNotices, ownerLabel, taskColumns, taskItem } from '@/components/work/work-view';
import { num } from '@/lib/agri-view';
import { localName } from '@/lib/names';
import { BOARD_GROUPINGS, boardGrouping, boardKey, matchesTask, workload, type BoardGrouping } from '@/lib/work-view';
import { listTasks, requireTasks, type TaskSession } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('board.title') };
}

type Filters = { by?: string; q?: string; done?: string; error?: string };

/**
 * Team / district board (CORE_FOUNDATION §14.7.1 "Boards"): every task the caller supervises (work.task.read over its place:
 * an APM their mandal, the PD and admins the district), grouped by owner (workload), by mandal or by due bucket, with the
 * escalation queue. 403 without work.task.read.
 */
// helpKey: tasks.board
export default async function BoardPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireTasks(district);
  if (!s.overview.can.read) forbidden();
  return <Suspense fallback={<LoadingBlock />}><Board s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Board({ s, district, f }: { s: TaskSession; district: string; f: Filters }) {
  const [t, locale, all] = await Promise.all([getTranslations('tasks'), getLocale(), listTasks(s.be, district, 'team')]);
  const root = `/d/${district}/tasks`;
  const me = s.session.userId;
  const by: BoardGrouping = boardGrouping(f.by);
  const rows = all.filter((r) => matchesTask(f.q ?? '', r));
  const open = rows.filter((r) => r.status !== 'done' && r.status !== 'cancelled');
  const queue = open.filter((r) => r.escalation_open);
  const total = workload(rows);
  const keys = [...new Set(rows.map((r) => boardKey(r, by)))];
  const title = (key: string): string => {
    if (by === 'bucket') return t(`buckets.${key}`);
    const r = rows.find((x) => boardKey(x, by) === key)!;
    if (by === 'mandal') return r.mandal_id ? localName(locale, r.mandal_name_en ?? '', r.mandal_name_te) : t('fields.districtWide');
    return ownerLabel(t, r, me);
  };
  const ordered = by === 'bucket' ? TASK_BUCKETS.filter((b) => keys.includes(b)) : keys.sort((a, b) => title(a).localeCompare(title(b)));
  const groups = ordered.map((key) => {
    const w = workload(rows.filter((r) => boardKey(r, by) === key));
    return { id: key, title: title(key), subtitle: t('board.workload', { open: w.open, overdue: w.overdue, blocked: w.blocked }) };
  });
  const items = rows.map((r) => taskItem(t, locale, r, root, me, boardKey(r, by)));
  return (
    <div className="grid gap-5">
      <WorkNotices done={f.done} error={f.error} />
      <div>
        <h1 className="text-2xl font-semibold">{t('board.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('board.intro')}</p>
      </div>
      <div className="agri-kpi-grid" data-testid="board-kpis">
        <Kpi testId="kpi-open" label={t('board.open')} value={num(locale, total.open)} />
        <Kpi testId="kpi-board-overdue" label={t('kpi.overdue')} value={num(locale, total.overdue)} />
        <Kpi testId="kpi-blocked" label={t('board.blocked')} value={num(locale, total.blocked)} />
        <Kpi testId="kpi-queue" label={t('board.queue')} value={num(locale, queue.length)} sub={t('board.queueSub')} />
      </div>
      <nav aria-label={t('board.groupBy')} className="subnav" data-testid="board-grouping">
        {BOARD_GROUPINGS.map((g) => (
          <Link key={g} href={`${root}/board?by=${g}`} aria-current={g === by ? 'page' : undefined}>{t(`board.by.${g}`)}</Link>
        ))}
      </nav>
      {queue.length > 0 ? (
        <section className="card grid gap-2 p-4" aria-labelledby="queue-head" data-testid="escalation-queue">
          <h2 id="queue-head" className="text-lg font-semibold">{t('board.queueTitle')}</h2>
          <ul className="grid gap-1 text-sm">
            {queue.map((r) => (
              <li key={r.id}>
                <Link href={`${root}/${r.id}`} className="link">{localName(locale, r.title_en, r.title_te)}</Link>
                {' · '}{t('cards.level', { n: r.escalation_level })}{' · '}{ownerLabel(t, r, me)}
                {r.days_overdue > 0 ? ` · ${t('cards.overdueBy', { n: r.days_overdue })}` : ''}
              </li>
            ))}
          </ul>
        </section>
      ) : null}
      {all.length === 0 ? (
        <EmptyState title={t('board.empty')}><p>{t('board.emptyHint')}</p></EmptyState>
      ) : (
        <div data-testid="team-board">
          <Collection id={`board-${by}`} testId="board" label={t('board.title')} level={2} pageSize={9} open="first" groups={groups} items={items}
            columns={taskColumns(t)} initialQuery={f.q ?? ''}
            sorts={[{ id: 'due', label: t('list.sortDue'), key: 'due', dir: 'asc' as const },
              { id: 'priority', label: t('list.sortPriority'), key: 'priority', dir: 'asc' as const }]} initialSort="due"
            stats={<ColStats items={[{ label: t('board.shown'), value: num(locale, rows.length) }]} />} />
        </div>
      )}
    </div>
  );
}
