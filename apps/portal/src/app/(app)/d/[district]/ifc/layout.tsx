import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { requireIfc } from '@/server/ifc';
import { SectionMessages } from '@/components/client-messages';

/**
 * Integrated Farming Clusters (PORTAL_SCREEN_INVENTORY #9c, slice 1). Needs ifc.cluster.read in this district (else 403);
 * buttons follow permission codes and the database decides every row and step (DATABASE_DESIGN §14.5.1).
 */
// helpKey: ifc.clusters
export default async function IfcLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireIfc(district);
  const t = await getTranslations('ifc');
  const root = `/d/${district}/ifc`;
  return (
    <SectionMessages section="ifc">
      <div className="grid gap-5" data-help-key="ifc.clusters">
        <SectionNav label={t('tabsLabel')} items={[
          { href: root, label: t('tabs.overview'), exact: true },
          { href: `${root}/clusters`, label: t('tabs.clusters') },
        ]} />
        {children}
      </div>
    </SectionMessages>
  );
}
