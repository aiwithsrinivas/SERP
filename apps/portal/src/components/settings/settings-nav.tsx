'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';

export type SettingsTab = 'district' | 'platform' | 'designations' | 'delegation';

/** Section tabs of Settings; the server decides which tabs open (permissions and the database's write answers). */
export function SettingsNav({ district, tabs }: { district: string; tabs: SettingsTab[] }) {
  const t = useTranslations('settings');
  const path = usePathname();
  const root = `/d/${district}/settings`;
  const href = (tab: SettingsTab) => (tab === 'district' ? root : `${root}/${tab}`);
  const current = (tab: SettingsTab) =>
    tab === 'district' ? path === root || path.startsWith(`${root}/key/`) : path === href(tab) || path.startsWith(`${href(tab)}/`);
  return (
    <nav aria-label={t('tabsLabel')} className="subnav">
      {tabs.map((tab) => (
        <Link key={tab} href={href(tab)} aria-current={current(tab) ? 'page' : undefined}>{t(`tabs.${tab}`)}</Link>
      ))}
    </nav>
  );
}
