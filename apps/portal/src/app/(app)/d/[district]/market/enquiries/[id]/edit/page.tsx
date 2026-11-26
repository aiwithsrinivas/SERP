import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { EnquiryForm } from '@/components/market/market-forms';
import { Notice } from '@/components/notice';
import { placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { todayIST } from '@/lib/website-forms';
import { listBuyers, listCommodities, listLots, oneEnquiry, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('enquiry.edit') };
}

/** Change an enquiry. Needs mkt.enquiry.update (else 403). A contact change clears the buyer check. */
// helpKey: market.hub
export default async function EditEnquiryPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryUpdate);
  const [t, locale, e] = await Promise.all([getTranslations('market'), getLocale(), oneEnquiry(s.be, district, id)]);
  if (!e) notFound();
  const [lots, commodities, buyers] = await Promise.all([
    listLots(s.be, district), listCommodities(s.be, true),
    s.permissions.has(MKT_PERMISSIONS.buyerRead) ? listBuyers(s.be, district) : Promise.resolve([]),
  ]);
  const back = `/d/${district}/market/enquiries/${id}`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: e.organisation })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('enquiry.edit')}</h1>
      {e.buyer_checked_at ? <Notice tone="warn">{t('enquiry.editResets')}</Notice> : null}
      <div className="card p-4">
        <EnquiryForm district={district} item={e} commodities={commodities} today={todayIST()} cancelHref={back} presetLotId={null}
          lots={lots.map((l) => ({ id: l.id, label: `${l.code} · ${placeName(locale, l.commodity_name_en, l.commodity_name_te)}` }))}
          buyers={buyers.map((b) => ({ id: b.id, label: b.name }))} />
      </div>
    </div>
  );
}
