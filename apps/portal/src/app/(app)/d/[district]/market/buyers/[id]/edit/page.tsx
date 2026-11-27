import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { BuyerForm } from '@/components/market/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { listBuyers, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('buyers.edit') };
}

/** Change a buyer organisation. Needs mkt.buyer.manage (else 403); empty contact fields keep the stored contact. */
// helpKey: market.hub
export default async function EditBuyerPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireMarket(district, MKT_PERMISSIONS.buyerManage);
  const [t, rows] = await Promise.all([getTranslations('market'), listBuyers(s.be, district, id)]);
  const b = rows[0];
  if (!b) notFound();
  const back = `/d/${district}/market/buyers/${id}`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: b.name })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('buyers.edit')}</h1>
      <div className="card p-4"><BuyerForm district={district} item={b} cancelHref={back} /></div>
    </div>
  );
}
