import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { buildNav } from '@serp/module-sdk';
import { indexValues, settingList, type DashboardHome } from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import {
  CreditTable, EntrepreneurSplit, FnhwTable, KpiTile, SectorTable, TargetsBoard, type Ctx,
} from '@/components/dashboard/widgets';
import { boardParams } from '@/lib/figure-forms';
import { districtHref, manifests, permissionOf } from '@/lib/nav';
import { localName } from '@/lib/names';
import { boardTargets, loadBoardTargets } from '@/server/board';
import { dashboardHome, dashboardValues, indicators, programmes } from '@/server/dashboard';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboard'))('title') };
}

/**
 * District home = the role default dashboard (ROLE_PERMISSION_MATRIX §5). portal.dashboard_home picks the first
 * config.dashboards row whose view permission the user holds in this district (never a role name). Slice 1 draws the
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
        <DistrictOverview s={s} home={home} district={district} search={await searchParams} />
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

// helpKey: dashboard.district_overview
async function DistrictOverview({ s, home, district, search }: {
  s: DistrictSession; home: DashboardHome; district: string; search: { tab?: string; sort?: string };
}) {
  const [t, locale, values, registry, progs] = await Promise.all([
    getTranslations(), getLocale(), dashboardValues(s.be, district), indicators(s.be), programmes(s.be),
  ]);
  const dashboard = home.dashboard!;
  const hasBoard = dashboard.widgets.some((w) => w.kind === 'targets_board');
  const targets = hasBoard ? await boardTargets(s.be, district, locale, (k, v) => t(k, v)) : undefined;
  const districtName = localName(locale, home.district.name_en, home.district.name_te);
  const c: Ctx = {
    t: (key, v) => t(key, v), has: (key) => t.has(key), locale, district, districtName,
    index: indexValues(values), indicators: new Map(registry.map((i) => [i.code, i])), programmes: progs,
    registryHref: s.permissions.has(permissionOf('institutions.registry')) ? `/d/${district}/institutions` : null,
    canUpdate: home.can.figures_create, from: `/d/${district}`,
  };
  const kpis = dashboard.widgets.filter((w) => w.kind === 'kpi');
  const others = dashboard.widgets.filter((w) => w.kind !== 'kpi');
  const awaiting = !c.index.any('district');
  const boardWidget = others.find((w) => w.kind === 'targets_board');
  const board = boardParams(search, boardWidget ? settingList(boardWidget.settings, 'programme_categories') : []);
  return (
    <div className="grid gap-6" data-help-key="dashboard.district_overview" data-dashboard={dashboard.key}>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{localName(locale, dashboard.name_en, dashboard.name_te)}</h1>
        <p className="text-sm text-muted">{t('dashboard.overview.subtitle', { district: districtName })}</p>
        <p className="max-w-prose text-xs text-muted" id="trust-legend">{t('dashboard.overview.trustLegend')}</p>
      </header>

      {awaiting ? (
        <section className="card grid gap-3 p-5" aria-labelledby="awaiting" data-testid="awaiting">
          <h2 id="awaiting" className="text-lg font-semibold">{t('dashboard.awaiting.title', { district: districtName })}</h2>
          <p className="max-w-prose text-sm text-muted">{t('dashboard.awaiting.body')}</p>
          <p className="text-sm text-muted">{t('dashboard.awaiting.stateNote')}</p>
          <div className="flex flex-wrap gap-3">
            {home.can.figures_create ? <Link className="btn btn-primary" href={`/d/${district}/figures/new`}>{t('dashboard.awaiting.record')}</Link> : null}
            {home.can.figures_read ? <Link className="btn btn-ghost" href={`/d/${district}/figures`}>{t('dashboard.awaiting.open')}</Link> : null}
          </div>
        </section>
      ) : null}

      {kpis.length > 0 ? (
        <section aria-labelledby="kpis" aria-describedby="trust-legend">
          <h2 id="kpis" className="sr-only">{t('dashboard.overview.kpis')}</h2>
          <div className="kpi-grid">{kpis.map((w) => <KpiTile key={w.seq} c={c} w={w} />)}</div>
        </section>
      ) : null}

      {others.map((w) => {
        switch (w.kind) {
          case 'targets_board':
            return <TargetsBoard key={w.seq} c={c} w={w} tab={board.tab} sort={board.sort} full={false} {...(targets ? { targets } : {})} />;
          case 'livelihood_sectors':
            return <SectorTable key={w.seq} c={c} w={w} />;
          case 'entrepreneur_split':
            return <EntrepreneurSplit key={w.seq} c={c} w={w} />;
          case 'credit_linkages':
            return <CreditTable key={w.seq} c={c} w={w} />;
          case 'fnhw':
            return <FnhwTable key={w.seq} c={c} w={w} />;
          default:
            return null;
        }
      })}
    </div>
  );
}
