import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Kpi } from '@/components/agri/kpi';
import { MKT_PERMISSIONS, PIPELINE, stageTone } from '@/lib/market-view';
import { num } from '@/lib/agri-view';
import { requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('title') };
}

/** Buyer hub overview: lots by state (to check, checked, published, withdrawn), enquiries by stage, buyers and commodities. */
// helpKey: market.hub
export default async function MarketOverviewPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireMarket(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} /></Suspense>;
}

async function Overview({ s, district }: { s: MarketSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const o = s.overview;
  const root = `/d/${district}/market`;
  const canEnquiries = s.permissions.has(MKT_PERMISSIONS.enquiryRead);
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {s.permissions.has(MKT_PERMISSIONS.lotCreate) && o.commodities > 0
            ? <Link href={`${root}/lots/new`} className="btn btn-primary"><Icon name="plus" />{t('lots.new')}</Link> : null}
          {s.permissions.has(MKT_PERMISSIONS.enquiryCreate) && o.commodities > 0
            ? <Link href={`${root}/enquiries/new`} className="btn btn-ghost"><Icon name="plus" />{t('enquiries.new')}</Link> : null}
        </div>
      </div>
      {o.commodities === 0 ? (
        <EmptyState title={t('overview.noCommoditiesTitle')}>
          <p>{s.permissions.has(MKT_PERMISSIONS.commodityManage) ? t('overview.noCommoditiesManage') : t('overview.noCommodities')}</p>
          <p className="mt-2"><Link className="link" href={`${root}/commodities`}>{t('tabs.commodities')}</Link></p>
        </EmptyState>
      ) : null}
      <section className="grid gap-3" aria-labelledby="lots-title">
        <h2 id="lots-title" className="text-lg font-semibold">{t('overview.lots')}</h2>
        {o.lots.total === 0 ? (
          <EmptyState title={t('overview.noLotsTitle')}><p>{t('overview.noLots')}</p></EmptyState>
        ) : (
          <div className="agri-kpi-grid" data-testid="mkt-lot-kpis">
            <Kpi testId="kpi-to-check" label={t('vocab.lotState.to_check')} value={<Link className="link" href={`${root}/lots?state=to_check`}>{num(locale, o.lots.to_check)}</Link>} sub={t('overview.toCheckSub')} />
            <Kpi testId="kpi-checked" label={t('vocab.lotState.checked')} value={<Link className="link" href={`${root}/lots?state=checked`}>{num(locale, o.lots.checked)}</Link>} sub={t('overview.checkedSub')} />
            <Kpi testId="kpi-published" label={t('vocab.lotState.published')} value={<Link className="link" href={`${root}/lots?state=published`}>{num(locale, o.lots.published)}</Link>}
              sub={t('overview.publishedSub', { produce: num(locale, o.lots.produce), product: num(locale, o.lots.product), service: num(locale, o.lots.service) })} />
            <Kpi testId="kpi-withdrawn" label={t('vocab.lotState.withdrawn')} value={<Link className="link" href={`${root}/lots?state=withdrawn`}>{num(locale, o.lots.withdrawn)}</Link>} />
          </div>
        )}
      </section>
      {canEnquiries ? (
        <section className="card grid gap-3 p-4" aria-labelledby="pipeline-title">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 id="pipeline-title" className="font-semibold">{t('overview.pipeline')}</h2>
            <Link className="link text-sm" href={`${root}/enquiries`}>{t('overview.allEnquiries')}</Link>
          </div>
          {o.enquiries.total === 0 ? <p className="text-sm text-muted">{t('overview.noEnquiries')}</p> : (
            <ol className="mkt-pipeline" data-testid="mkt-pipeline">
              {PIPELINE.map((stage) => (
                <li key={stage}>
                  <Link href={`${root}/enquiries?stage=${stage}`} className="mkt-pipeline-step">
                    <span className="pill" data-tone={stageTone(stage)}>{t(`vocab.stage.${stage}`)}</span>
                    <span className="tabular text-lg font-semibold">{num(locale, o.enquiries[stage])}</span>
                  </Link>
                </li>
              ))}
            </ol>
          )}
          {o.enquiries.unchecked > 0 ? <Notice tone="warn">{t('overview.unchecked', { n: num(locale, o.enquiries.unchecked), count: o.enquiries.unchecked })}</Notice> : null}
        </section>
      ) : null}
      <div className="grid gap-3 sm:grid-cols-2">
        {s.permissions.has(MKT_PERMISSIONS.buyerRead) ? (
          <Kpi testId="kpi-buyers" label={t('overview.buyers')} value={<Link className="link" href={`${root}/buyers`}>{num(locale, o.buyers)}</Link>} />
        ) : null}
        <Kpi testId="kpi-commodities" label={t('overview.commodities')} value={<Link className="link" href={`${root}/commodities`}>{num(locale, o.commodities)}</Link>} />
      </div>
      <Notice tone="info">{t('overview.revealNote', { level: t(`vocab.reveal.${o.reveal_level}`) })}</Notice>
      <Notice tone="info">{t('overview.publicNote')}</Notice>
    </div>
  );
}
