import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { indexValues, settingList, type Widget } from '@serp/db/dashboard';
import { effectiveSize, planRuns } from '@serp/db/dashboard-design';
import {
  CreditTable, EntrepreneurSplit, FnhwTable, IndicatorTable, KpiTile, SectorTable, TargetsBoard, TextNote, type Ctx,
} from '@/components/dashboard/widgets';
import { boardParams } from '@/lib/figure-forms';
import { permissionOf } from '@/lib/nav';
import { localName } from '@/lib/names';
import { boardTargets } from '@/server/board';
import { dashboardValues, indicators, programmes } from '@/server/dashboard';
import type { DistrictSession } from '@/server/session';
import '@/components/dashboard-design/designer.css';

/**
 * The District overview body (PD template; DATABASE_DESIGN §14.1.1, §14.1.5), drawn from a list of widgets: the district
 * home passes the published layout for the viewer's district, the designer's live preview passes the version being
 * edited. Consecutive KPI tiles share one tile grid; widgets smaller than the full row share a row (planRuns). With the
 * seeded version 1 this is exactly the page as it was before the designer. Figures, trust badges and source links come
 * from the database as before: the layout only arranges and chooses.
 */
export interface OverviewDashboard {
  key: string;
  name_en: string;
  name_te: string | null;
  widgets: Widget[];
}

// helpKey: dashboard.district_overview
export async function DistrictOverviewBody({ s, district, districtName_en, districtName_te, dashboard, can, search, preview = false }: {
  s: DistrictSession; district: string; districtName_en: string; districtName_te: string | null; dashboard: OverviewDashboard;
  can: { figures_read: boolean; figures_create: boolean }; search: { tab?: string; sort?: string }; preview?: boolean;
}) {
  const [t, locale, values, registry, progs] = await Promise.all([
    getTranslations(), getLocale(), dashboardValues(s.be, district), indicators(s.be), programmes(s.be),
  ]);
  const hasBoard = dashboard.widgets.some((w) => w.kind === 'targets_board');
  const loaded = hasBoard ? await boardTargets(s.be, district, locale, (k, v) => t(k, v)) : undefined;
  // The preview shows what a reader sees: the district targets, without the Set / Change target actions.
  const targets = loaded && preview ? { ...loaded, setHref: null } : loaded;
  const districtName = localName(locale, districtName_en, districtName_te);
  const c: Ctx = {
    t: (key, v) => t(key, v), has: (key) => t.has(key), locale, district, districtName,
    index: indexValues(values), indicators: new Map(registry.map((i) => [i.code, i])), programmes: progs,
    registryHref: !preview && s.permissions.has(permissionOf('institutions.registry')) ? `/d/${district}/institutions` : null,
    canUpdate: !preview && can.figures_create, from: `/d/${district}`,
  };
  const awaiting = !c.index.any('district');
  const boardWidget = dashboard.widgets.find((w) => w.kind === 'targets_board');
  const board = boardParams(search, boardWidget ? settingList(boardWidget.settings, 'programme_categories') : []);
  const runs = planRuns(dashboard.widgets);
  let kpiRun = 0;

  const widget = (w: Widget) => {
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
      case 'indicator_table':
        return <IndicatorTable key={w.seq} c={c} w={w} />;
      case 'text_note':
        return <TextNote key={w.seq} c={c} w={w} />;
      default:
        return null;
    }
  };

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
          {!preview ? (
            <div className="flex flex-wrap gap-3">
              {can.figures_create ? <Link className="btn btn-primary" href={`/d/${district}/figures/new`}>{t('dashboard.awaiting.record')}</Link> : null}
              {can.figures_read ? <Link className="btn btn-ghost" href={`/d/${district}/figures`}>{t('dashboard.awaiting.open')}</Link> : null}
            </div>
          ) : null}
        </section>
      ) : null}

      {runs.map((run, i) => {
        if (run.type === 'kpis') {
          const id = kpiRun === 0 ? 'kpis' : `kpis-${kpiRun + 1}`;
          kpiRun += 1;
          return (
            <section key={`k${i}`} aria-labelledby={id} aria-describedby="trust-legend">
              <h2 id={id} className="sr-only">{t('dashboard.overview.kpis')}</h2>
              <div className="kpi-grid">{run.widgets.map((w) => <KpiTile key={w.seq} c={c} w={w} size={effectiveSize(w)} />)}</div>
            </section>
          );
        }
        if (run.type === 'full') return widget(run.widget);
        return (
          <div key={`r${i}`} className="dd-row">
            {run.widgets.map((w) => <div key={w.seq} className="dd-cell" data-size={effectiveSize(w)}>{widget(w)}</div>)}
          </div>
        );
      })}
    </div>
  );
}
