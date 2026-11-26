import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Kpi } from '@/components/agri/kpi';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { CHC_PERMISSIONS, num, placeName, rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { requireChc, type ChcSession } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('title') };
}

/** CHC overview: centres, working vs not-working equipment, hires and revenue this month and this financial year, per mandal. */
// helpKey: chc.centres
export default async function ChcOverviewPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireChc(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} /></Suspense>;
}

async function Overview({ s, district }: { s: ChcSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('chc'), getLocale()]);
  const o = s.overview;
  const root = `/d/${district}/chc`;
  const canCreate = s.permissions.has(CHC_PERMISSIONS.create);
  const add = canCreate ? <Link href={`${root}/centres/new`} className="btn btn-primary"><Icon name="plus" />{t('centres.new')}</Link> : null;
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {add}
      </div>
      {o.centres.total === 0 ? (
        <EmptyState title={t('overview.emptyTitle')}>
          <p>{t('overview.emptyBody')}</p>
        </EmptyState>
      ) : (
        <>
          <div className="agri-kpi-grid" data-testid="chc-kpis">
            <Kpi testId="kpi-centres" label={t('overview.centres')} value={num(locale, o.centres.total)}
              sub={t('overview.centresSub', { operational: num(locale, o.centres.operational), verified: num(locale, o.centres.verified) })} />
            <Kpi testId="kpi-equipment" label={t('overview.working')} value={`${num(locale, o.equipment.working)} / ${num(locale, o.equipment.total)}`}
              sub={t('overview.notWorking', { n: num(locale, o.equipment.not_working) })} />
            <Kpi testId="kpi-month" label={t('overview.month')} value={rupees(locale, o.hires.month.revenue)}
              sub={t('overview.hiresSub', { count: o.hires.month.count, n: num(locale, o.hires.month.count), charges: rupees(locale, o.hires.month.charges) })} />
            <Kpi testId="kpi-year" label={t('overview.year')} value={rupees(locale, o.hires.year.revenue)}
              sub={t('overview.yearSub', { from: formatDay(locale, o.period.fy_start), count: o.hires.year.count, n: num(locale, o.hires.year.count) })} />
          </div>
          <Notice tone="info">{t('overview.figuresNote')}</Notice>
          <div className="grid gap-5 lg:grid-cols-2">
            <section className="card" aria-labelledby="mandal-title">
              <h2 id="mandal-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('overview.byMandal')}</h2>
              <ScrollRegion label={t('overview.byMandal')} card={false}>
                <table className="data-table" data-testid="chc-by-mandal">
                  <thead>
                    <tr>
                      <th scope="col">{t('fields.mandal')}</th>
                      <th scope="col">{t('overview.centres')}</th>
                      <th scope="col">{t('overview.equipment')}</th>
                      <th scope="col">{t('vocab.working.yes')}</th>
                      <th scope="col">{t('vocab.working.no')}</th>
                    </tr>
                  </thead>
                  <tbody>
                    {o.by_mandal.map((m) => (
                      <tr key={m.mandal_id}>
                        <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                          <Link className="link" href={`${root}/centres?mandal=${m.mandal_id}`}>{placeName(locale, m.name_en, m.name_te)}</Link>
                        </th>
                        <td className="tabular">{num(locale, m.centres)}</td>
                        <td className="tabular">{num(locale, m.equipment)}</td>
                        <td className="tabular">{num(locale, m.working)}</td>
                        <td className="tabular">{num(locale, m.equipment - m.working)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </ScrollRegion>
            </section>
            <section className="card grid content-start gap-3 p-4" aria-labelledby="reasons-title">
              <h2 id="reasons-title" className="font-semibold">{t('overview.reasons')}</h2>
              {o.not_working_reasons.length === 0 ? <p className="text-sm text-muted">{t('overview.allWorking')}</p> : (
                <ul className="grid gap-2 text-sm" data-testid="chc-reasons">
                  {o.not_working_reasons.map((r) => (
                    <li key={r.reason ?? 'none'} className="flex justify-between gap-3">
                      <span>{r.reason ? t.has(`vocab.reason.${r.reason}`) ? t(`vocab.reason.${r.reason}`) : r.reason : '—'}</span>
                      <span className="tabular font-semibold">{num(locale, r.n)}</span>
                    </li>
                  ))}
                </ul>
              )}
              <p className="text-xs text-muted">{t('overview.reasonsNote')}</p>
            </section>
          </div>
        </>
      )}
    </div>
  );
}
