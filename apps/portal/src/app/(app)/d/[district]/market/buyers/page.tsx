import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColStats } from '@/components/collection/parts';
import { MarketNotices } from '@/components/market/market-bits';
import { matches } from '@/lib/agri-view';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { listBuyers, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('buyers.title') };
}

type Filters = { q?: string; saved?: string };

/** Buyer registry: organisations kept by staff, contacts MASKED (full contact on the record, audited). Needs mkt.buyer.read. */
// helpKey: market.hub
export default async function BuyersPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireMarket(district, MKT_PERMISSIONS.buyerRead);
  return <Suspense fallback={<LoadingBlock />}><Buyers s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Buyers({ s, district, f }: { s: MarketSession; district: string; f: Filters }) {
  const [t, rows] = await Promise.all([getTranslations('market'), listBuyers(s.be, district)]);
  const root = `/d/${district}/market/buyers`;
  const shown = rows.filter((r) => matches(f.q ?? '', r.name, r.place));
  const canEdit = s.permissions.has(MKT_PERMISSIONS.buyerManage);
  // Grouped by the kind of buyer (configuration vocabulary), in order of first appearance.
  const groups = [...new Set(shown.map((r) => r.buyer_type))].map((ty) => ({
    id: ty, title: t(`vocab.buyerType.${ty}`), subtitle: t('buyers.caption', { n: shown.filter((r) => r.buyer_type === ty).length }),
  }));
  const items: CollectionItem[] = shown.map((r) => {
    const contact = [r.contact_phone_masked, r.contact_email_masked].filter(Boolean).join(' · ') || '—';
    const edit = canEdit
      ? <ColAction href={`${root}/${r.id}/edit`} testId="buyer-edit" label={t('shared.editLabel', { title: r.name })}>{t('shared.edit')}</ColAction> : null;
    return {
      id: r.id,
      group: r.buyer_type,
      sort: { name: r.name, enquiries: r.enquiries },
      card: (
        <ColCard testId="buyer-card" title={r.name} href={`${root}/${r.id}`} titleNote={r.place ?? null}
          tone={r.record_status === 'active' ? 'info' : 'muted'}
          chips={r.record_status !== 'active' ? <span className="pill">{t('buyers.inactive')}</span> : null}
          value={t('cards.enquiriesN', { n: r.enquiries })}
          meta={<span data-testid="masked-contact">{t('shared.contact')}: {contact}</span>}
          actions={<><ColAction href={`${root}/${r.id}`} label={t('cards.openOf', { title: r.name })}>{t('cards.open')}</ColAction>{edit}</>} />
      ),
      row: (
        <tr>
          <td>
            <Link className="link font-medium" href={`${root}/${r.id}`}>{r.name}</Link>
            {r.record_status !== 'active' ? <span className="block text-xs text-muted">{t('buyers.inactive')}</span> : null}
          </td>
          <td>{t(`vocab.buyerType.${r.buyer_type}`)}</td>
          <td>{r.place ?? '—'}</td>
          <td className="text-sm">{contact}</td>
          <td className="tabular">{r.enquiries}</td>
          <td>{edit}</td>
        </tr>
      ),
    };
  });
  const columns = [
    { label: t('buyers.fields.name') }, { label: t('buyers.fields.type') }, { label: t('buyers.fields.place') },
    { label: t('shared.contact') }, { label: t('tabs.enquiries') }, { label: t('shared.actions') },
  ];
  return (
    <div className="grid gap-5">
      <MarketNotices saved={f.saved} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('buyers.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('buyers.intro')}</p>
        </div>
        {s.permissions.has(MKT_PERMISSIONS.buyerManage) ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('buyers.new')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={t('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{t('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{t('filters.apply')}</button>
            {f.q ? <Link href={root} className="btn btn-ghost">{t('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? <EmptyState title={t('buyers.empty')}><p>{t('buyers.emptyHint')}</p></EmptyState>
        : shown.length === 0 ? <EmptyState title={t('filters.none')}><p>{t('filters.noneHint')}</p></EmptyState> : (
          <div data-testid="buyer-table">
            <Collection id="market-buyers" testId="buyers" label={t('buyers.title')} level={2} search={false} pageSize={12} open="all"
              groups={groups} items={items} columns={columns}
              sorts={[
                { id: 'name', label: t('cards.sortName'), key: 'name', dir: 'asc' },
                { id: 'enquiries', label: t('cards.sortEnquiries'), key: 'enquiries', dir: 'desc' },
              ]}
              stats={<ColStats items={[{ label: t('cards.buyers'), value: shown.length }]} />} />
          </div>
        )}
    </div>
  );
}
