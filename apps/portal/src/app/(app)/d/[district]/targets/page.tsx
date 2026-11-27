import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { indexValues, settingList } from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { TargetsBoard, type Ctx } from '@/components/dashboard/widgets';
import { boardParams } from '@/lib/figure-forms';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { boardTargets, loadBoardTargets } from '@/server/board';
import {
  dashboardPage, dashboardValues, indicators, programmes, requireFigures, type FiguresSession,
} from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('targets.title') };
}

/**
 * Strategic-targets board (PORTAL_SCREEN_INVENTORY §2 #12): every farm and non-farm programme of the registry as cards in
 * collapsible groups (collection pattern), identified vs achieved, searchable, filterable by state and trust level,
 * sortable, with a cards / table toggle; each with its trust badge, source row, district target (*Change*) or *Set
 * target*, and *Update* for holders of proj.aggregate.create. What it shows comes from the configured page
 * (config.dashboards placement page, template targets_page); proj.aggregate.read, RLS decides the rows.
 */
// helpKey: programmes.targets
export default async function TargetsPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ tab?: string; sort?: string }>;
}) {
  const { district } = await params;
  const s = await requireFigures(district, permissionOf('programmes.targets'));
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Targets s={s} district={district} search={await searchParams} />
    </Suspense>
  );
}

async function Targets({ s, district, search }: { s: FiguresSession; district: string; search: { tab?: string; sort?: string } }) {
  // One round: the configured page, the figures, both registries and the district targets are independent reads.
  const [t, locale, page, values, registry, progs] = await Promise.all([
    getTranslations(), getLocale(), dashboardPage(s.be, district, 'targets_page'), dashboardValues(s.be, district),
    indicators(s.be), programmes(s.be), loadBoardTargets(s.be, district),
  ]);
  const districtName = localName(locale, s.home.district.name_en, s.home.district.name_te);
  const widget = page?.widgets.find((w) => w.kind === 'targets_board');
  const c: Ctx = {
    t: (key, v) => t(key, v), has: (key) => t.has(key), locale, district, districtName,
    index: indexValues(values), indicators: new Map(registry.map((i) => [i.code, i])), programmes: progs,
    canUpdate: s.home.can.figures_create, from: `/d/${district}/targets`,
  };
  const board = boardParams(search, widget ? settingList(widget.settings, 'programme_categories') : []);
  const targets = await boardTargets(s.be, district, locale, (k, v) => t(k, v));
  return (
    <div className="grid gap-5" data-help-key="programmes.targets">
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{page ? localName(locale, page.name_en, page.name_te) : t('programmes.targets.title')}</h1>
        <p className="text-sm text-muted">{districtName}</p>
        <p className="max-w-prose text-sm text-muted">{t('programmes.targets.intro')}</p>
      </header>
      {widget ? (
        <TargetsBoard c={c} w={widget} tab={board.tab} sort={board.sort} full {...(targets ? { targets } : {})} />
      ) : (
        <EmptyState title={t('dashboard.board.noFigures')} />
      )}
    </div>
  );
}
