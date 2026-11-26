'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';

export type ExchangeTab = 'batches' | 'new' | 'templates';

/** Section tabs of the Data Exchange Centre; the server decides which tabs the user's permissions open. */
export function ExchangeNav({ district, tabs }: { district: string; tabs: ExchangeTab[] }) {
  const t = useTranslations('exchange');
  const path = usePathname();
  const root = `/d/${district}/exchange`;
  const href = (tab: ExchangeTab) => (tab === 'batches' ? root : `${root}/${tab}`);
  const current = (tab: ExchangeTab) => (tab === 'batches'
    ? path === root || path.startsWith(`${root}/batches`)
    : path === href(tab) || path.startsWith(`${href(tab)}/`));
  return (
    <nav aria-label={t('tabsLabel')} className="subnav">
      {tabs.map((tab) => <Link key={tab} href={href(tab)} aria-current={current(tab) ? 'page' : undefined}>{t(`tabs.${tab}`)}</Link>)}
    </nav>
  );
}
