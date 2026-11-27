import type { ReactNode } from 'react';
import { ExchangeNav, type ExchangeTab } from '@/components/exchange/exchange-nav';
import { requireExchange } from '@/server/exchange';
import { SectionMessages } from '@/components/client-messages';

/**
 * Data Exchange Centre (PORTAL_SCREEN_INVENTORY #18, slice 1). Needs exchange.import.read, run or commit in this district
 * (the manifest item's permission; else 403). The database decides every step (DATABASE_DESIGN §9.1).
 */
// helpKey: exchange.centre
export default async function ExchangeLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireExchange(district);
  const tabs: ExchangeTab[] = ['batches'];
  if (s.overview.can.run) tabs.push('new');
  tabs.push('templates');
  return (
    <SectionMessages section="exchange">
      <div className="grid gap-5" data-help-key="exchange.centre">
        <ExchangeNav district={district} tabs={tabs} />
        {children}
      </div>
    </SectionMessages>
  );
}
