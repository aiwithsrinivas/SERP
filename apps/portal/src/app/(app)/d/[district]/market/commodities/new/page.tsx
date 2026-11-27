import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { CommodityForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('commodities.new') };
}

/** Add a commodity to the platform register. Needs mkt.commodity.manage (state level; else 403). */
// helpKey: market.hub
export default async function NewCommodityPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireMarket(district, MKT_PERMISSIONS.commodityManage);
  const t = await getTranslations('market');
  const back = `/d/${district}/market/commodities`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.commodities') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('commodities.new')}</h1>
      <div className="card p-4"><CommodityForm district={district} item={null} cancelHref={back} /></div>
    </div>
  );
}
