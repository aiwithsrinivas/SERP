import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { CommodityForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { listCommodities, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('commodities.edit') };
}

/** Change a commodity of the platform register (names, source, order, active). Code and kind are fixed. */
// helpKey: market.hub
export default async function EditCommodityPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireMarket(district, MKT_PERMISSIONS.commodityManage);
  const [t, rows] = await Promise.all([getTranslations('market'), listCommodities(s.be, true)]);
  const c = rows.find((r) => r.id === id);
  if (!c) notFound();
  const back = `/d/${district}/market/commodities`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.commodities') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('commodities.edit')}</h1>
      <div className="card p-4"><CommodityForm district={district} item={c} cancelHref={back} /></div>
    </div>
  );
}
