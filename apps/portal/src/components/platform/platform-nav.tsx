'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';
import type { PlatformTab } from '@/lib/platform-view';

/** Section tabs of Platform Control; the server decides which tabs open (permission codes, never role names). */
export function PlatformNav({ district, tabs }: { district: string; tabs: PlatformTab[] }) {
  const t = useTranslations('platform');
  const path = usePathname();
  const root = `/d/${district}/platform`;
  const href = (tab: PlatformTab) => (tab === 'overview' ? root : `${root}/${tab}`);
  const current = (tab: PlatformTab) => (tab === 'overview' ? path === root : path === href(tab) || path.startsWith(`${href(tab)}/`));
  return (
    <nav aria-label={t('tabsLabel')} className="subnav">
      {tabs.map((tab) => (
        <Link key={tab} href={href(tab)} aria-current={current(tab) ? 'page' : undefined}>{t(`tabs.${tab}`)}</Link>
      ))}
    </nav>
  );
}
