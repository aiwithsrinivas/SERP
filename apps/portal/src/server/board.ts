import 'server-only';
import { cache } from 'react';
import type { BoardTargets } from '@/components/dashboard/widgets';
import { formatFigure } from '@/lib/dashboard-view';
import { schemeHref } from '@/lib/schemes-view';
import type { Backend } from './backend';
import { schemeOverview, schemeTargets } from './schemes';

type T = (key: string, values?: Record<string, string | number>) => string;

/**
 * The scheme overview and the district's targets, read in ONE round (both calls in parallel; the year is filtered
 * afterwards) and memoised per request, so a page can start it together with its other reads.
 */
export const loadBoardTargets = cache(async (be: Backend, district: string) => {
  const [overview, rows] = await Promise.all([schemeOverview(be, district), schemeTargets(be, district).catch(() => [])]);
  return { overview, rows };
});

/**
 * District targets of the current financial year (whole year, district level) for the strategic-targets board, when the
 * viewer may read targets (scheme catalogue slice 1, DATABASE_DESIGN §14.1.3). Each card links to its target record
 * (*Change*), or offers *Set target* to holders of proj.target.set.
 */
export async function boardTargets(be: Backend, district: string, locale: string, t: T): Promise<BoardTargets | undefined> {
  const { overview, rows } = await loadBoardTargets(be, district);
  if (!overview?.can.targets_read) return undefined;
  const year = rows.filter((x) => x.financial_year === overview.financial_year && x.geo_unit_id === null && x.quarter === null);
  return {
    heading: t('schemes.board.target', { fy: overview.financial_year }),
    byProgramme: new Map(year.map((x) => [x.programme_code, {
      text: formatFigure(x.target_value, x.unit, locale, t('programmes.units.crore')), trust: x.trust_level,
      href: schemeHref(district, x.programme_code, `/targets/${x.id}`),
    }])),
    setHref: overview.can.targets_set
      ? (code: string) => schemeHref(district, code, `/targets/new?fy=${encodeURIComponent(overview.financial_year)}`)
      : null,
  };
}
