import type { ReactNode } from 'react';
import { forbidden } from 'next/navigation';
import { SectionMessages } from '@/components/client-messages';
import { SettingsNav, type SettingsTab } from '@/components/settings/settings-nav';
import { permissionOf } from '@/lib/nav';
import { PLATFORM_PERMISSIONS } from '@/lib/platform-view';
import { requireDistrict } from '@/server/session';
import { canSeeDelegation, settingsList } from '@/server/settings';

/**
 * Settings (DATABASE_DESIGN §7.1-§7.3; PORTAL_SCREEN_INVENTORY "Settings", "Platform Control → Delegation"). Opens with
 * core.setting.read (Settings, Designations) or core.delegation.read (Delegation); the Platform defaults tab appears only
 * when the database says the user may write a platform default. Every value and every write is decided in the database.
 */
// helpKey: core.settings
export default async function SettingsLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  const settings = s.permissions.has(permissionOf('core.settings'));
  const delegation = canSeeDelegation(s);
  if (!settings && !delegation) forbidden();
  let platform = false;
  if (settings) {
    try {
      platform = (await settingsList(s.be, district)).some((r) => r.can_write_platform && r.editable && r.defined);
    } catch {
      platform = false; // the page itself shows the error state
    }
  }
  const tabs: SettingsTab[] = [];
  if (settings) tabs.push('district');
  if (platform) tabs.push('platform');
  if (settings) tabs.push('designations');
  if (delegation) tabs.push('delegation');
  if (s.permissions.has(PLATFORM_PERMISSIONS.modulesDistrict)) tabs.push('modules');
  return (
    <SectionMessages section="settings">
      <div className="grid gap-5" data-help-key="core.settings">
        <SettingsNav district={district} tabs={tabs} />
        {children}
      </div>
    </SectionMessages>
  );
}
