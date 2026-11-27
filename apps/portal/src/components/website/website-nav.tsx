'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';

export type WebsiteTab = 'overview' | 'offices' | 'people' | 'pages' | 'updates' | 'products' | 'figures' | 'queue' | 'site';

/** Section tabs of the Website Manager; the server decides which tabs the user's permissions open. */
export function WebsiteNav({ district, tabs }: { district: string; tabs: WebsiteTab[] }) {
  const t = useTranslations('website');
  const path = usePathname();
  const root = `/d/${district}/website`;
  const href = (tab: WebsiteTab) => (tab === 'overview' ? root : `${root}/${tab}`);
  const current = (tab: WebsiteTab) => (tab === 'overview' ? path === root : path === href(tab) || path.startsWith(`${href(tab)}/`));
  return (
    <nav aria-label={t('tabsLabel')} className="subnav">
      {tabs.map((tab) => (
        <Link key={tab} href={href(tab)} aria-current={current(tab) ? 'page' : undefined}>{t(`tabs.${tab}`)}</Link>
      ))}
    </nav>
  );
}
