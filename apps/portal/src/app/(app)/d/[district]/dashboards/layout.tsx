import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';
import { requireDesigner } from '@/server/dashboard-design';
import '@/components/dashboard-design/designer.css';

/**
 * Dashboard designer (DATABASE_DESIGN §14.1.5; PORTAL_SCREEN_INVENTORY "Dashboard designer"). Opens with
 * dashboard.layout.manage in the district (else 403); whether a layout may be changed is the database's answer per layout
 * (authz.can_design_dashboard: the permission plus the delegated dashboard.customise).
 */
// helpKey: dashboard.designer
export default async function DashboardsLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireDesigner(district);
  return (
    <SectionMessages section="dashboards">
      <div className="grid gap-5" data-help-key="dashboard.designer">{children}</div>
    </SectionMessages>
  );
}
