import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LOT_TABS, MKT_PRODUCER_LINK_ROLE, type LotTab } from '@serp/db/market';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { ProducerAddForm, RemoveWithReason } from '@/components/market/market-actions';
import { MarketHistory, MarketNotices, PublicLotCard } from '@/components/market/market-bits';
import { placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS, tonnes } from '@/lib/market-view';
import { permissionOf } from '@/lib/nav';
import { linkPicker, typeShorts } from '@/server/agri-links';
import { listProducers, lotPreview, marketHistory, oneLot, requireMarket, type MarketSession } from '@/server/market';

const isTab = (v: string): v is LotTab => (LOT_TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string }> }): Promise<Metadata> {
  const { tab } = await params;
  const t = await getTranslations('market');
  return { title: isTab(tab) ? t(`lot.tabs.${tab}`) : t('title') };
}

type Q = { done?: string; error?: string };

/** One tab of a lot: its hidden producers, the public preview, or the history (the layout already checked access). */
// helpKey: market.hub
export default async function LotTabPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string }>; searchParams: Promise<Q>;
}) {
  const { district, id, tab } = await params;
  if (!isTab(tab)) notFound();
  const s = await requireMarket(district);
  const q = await searchParams;
  return (
    <div className="grid gap-5">
      <MarketNotices done={q.done} error={q.error} />
      <Suspense fallback={<LoadingBlock />}>
        {tab === 'producers' ? <Producers s={s} district={district} id={id} />
          : tab === 'preview' ? <Preview s={s} district={district} id={id} />
            : <History s={s} district={district} id={id} />}
      </Suspense>
    </div>
  );
}

interface TabProps { s: MarketSession; district: string; id: string }

async function Producers({ s, district, id }: TabProps) {
  const [t, locale, rows, lot] = await Promise.all([getTranslations('market'), getLocale(), listProducers(s.be, district, id), oneLot(s.be, district, id)]);
  if (!lot) notFound();
  const base = `/d/${district}/market/lots/${id}/producers`;
  const canUpdate = s.permissions.has(MKT_PERMISSIONS.lotUpdate);
  const canOpenRegistry = s.permissions.has(permissionOf('institutions.registry'));
  const shorts = rows.length ? await typeShorts(s.be, locale) : new Map<string, string>();
  const picker = canUpdate
    ? await linkPicker(s.be, district, locale, MKT_PRODUCER_LINK_ROLE, null, t('producers.notVisible')) : null;
  const total = rows.reduce((a, r) => a + (r.share_t ?? 0), 0);
  return (
    <section className="grid gap-4" aria-labelledby="producers-title">
      <div>
        <h2 id="producers-title" className="text-xl font-semibold">{t('lot.tabs.producers')}</h2>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('producers.intro')}</p>
      </div>
      <Notice tone="warn">{t('producers.hiddenNote')}</Notice>
      {rows.length === 0 ? <EmptyState title={t('producers.empty')}><p>{t('producers.emptyHint')}</p></EmptyState> : (
        <ScrollRegion label={t('lot.tabs.producers')}>
          <table className="data-table" data-testid="producer-table">
            <thead>
              <tr>
                <th scope="col">{t('producers.institution')}</th>
                <th scope="col">{t('lot.fields.mandal')}</th>
                <th scope="col">{t('producers.share')}</th>
                <th scope="col">{t('producers.note')}</th>
                <th scope="col">{t('shared.actions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const name = r.name_en ? placeName(locale, r.name_en, r.name_te) : null;
                return (
                  <tr key={r.id}>
                    <td>
                      {name ? (canOpenRegistry ? <Link className="link" href={`/d/${district}/institutions/${r.institution_id}`}>{name}</Link> : name)
                        : <span className="text-muted">{t('producers.notVisible')}</span>}
                      {name && r.type_code ? <span className="pill ml-2 align-middle">{shorts.get(r.type_code) ?? r.type_code}</span> : null}
                      {r.official_code ? <span className="block text-xs text-muted">{r.official_code}</span> : null}
                    </td>
                    <td>{placeName(locale, r.mandal_name_en, r.mandal_name_te) || '—'}</td>
                    <td className="tabular">{r.share_t === null ? '—' : t('quantity.tonnes', { qty: tonnes(locale, r.share_t) })}</td>
                    <td>{r.note ?? '—'}</td>
                    <td>{canUpdate ? <RemoveWithReason kind="producer" district={district} id={r.id} back={base} title={name ?? r.institution_id} /> : '—'}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </ScrollRegion>
      )}
      {rows.length > 1 ? <p className="text-sm text-muted">{t('producers.total', { qty: tonnes(locale, total) })}</p> : null}
      {picker ? <ProducerAddForm district={district} lotId={id} role={MKT_PRODUCER_LINK_ROLE} picker={picker} /> : null}
    </section>
  );
}

async function Preview({ s, district, id }: TabProps) {
  const [t, preview] = await Promise.all([getTranslations('market'), lotPreview(s.be, district, id)]);
  if (!preview) notFound();
  return (
    <section className="grid gap-4" aria-labelledby="pv-title">
      <div>
        <h2 id="pv-title" className="text-xl font-semibold">{t('lot.tabs.preview')}</h2>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('preview.intro')}</p>
      </div>
      <PublicLotCard lot={preview} districtNameEn={s.overview.district.name_en} districtNameTe={s.overview.district.name_te} />
      <Notice tone="info">{t('preview.note', { level: t(`vocab.reveal.${preview.location_level}`) })}</Notice>
    </section>
  );
}

async function History({ s, district, id }: TabProps) {
  const rows = await marketHistory(s.be, district, 'lot', id);
  return <MarketHistory rows={rows} />;
}
