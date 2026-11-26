import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { MarketNotices } from '@/components/market/market-bits';
import { placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { listCommodities, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('commodities.title') };
}

/**
 * The commodity register (platform vocabulary, seeded empty: no source lists commodities, OPEN_DECISIONS #144). Everyone in
 * the buyer hub reads it; holders of mkt.commodity.manage (State Admin, Super Admin) add and change entries.
 */
// helpKey: market.hub
export default async function CommoditiesPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ saved?: string }> }) {
  const { district } = await params;
  const s = await requireMarket(district);
  return <Suspense fallback={<LoadingBlock />}><Commodities s={s} district={district} saved={(await searchParams).saved} /></Suspense>;
}

async function Commodities({ s, district, saved }: { s: MarketSession; district: string; saved?: string }) {
  const manage = s.permissions.has(MKT_PERMISSIONS.commodityManage);
  const [t, locale, rows] = await Promise.all([getTranslations('market'), getLocale(), listCommodities(s.be, manage)]);
  const root = `/d/${district}/market/commodities`;
  return (
    <div className="grid gap-5">
      <MarketNotices saved={saved} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('commodities.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('commodities.intro')}</p>
        </div>
        {manage ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('commodities.new')}</Link> : null}
      </div>
      {rows.length === 0 ? (
        <EmptyState title={t('commodities.empty')}><p>{manage ? t('overview.noCommoditiesManage') : t('overview.noCommodities')}</p></EmptyState>
      ) : (
        <ScrollRegion label={t('commodities.title')}>
          <table className="data-table" data-testid="commodity-table">
            <thead>
              <tr>
                <th scope="col">{t('commodities.fields.name')}</th>
                <th scope="col">{t('commodities.fields.code')}</th>
                <th scope="col">{t('commodities.fields.kind')}</th>
                <th scope="col">{t('commodities.fields.source')}</th>
                <th scope="col">{t('tabs.lots')}</th>
                {manage ? <th scope="col">{t('shared.actions')}</th> : null}
              </tr>
            </thead>
            <tbody>
              {rows.map((c) => (
                <tr key={c.id}>
                  <td className="font-medium">{placeName(locale, c.name_en, c.name_te)}
                    {c.record_status !== 'active' ? <span className="block text-xs text-muted">{t('commodities.inactive')}</span> : null}</td>
                  <td><code>{c.code}</code></td>
                  <td>{t(`vocab.kind.${c.kind}`)}</td>
                  <td className="text-sm">{c.source_note ?? '—'}</td>
                  <td className="tabular">{c.lots}</td>
                  {manage ? <td><Link className="btn btn-ghost btn-sm" href={`${root}/${c.id}/edit`} aria-label={t('shared.editLabel', { title: c.name_en })}>{t('shared.edit')}</Link></td> : null}
                </tr>
              ))}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </div>
  );
}
