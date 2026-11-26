'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';

export interface SectionNavItem {
  href: string;
  label: string;
  /** Current only on exactly this path (overview tabs); otherwise also on sub-paths. */
  exact?: boolean;
}

/** Section or record tabs (CHC, IFC). The server decides which items exist; the current one is marked for AT. */
export function SectionNav({ label, items, testId }: { label: string; items: SectionNavItem[]; testId?: string }) {
  const path = usePathname();
  const current = (i: SectionNavItem) => (i.exact ? path === i.href : path === i.href || path.startsWith(`${i.href}/`));
  return (
    <nav aria-label={label} className="subnav" data-testid={testId}>
      {items.map((i) => (
        <Link key={i.href} href={i.href} aria-current={current(i) ? 'page' : undefined}>{i.label}</Link>
      ))}
    </nav>
  );
}
