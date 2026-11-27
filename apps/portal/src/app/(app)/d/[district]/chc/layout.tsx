import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { requireChc } from '@/server/chc';
import { SectionMessages } from '@/components/client-messages';

/**
 * Custom Hiring Centres (PORTAL_SCREEN_INVENTORY #9c, slice 1). Needs chc.centre.read in this district (else 403);
 * buttons follow the user's permission codes and the database decides every row and step (DATABASE_DESIGN §14.4.1).
 */
// helpKey: chc.centres
export default async function ChcLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireChc(district);
  const t = await getTranslations('chc');
  const root = `/d/${district}/chc`;
  return (
    <SectionMessages section="chc">
      <div className="grid gap-5" data-help-key="chc.centres">
        <SectionNav label={t('tabsLabel')} items={[
          { href: root, label: t('tabs.overview'), exact: true },
          { href: `${root}/centres`, label: t('tabs.centres') },
        ]} />
        {children}
      </div>
    </SectionMessages>
  );
}
