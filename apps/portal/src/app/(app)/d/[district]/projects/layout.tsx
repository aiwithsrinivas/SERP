import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { requireProjects } from '@/server/projects';
import { SectionMessages } from '@/components/client-messages';

/**
 * Projects (CORE_FOUNDATION §11, project spine slice 1). Needs proj.project.read in this district (else 403); buttons follow
 * the user's permission codes and the database decides every row and step (DATABASE_DESIGN §14.1.2).
 */
// helpKey: projects.register
export default async function ProjectsLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireProjects(district);
  const t = await getTranslations('projects');
  const root = `/d/${district}/projects`;
  const items = [{ href: root, label: t('tabs.projects'), exact: true }];
  if (s.permissions.has(PROJ_PERMISSIONS.eventReview)) {
    items.push({ href: `${root}/review`, label: t('tabs.review', { n: s.overview.pending_reviews }), exact: false });
  }
  return (
    <SectionMessages section="projects">
      <div className="grid gap-5" data-help-key="projects.register">
        <SectionNav label={t('tabsLabel')} items={items} />
        {children}
      </div>
    </SectionMessages>
  );
}
