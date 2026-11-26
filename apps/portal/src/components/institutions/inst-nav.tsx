'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';

export interface InstNavTab {
  key: string;
  label: string;
  href: string;
}

/** Section tabs of the Institution Registry: Overview and one list per configured type (from inst.institution_types). */
export function InstNav({ district, tabs }: { district: string; tabs: InstNavTab[] }) {
  const t = useTranslations('institutions');
  const path = usePathname();
  const root = `/d/${district}/institutions`;
  const current = (tab: InstNavTab) => (tab.key === 'overview' ? path === root : path === tab.href);
  return (
    <nav aria-label={t('tabsLabel')} className="subnav">
      {tabs.map((tab) => (
        <Link key={tab.key} href={tab.href} aria-current={current(tab) ? 'page' : undefined}>{tab.label}</Link>
      ))}
    </nav>
  );
}
