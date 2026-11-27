import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { requireMarket } from '@/server/market';
import { SectionMessages } from '@/components/client-messages';

/**
 * Produce and buyers, the buyer hub (PORTAL_SCREEN_INVENTORY #9d, slice 1). Needs mkt.lot.read in this district (else 403);
 * sections and buttons follow the user's permission codes and the database decides every row and step
 * (DATABASE_DESIGN §14.6.1).
 */
// helpKey: market.hub
export default async function MarketLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireMarket(district);
  const t = await getTranslations('market');
  const root = `/d/${district}/market`;
  return (
    <SectionMessages section="market">
      <div className="grid gap-5" data-help-key="market.hub">
        <SectionNav label={t('tabsLabel')} items={[
          { href: root, label: t('tabs.overview'), exact: true },
          { href: `${root}/lots`, label: t('tabs.lots') },
          ...(s.permissions.has(MKT_PERMISSIONS.enquiryRead) ? [{ href: `${root}/enquiries`, label: t('tabs.enquiries') }] : []),
          ...(s.permissions.has(MKT_PERMISSIONS.buyerRead) ? [{ href: `${root}/buyers`, label: t('tabs.buyers') }] : []),
          { href: `${root}/commodities`, label: t('tabs.commodities') },
        ]} />
        {children}
      </div>
    </SectionMessages>
  );
}
