import type { ReactNode } from 'react';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { SectionNav } from '@/components/agri/section-nav';
import { TrustChip } from '@/components/agri/trust-chip';
import { LotStatePill } from '@/components/market/market-bits';
import { oneLot, requireMarket } from '@/server/market';

/** A lot's record: code, state and trust, and the record tabs. Not visible to the user (RLS) = 404. */
// helpKey: market.hub
export default async function LotLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireMarket(district);
  const [t, lot] = await Promise.all([getTranslations('market'), oneLot(s.be, district, id)]);
  if (!lot) notFound();
  const base = `/d/${district}/market/lots/${id}`;
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm">
        <Link href={`/d/${district}/market/lots`} className="link">{t('backTo', { section: t('tabs.lots') })}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold break-all"><code>{lot.code}</code></h1>
        <LotStatePill status={lot.status} checked={lot.verified_at !== null} />
        <TrustChip level={lot.trust_level} label={t(`trust.${lot.trust_level}`)} />
      </div>
      <SectionNav label={t('lot.tabsLabel')} testId="lot-tabs" items={[
        { href: base, label: t('lot.tabs.overview'), exact: true },
        { href: `${base}/producers`, label: t('lot.tabs.producers') },
        { href: `${base}/preview`, label: t('lot.tabs.preview') },
        { href: `${base}/history`, label: t('lot.tabs.history') },
      ]} />
      {children}
    </div>
  );
}
