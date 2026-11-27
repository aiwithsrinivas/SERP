import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LOT_KINDS } from '@serp/db/market';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { LotStatePill, MarketNotices, QuantityText } from '@/components/market/market-bits';
import { matches, placeName } from '@/lib/agri-view';
import { lotState, MKT_PERMISSIONS, monthNames } from '@/lib/market-view';
import { listLots, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('lots.title') };
}

type Filters = { q?: string; state?: string; kind?: string; done?: string };
const STATES = ['to_check', 'checked', 'published', 'withdrawn'] as const;

/** Buyer lots with filters (state, kind, search). RLS: an APM sees the lots of their mandal only. */
// helpKey: market.hub
export default async function LotsPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireMarket(district);
  return <Suspense fallback={<LoadingBlock />}><Lots s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Lots({ s, district, f }: { s: MarketSession; district: string; f: Filters }) {
  const [t, locale, rows] = await Promise.all([getTranslations('market'), getLocale(), listLots(s.be, district)]);
  const root = `/d/${district}/market`;
  const shown = rows.filter((r) => matches(f.q ?? '', r.code, r.commodity_name_en, r.commodity_name_te, r.variety)
    && (!f.state || lotState(r.status, r.verified_at !== null) === f.state)
    && (!f.kind || r.kind === f.kind));
  const filtered = Boolean(f.q || f.state || f.kind);
  return (
    <div className="grid gap-5">
      <MarketNotices done={f.done} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('lots.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('lots.intro')}</p>
        </div>
        {s.permissions.has(MKT_PERMISSIONS.lotCreate) && s.overview.commodities > 0
          ? <Link href={`${root}/lots/new`} className="btn btn-primary"><Icon name="plus" />{t('lots.new')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={t('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{t('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-state" className="text-sm font-medium">{t('lots.state')}</label>
            <select id="flt-state" name="state" className="input" defaultValue={f.state ?? ''}>
              <option value="">{t('filters.all')}</option>
              {STATES.map((v) => <option key={v} value={v}>{t(`vocab.lotState.${v}`)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-kind" className="text-sm font-medium">{t('lot.fields.kind')}</label>
            <select id="flt-kind" name="kind" className="input" defaultValue={f.kind ?? ''}>
              <option value="">{t('filters.all')}</option>
              {LOT_KINDS.map((v) => <option key={v} value={v}>{t(`vocab.kind.${v}`)}</option>)}
            </select>
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{t('filters.apply')}</button>
            {filtered ? <Link href={`${root}/lots`} className="btn btn-ghost">{t('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? (
        <EmptyState title={t('lots.empty')}><p>{t('lots.emptyHint')}</p></EmptyState>
      ) : shown.length === 0 ? (
        <EmptyState title={t('filters.none')}><p>{t('filters.noneHint')}</p></EmptyState>
      ) : (
        <ScrollRegion label={t('lots.title')}>
          <table className="data-table" data-testid="lot-table">
            <caption className="sr-only">{t('lots.caption', { n: shown.length })}</caption>
            <thead>
              <tr>
                <th scope="col">{t('lot.fields.code')}</th>
                <th scope="col">{t('lot.fields.commodity')}</th>
                <th scope="col">{t('lot.fields.quantity')}</th>
                <th scope="col">{t('lot.fields.months')}</th>
                <th scope="col">{t('lot.fields.mandal')}</th>
                <th scope="col">{t('lots.state')}</th>
                <th scope="col">{t('lots.producers')}</th>
              </tr>
            </thead>
            <tbody>
              {shown.map((r) => (
                <tr key={r.id}>
                  <td><Link href={`${root}/lots/${r.id}`} className="link font-medium"><code>{r.code}</code></Link></td>
                  <td>
                    {placeName(locale, r.commodity_name_en, r.commodity_name_te)}
                    <span className="block text-xs text-muted">{t(`vocab.kind.${r.kind}`)}{r.variety ? ` · ${r.variety}` : ''}</span>
                  </td>
                  <td className="tabular"><QuantityText lot={r} /></td>
                  <td>{monthNames(locale, r.months).join(', ')}</td>
                  <td>{placeName(locale, r.mandal_name_en, r.mandal_name_te) || '—'}</td>
                  <td><LotStatePill status={r.status} checked={r.verified_at !== null} /></td>
                  <td className="tabular">{r.producers}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </div>
  );
}
