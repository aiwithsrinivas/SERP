import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { buildNav } from '@serp/module-sdk';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { DistrictOverviewBody } from '@/components/dashboard/overview';
import { districtHref, manifests, permissionOf } from '@/lib/nav';
import { loadBoardTargets } from '@/server/board';
import { dashboardHome, dashboardValues, indicators, programmes } from '@/server/dashboard';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboard'))('title') };
}

/**
 * District home = the role default dashboard (ROLE_PERMISSION_MATRIX §5). portal.dashboard_home picks the first
 * config.dashboards row whose view permission the user holds in this district (never a role name), with the widgets of its
 * published layout for this district (district variant, else state template; DATABASE_DESIGN §14.1.5). Slice 1 draws the
 * District overview (PD template); every other role keeps the honest empty state (CLAUDE.md principle 7).
 */
// helpKey: portal.dashboard
export default async function DistrictDashboard({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ tab?: string; sort?: string }>;
}) {
  const { district } = await params;
  const s = await requireDistrict(district);
  // Readers of figures get the overview's data in the same round as the home (per-request cache() dedupes the calls
  // the overview makes below), instead of one round for the home and a second for the figures.
  const readsFigures = s.permissions.has(permissionOf('programmes.figures'));
  const [home] = await Promise.all([
    dashboardHome(s.be, district),
    ...(readsFigures ? [dashboardValues(s.be, district), indicators(s.be), programmes(s.be), loadBoardTargets(s.be, district)] : []),
  ]);
  if (home?.dashboard?.template === 'district_overview') {
    return (
      <Suspense fallback={<LoadingBlock />}>
        <DistrictOverviewBody s={s} district={district} districtName_en={home.district.name_en} districtName_te={home.district.name_te}
          dashboard={home.dashboard} can={home.can} search={await searchParams} />
      </Suspense>
    );
  }
  return <NoTemplate s={s} district={district} />;
}

async function NoTemplate({ s, district }: { s: DistrictSession; district: string }) {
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
