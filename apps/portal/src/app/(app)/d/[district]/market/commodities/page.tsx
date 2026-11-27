import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColStats } from '@/components/collection/parts';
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
  // Grouped by kind (produce, product, service). No detail page: the card's only link is Change, for the register's managers.
  const kinds = [...new Set(rows.map((c) => c.kind))];
  const groups = kinds.map((k) => ({ id: k, title: t(`vocab.kind.${k}`), subtitle: t('cards.entries', { n: rows.filter((c) => c.kind === k).length }) }));
  const items: CollectionItem[] = rows.map((c) => {
    const name = placeName(locale, c.name_en, c.name_te);
    const edit = manage
      ? <ColAction href={`${root}/${c.id}/edit`} testId="commodity-edit" label={t('shared.editLabel', { title: c.name_en })}>{t('shared.edit')}</ColAction> : null;
    return {
      id: c.id,
      group: c.kind,
      search: [c.name_en, c.name_te ?? '', c.code].join(' '),
      sort: { name, lots: c.lots },
      card: (
        <ColCard testId="commodity-card" title={name} titleNote={c.code} tone={c.record_status === 'active' ? 'ok' : 'muted'}
          chips={c.record_status !== 'active' ? <span className="pill">{t('commodities.inactive')}</span> : null}
          value={t('cards.lotsN', { n: c.lots })}
          meta={c.source_note ? <span>{t('commodities.fields.source')}: {c.source_note}</span> : null}
          actions={edit} />
      ),
      row: (
        <tr>
          <td className="font-medium">{name}
            {c.record_status !== 'active' ? <span className="block text-xs text-muted">{t('commodities.inactive')}</span> : null}</td>
          <td><code>{c.code}</code></td>
          <td>{t(`vocab.kind.${c.kind}`)}</td>
          <td className="text-sm">{c.source_note ?? '—'}</td>
          <td className="tabular">{c.lots}</td>
          {manage ? <td>{edit}</td> : null}
        </tr>
      ),
    };
  });
  const columns = [
    { label: t('commodities.fields.name') }, { label: t('commodities.fields.code') }, { label: t('commodities.fields.kind') },
    { label: t('commodities.fields.source') }, { label: t('tabs.lots') }, ...(manage ? [{ label: t('shared.actions') }] : []),
  ];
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
        <div data-testid="commodity-table">
          <Collection id="market-commodities" testId="commodities" label={t('commodities.title')} level={2} pageSize={12} open="all"
            search={rows.length > 12} groups={groups} items={items} columns={columns}
            sorts={[
              { id: 'name', label: t('cards.sortName'), key: 'name', dir: 'asc' },
              { id: 'lots', label: t('cards.sortLots'), key: 'lots', dir: 'desc' },
            ]}
            stats={<ColStats items={[{ label: t('commodities.title'), value: rows.length }]} />} />
        </div>
      )}
    </div>
  );
}
