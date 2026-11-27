import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LotForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { todayIST } from '@/lib/website-forms';
import { mandalOptions } from '@/server/agri-places';
import { listCommodities, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('lots.new') };
}

/** Enter a lot as a draft. Needs mkt.lot.create (else 403); the place list holds only the mandals the user reaches. */
// helpKey: market.hub
export default async function NewLotPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireMarket(district, MKT_PERMISSIONS.lotCreate);
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const [mandals, commodities] = await Promise.all([mandalOptions(s.be, district, locale), listCommodities(s.be)]);
  const back = `/d/${district}/market/lots`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.lots') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('lots.new')}</h1>
      {commodities.length === 0 ? (
        <EmptyState title={t('overview.noCommoditiesTitle')}><p>{t('overview.noCommodities')}</p></EmptyState>
      ) : (
        <div className="card p-4">
          <LotForm district={district} item={null} commodities={commodities} mandals={mandals} villages={[]} placeMandalId={null}
            placeVillageId={null} cancelHref={back} defaultYear={Number(todayIST().slice(0, 4))} />
        </div>
      )}
    </div>
  );
}
