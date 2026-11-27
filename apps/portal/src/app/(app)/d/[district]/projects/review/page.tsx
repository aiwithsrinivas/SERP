import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColStats } from '@/components/collection/parts';
import { ReviewButtons } from '@/components/projects/proj-actions';
import { ProjNotices } from '@/components/projects/proj-view';
import { formatDay } from '@/lib/names';
import { labelOf, PROJ_PERMISSIONS } from '@/lib/projects-view';
import { requireProjects, reviewQueue, type ProjSession } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('review.title') };
}

/**
 * Updates waiting for review (CORE_FOUNDATION §4, §6): pending events of the district the user may review, never their own
 * (separation of duties, enforced in the database). Needs proj.event.review (else 403).
 */
// helpKey: projects.register
export default async function ReviewPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district } = await params;
  const s = await requireProjects(district, PROJ_PERMISSIONS.eventReview);
  return <Suspense fallback={<LoadingBlock />}><Queue s={s} district={district} q={await searchParams} /></Suspense>;
}

async function Queue({ s, district, q }: { s: ProjSession; district: string; q: { done?: string; error?: string } }) {
  const [t, locale, rows] = await Promise.all([getTranslations('projects'), getLocale(), reviewQueue(s.be, district)]);
  const root = `/d/${district}/projects`;
  // Updates waiting for review, as cards grouped by project (oldest first): a reviewer sees every project at a glance.
  const groups = [...new Map(rows.map((r) => [r.project_id, labelOf(locale, r.project_name_en, r.project_name_te)])).entries()]
    .map(([id, title]) => ({ id, title, subtitle: t('cards.waitingN', { n: rows.filter((r) => r.project_id === id).length }) }));
  const items: CollectionItem[] = rows.map((r) => {
    const subject = r.unit_code ?? r.project_code;
    const what = r.kind === 'status_change'
      ? t('review.move', { from: labelOf(locale, r.from_name_en, r.from_name_te) || '—', to: labelOf(locale, r.to_name_en, r.to_name_te) || r.to_stage || '—' })
      : r.kind === 'handover' ? t('timeline.handover', { from: r.leg_name_en ?? '—', to: r.to_leg_name_en ?? '—' }) : t(`vocab.eventKind.${r.kind}`);
    return {
      id: r.id,
      group: r.project_id,
      search: [what, subject, labelOf(locale, r.project_name_en, r.project_name_te), r.author_name ?? ''].join(' '),
      sort: { at: r.occurred_at },
      card: (
        <ColCard testId="review-card" data={{ event: r.id }} title={what} titleNote={subject} tone="warn"
          href={r.unit_id ? `${root}/${r.project_id}/units/${r.unit_id}` : `${root}/${r.project_id}`}
          meta={<>
            {r.place_name_en ? <span>{labelOf(locale, r.place_name_en, r.place_name_te)}</span> : null}
            <span>{t('timeline.when', { date: formatDay(locale, r.occurred_at), name: r.author_name ?? t('timeline.someone') })}</span>
            {r.reason_code ? <span>{t('timeline.reason', { reason: labelOf(locale, r.reason_name_en, r.reason_name_te) })}</span> : null}
            {r.note ? <span className="whitespace-pre-line text-fg">{r.note}</span> : null}
            {Object.keys(r.quantities).length > 0
              ? <span>{Object.entries(r.quantities).map(([k, v]) => `${k.replaceAll('_', ' ')}: ${v}`).join(' · ')}</span> : null}
          </>}
          actions={<ReviewButtons district={district} id={r.id} back={`${root}/review`} title={`${what} · ${subject}`} />} />
      ),
    };
  });
  return (
    <div className="grid gap-5">
      <ProjNotices done={q.done} error={q.error} />
      <div>
        <h1 className="text-2xl font-semibold">{t('review.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('review.intro')}</p>
      </div>
      {rows.length === 0 ? <EmptyState title={t('review.empty')}><p>{t('review.emptyHint')}</p></EmptyState> : (
        <div data-testid="review-queue">
          <Collection id="review-queue" testId="review" label={t('review.title')} level={2} pageSize={6} open="all" search={rows.length > 6}
            groups={groups} items={items}
            sorts={[
              { id: 'oldest', label: t('cards.sortOldest'), key: 'at', dir: 'asc' },
              { id: 'newest', label: t('cards.sortNewestFirst'), key: 'at', dir: 'desc' },
            ]}
            stats={<ColStats items={[{ label: t('cards.waiting'), value: rows.length }]} />} />
        </div>
      )}
    </div>
  );
}
