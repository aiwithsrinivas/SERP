import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { requireEntrepreneurs } from '@/server/projects';
import { SectionMessages } from '@/components/client-messages';

/**
 * Women entrepreneurs (PORTAL_SCREEN_INVENTORY #12, project spine slice 1): the pipeline of individual-enterprise units of
 * the project-type templates that have them (configuration, not a code). Needs proj.unit.read in this district (else 403).
 */
// helpKey: entrepreneurs.pipeline
export default async function EntrepreneursLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireEntrepreneurs(district);
  const t = await getTranslations('entrepreneurs');
  const root = `/d/${district}/entrepreneurs`;
  const items = [{ href: root, label: t('tabs.pipeline'), exact: true }];
  if (s.permissions.has(PROJ_PERMISSIONS.unitCreate)) items.push({ href: `${root}/new`, label: t('tabs.add'), exact: true });
  return (
    <SectionMessages section="entrepreneurs">
      <div className="grid gap-5" data-help-key="entrepreneurs.pipeline">
        <SectionNav label={t('tabsLabel')} items={items} />
        {children}
      </div>
    </SectionMessages>
  );
}
