import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { SettingGroups } from '@/components/settings/setting-groups';
import type { SettingRow } from '@serp/db/settings';
import type { DistrictSession } from '@/server/session';
import { requireSettings, settingsList } from '@/server/settings';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('settings'))('title') };
}

/**
 * The district's settings, grouped by module: the value in force, whether it is this district's own value or the
 * platform default, who may change it and, where the database allows, the typed editor and "Reset to default".
 */
// helpKey: core.settings
export default async function SettingsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSettings(district);
  const t = await getTranslations('settings');
  return (
    <div className="grid max-w-4xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('intro')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <DistrictSettings s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function DistrictSettings({ s, district }: { s: DistrictSession; district: string }) {
  const t = await getTranslations('settings');
  let rows: SettingRow[];
  try {
    rows = await settingsList(s.be, district);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (rows.length === 0) return <EmptyState title={t('empty')} />;
  return <SettingGroups district={district} rows={rows} scope="district" />;
}
