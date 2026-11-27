import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Kpi } from '@/components/agri/kpi';
import { FieldNotices, ReportStatusChip } from '@/components/field/field-view';
import { num } from '@/lib/agri-view';
import { FIELD_PERMISSIONS, labelOf, periodLabel, whereLine } from '@/lib/field-view';
import { listReports, requireField, type FieldSession } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('title') };
}

/**
 * Field overview (MOBILE_ARCHITECTURE §6.1): visits this month, reports by status, what waits for the user (returned
 * reports, drafts) and, for reviewers, the review queue and how much of it is overdue (core.settings
 * field.report.review_due_days). Counts are what RLS lets the user see.
 */
// helpKey: field.reports
export default async function FieldPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district } = await params;
  const s = await requireField(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} done={(await searchParams).done} /></Suspense>;
}

async function Overview({ s, district, done }: { s: FieldSession; district: string; done?: string }) {
  const [t, locale] = await Promise.all([getTranslations('field'), getLocale()]);
  const o = s.overview;
  const root = `/d/${district}/field`;
  const has = (p: string) => s.permissions.has(p);
  const reporter = has(FIELD_PERMISSIONS.reportCreate);
  const reviewer = has(FIELD_PERMISSIONS.reportVerify);
  const mine = reporter ? await listReports(s.be, district, 'mine') : [];
  const todo = mine.filter((r) => r.status === 'returned' || r.status === 'draft');
  const counts = has(FIELD_PERMISSIONS.reportRead) ? o.reports : o.mine;
  return (
    <div className="grid gap-5">
      <FieldNotices done={done} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {has(FIELD_PERMISSIONS.visitCreate) ? <Link href={`${root}/visits/new`} className="btn btn-ghost"><Icon name="plus" />{t('visits.new')}</Link> : null}
          {reporter ? <Link href={`${root}/reports/new`} className="btn btn-primary"><Icon name="plus" />{t('reports.new')}</Link> : null}
        </div>
      </div>
      <div className="agri-kpi-grid" data-testid="field-kpis">
        <Kpi testId="kpi-visits" label={t('overview.visits')} value={num(locale, o.visits_month)}
          sub={t('overview.visitsSub', { n: num(locale, o.my_visits_month) })} />
        <Kpi testId="kpi-sent" label={t('overview.waiting')} value={num(locale, counts.submitted)} sub={t('overview.waitingSub')} />
        <Kpi testId="kpi-accepted" label={t('overview.accepted')} value={num(locale, counts.accepted)} sub={t('overview.acceptedSub')} />
        <Kpi testId="kpi-returned" label={t('overview.returned')} value={num(locale, counts.returned)} sub={t('overview.returnedSub')} />
        {reviewer ? (
          <Kpi testId="kpi-review" label={t('overview.toReview')} value={num(locale, o.to_review)}
            sub={<>{o.overdue_review > 0 ? <span className="pill" data-tone="bad">{t('overview.overdue', { n: o.overdue_review, days: o.review_due_days })}</span> : null}{' '}
              <Link href={`${root}/review`} className="link">{t('overview.reviewLink')}</Link></>} />
        ) : null}
      </div>
      {reporter ? (
        <section className="card grid gap-3 p-4" aria-labelledby="todo-title">
          <h2 id="todo-title" className="font-semibold">{t('overview.todo')}</h2>
          {todo.length === 0 ? <p className="text-sm text-muted">{t('overview.todoEmpty')}</p> : (
            <ul className="grid gap-2" data-testid="field-todo">
              {todo.map((r) => (
                <li key={r.id} className="fld-todo">
                  <div className="grid gap-0.5">
                    <Link href={`${root}/reports/${r.id}`} className="link font-medium">{labelOf(locale, r.form_title_en, r.form_title_te)}</Link>
                    <span className="text-xs text-muted">{periodLabel(locale, r.period_start, r.period_end)} · {whereLine(locale, r)}</span>
                    {r.status === 'returned' && r.review_note ? <span className="text-sm">{t('record.youAsked', { note: r.review_note })}</span> : null}
                  </div>
                  <div className="flex flex-wrap items-center gap-2">
                    <ReportStatusChip status={r.status} version={r.version} />
                    <Link href={`${root}/reports/${r.id}/edit`} className="btn btn-sm btn-primary">
                      {r.status === 'returned' ? t('overview.fix') : t('overview.continue')}
                    </Link>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </section>
      ) : null}
      {!reporter && !reviewer && o.reports.submitted + o.reports.accepted + o.reports.returned + o.reports.draft === 0 && o.visits_month === 0 ? (
        <EmptyState title={t('overview.empty')}><p>{t('overview.emptyHint')}</p></EmptyState>
      ) : null}
    </div>
  );
}
