import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { Notice } from '@/components/notice';
import { LotForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { listCommodities, oneLot, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('lot.edit') };
}

/** Change a draft or withdrawn lot. Needs mkt.lot.update (else 403); a published lot is withdrawn first; saving clears the check. */
// helpKey: market.hub
export default async function EditLotPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireMarket(district, MKT_PERMISSIONS.lotUpdate);
  const [t, locale, lot] = await Promise.all([getTranslations('market'), getLocale(), oneLot(s.be, district, id)]);
  if (!lot) notFound();
  const back = `/d/${district}/market/lots/${id}`;
  if (lot.status === 'published') {
    return <section className="card grid max-w-5xl gap-4 p-4"><h2 className="font-semibold">{t('lot.edit')}</h2><Notice tone="warn">{t('lot.publishedNote')}</Notice></section>;
  }
  const [mandals, villages, commodities] = await Promise.all([
    mandalOptions(s.be, district, locale), villageOptions(s.be, district, lot.mandal_id, locale), listCommodities(s.be, true),
  ]);
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('lot.edit')}</h2>
      {lot.verified_at ? <Notice tone="warn">{t('lot.editResets')}</Notice> : null}
      <LotForm district={district} item={lot} commodities={commodities} mandals={mandals} villages={villages} placeMandalId={lot.mandal_id}
        placeVillageId={lot.place_level === 'village' ? lot.geo_unit_id : null} cancelHref={back} defaultYear={lot.season_year} />
    </section>
  );
}
