import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { EmptyState } from '@/components/empty-state';
import { EnquiryForm } from '@/components/market/market-forms';
import { placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { todayIST } from '@/lib/website-forms';
import { listBuyers, listCommodities, listLots, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('enquiries.new') };
}

/** Enter an enquiry the DRDA received (staff only; there is no public enquiry form). Needs mkt.enquiry.create (else 403). */
// helpKey: market.hub
export default async function NewEnquiryPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ lot?: string }> }) {
  const { district } = await params;
  const { lot } = await searchParams;
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryCreate);
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const [lots, commodities, buyers] = await Promise.all([
    listLots(s.be, district), listCommodities(s.be),
    s.permissions.has(MKT_PERMISSIONS.buyerRead) ? listBuyers(s.be, district) : Promise.resolve([]),
  ]);
  const back = `/d/${district}/market/enquiries`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.enquiries') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('enquiries.new')}</h1>
      {commodities.length === 0 ? <EmptyState title={t('overview.noCommoditiesTitle')}><p>{t('overview.noCommodities')}</p></EmptyState> : (
        <div className="card p-4">
          <EnquiryForm district={district} item={null} commodities={commodities} today={todayIST()} cancelHref={back}
            presetLotId={lot && uuidSchema.safeParse(lot).success ? lot : null}
            lots={lots.map((l) => ({ id: l.id, label: `${l.code} · ${placeName(locale, l.commodity_name_en, l.commodity_name_te)}` }))}
            buyers={buyers.filter((b) => b.record_status === 'active').map((b) => ({ id: b.id, label: b.name }))} />
        </div>
      )}
    </div>
  );
}
