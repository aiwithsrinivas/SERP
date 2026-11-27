import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { BuyerForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('buyers.new') };
}

/** Add a buyer organisation to the registry. Needs mkt.buyer.manage (else 403). */
// helpKey: market.hub
export default async function NewBuyerPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireMarket(district, MKT_PERMISSIONS.buyerManage);
  const t = await getTranslations('market');
  const back = `/d/${district}/market/buyers`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.buyers') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('buyers.new')}</h1>
      <div className="card p-4"><BuyerForm district={district} item={null} cancelHref={back} /></div>
    </div>
  );
}
