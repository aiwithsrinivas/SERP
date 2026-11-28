import type { ReactNode } from 'react';
import { forbidden } from 'next/navigation';
import { SectionMessages } from '@/components/client-messages';
import { PlatformNav } from '@/components/platform/platform-nav';
import { platformTabs } from '@/lib/platform-view';
import { requireDistrict } from '@/server/session';

/**
 * Platform Control (PLATFORM_CONTROL_INTEGRATIONS_AI §1.1, §1.2, §6; DATABASE_DESIGN §3.5; ADR-26): districts, onboarding,
 * modules per district, feature flags and maintenance mode, under the district shell at /d/{district}/platform. Opens with a
 * platform.* permission (the Super Admin); the Modules tab also with core.module.enable (State Admin, District Admin
 * read-only unless delegated). Every value and every write is decided in the database.
 */
// helpKey: core.platform
export default async function PlatformLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  const tabs = platformTabs(s.permissions);
  if (tabs.length === 0) forbidden();
  return (
    <SectionMessages section="platform">
      <div className="grid gap-5" data-help-key="core.platform">
        <PlatformNav district={district} tabs={tabs} />
        {children}
      </div>
    </SectionMessages>
  );
}
