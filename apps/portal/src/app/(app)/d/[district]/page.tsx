import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { buildNav } from '@serp/module-sdk';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { districtHref, manifests } from '@/lib/nav';
import { requireDistrict } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboard'))('title') };
}

/** District home. Honest empty state: no business module exists yet, so no figure is shown (CLAUDE.md principle 7). */
// helpKey: portal.dashboard
export default async function DistrictDashboard({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  const t = await getTranslations();
  const next = buildNav(manifests, s.permissions).flatMap((g) => g.items).filter((i) => !i.home);
  return (
    <div className="grid gap-6" data-help-key="portal.dashboard">
      <div>
        <h1 className="text-2xl font-semibold">{t('dashboard.title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('dashboard.welcome', { name: s.ctx.user?.full_name ?? s.session.email ?? '' })}</p>
      </div>
      <EmptyState title={t('dashboard.emptyTitle')}>
        <p>{t('dashboard.emptyBody')}</p>
      </EmptyState>
      {next.length > 0 ? (
        <section aria-labelledby="next-title">
          <h2 id="next-title" className="text-base font-semibold">{t('dashboard.next')}</h2>
          <ul className="mt-3 grid gap-3 sm:grid-cols-2">
            {next.map((i) => (
              <li key={i.id}>
                <Link href={districtHref(district, i)} className="card flex items-center gap-3 p-4 hover:bg-surface-raised">
                  <Icon name={i.icon} />
                  <span className="flex-1 font-medium">{t(i.labelKey)}</span>
                  <Icon name="arrow" />
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ) : null}
    </div>
  );
}
