import type { Metadata } from 'next';
import { forbidden } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import type { SettingRow } from '@serp/db/settings';
import { Notice } from '@/components/notice';
import { SettingGroups } from '@/components/settings/setting-groups';
import { requireSettings, settingsList } from '@/server/settings';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('settings'))('platformTitle') };
}

/**
 * Platform defaults: the value every district uses unless it has its own. Open only when the database says the user may
 * write a platform default (authz.can_write_setting(key, null): the Platform Super Admin); everyone else gets 403.
 */
// helpKey: core.settings
export default async function PlatformSettingsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSettings(district);
  const t = await getTranslations('settings');
  let rows: SettingRow[];
  try {
    rows = await settingsList(s.be, district);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (!rows.some((r) => r.can_write_platform && r.editable && r.defined)) forbidden();
  return (
    <div className="grid max-w-4xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('platformTitle')}</h1>
        <p className="mt-1 text-sm text-muted">{t('platformIntro')}</p>
      </div>
      <SettingGroups district={district} rows={rows} scope="platform" />
    </div>
  );
}
