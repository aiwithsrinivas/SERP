import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { TRUST_LEVELS, indexValues } from '@serp/db/dashboard';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip, ColStats } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import '@/components/dashboard/dashboard.css';
import { breakdownOf, indicatorName, trustTone, valueText } from '@/lib/dashboard-view';
import { figureFilters, updateHref } from '@/lib/figure-forms';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import {
  aggregateRows, dashboardValues, indicators, programmes, requireFigures, type FiguresSession,
} from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.title') };
}

type Search = { scope?: string; category?: string; trust?: string };

/**
 * Aggregate figures (PORTAL_SCREEN_INVENTORY §2 #14 "Aggregate report entry"): the district's figures (or the state's)
 * as cards grouped by indicator group (collection pattern: search, trust and source chips, sort, cards / table), each
 * with its value, source, trust badge and whether the dashboard shows it now. Holders of proj.aggregate.create get
 * *Update* on every district figure (a new row, pre-filled) and *Record a figure*. RLS decides every row.
 */
// helpKey: programmes.figures
export default async function FiguresPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Search> }) {
  const { district } = await params;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Figures s={s} district={district} search={await searchParams} />
    </Suspense>
  );
}

async function Figures({ s, district, search }: { s: FiguresSession; district: string; search: Search }) {
  const scope = figureFilters(search, []).scope;
  // One round: the rows of the chosen scope, the registries and what the dashboard shows now.
  const [t, locale, registry, progs, rows, values] = await Promise.all([
    getTranslations(), getLocale(), indicators(s.be), programmes(s.be), aggregateRows(s.be, district, scope), dashboardValues(s.be, district),
  ]);
  const categories = [...new Set(registry.map((i) => i.category_code))];
  const f = figureFilters(search, categories);
  const byCode = new Map(registry.map((i) => [i.code, i]));
  const progMap = new Map(progs.map((p) => [p.code, p]));
  const index = indexValues(values);
  const districtName = localName(locale, s.home.district.name_en, s.home.district.name_te);
  const crore = t('programmes.units.crore');
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : x);
  const catLabel = (x: string) => (t.has(`programmes.indicatorCategories.${x}`) ? t(`programmes.indicatorCategories.${x}`) : x);
  const base = `/d/${district}/figures`;
  const canUpdate = s.home.can.figures_create;
  const from = `${base}${scope === 'district' ? '' : `?scope=${scope}`}`;
  const sources = [...new Set(rows.map((r) => r.source_system))];

  const items: CollectionItem[] = rows.map((r) => {
    const ind = byCode.get(r.indicator_code);
    const name = indicatorName(locale, ind, r.indicator_code);
    const breakdown = breakdownOf(locale, (k) => t(k), (k) => t.has(k), r, progMap);
    const shown = index.get(r.scope, r.indicator_code, r.programme_code, r.sector_code)?.report_id === r.id;
    const update = canUpdate && r.scope === 'district' ? (
      <ColAction primary testId="update-figure" href={updateHref(district, { indicator: r.indicator_code, programme: r.programme_code, sector: r.sector_code }, from)}
        label={t('dashboard.update.of', { name: [name, breakdown].filter(Boolean).join(' · ') })}>
        {t('dashboard.update.label')}
      </ColAction>
    ) : null;
    const value = valueText(locale, crore, r, ind);
    return {
      id: r.id,
      group: ind?.category_code ?? 'other',
      search: [name, breakdown, r.indicator_code, r.programme_code ?? '', sourceLabel(r.source_system), r.period_label ?? ''].join(' '),
      facets: { trust: r.trust_level, source: r.source_system, shown: shown ? 'shown' : 'other', scope: r.scope },
      sort: { name: `${name} ${breakdown}`, asOf: r.as_of, value: r.value ?? r.achieved_value },
      card: (
        <ColCard testId="figure-card" data={{ trust: r.trust_level, indicator: r.indicator_code, programme: r.programme_code, shown }}
          title={name} titleNote={breakdown || null} href={`${base}/${r.id}`}
          chips={<>
            <span className="trust" data-tone={trustTone(r.trust_level)}>{t(`dashboard.trust.${r.trust_level}`)}</span>
            {shown ? <ColChip tone="ok">{t('programmes.figures.history.shown')}</ColChip> : null}
          </>}
          value={value}
          meta={<>
            <span>{t('programmes.figures.history.asOf', { date: formatDay(locale, r.as_of) })} · {sourceLabel(r.source_system)}</span>
            {r.scope === 'state' && f.scope === 'all' ? <span>{t('programmes.figures.scopes.state')}</span> : null}
            {r.quality_flag ? <span className="flag">{t(`programmes.figures.quality.${r.quality_flag}`)}</span> : null}
          </>}
          actions={<><ColAction href={`${base}/${r.id}`} label={t('programmes.figures.openOf', { name })}>{t('programmes.figures.open')}</ColAction>{update}</>} />
      ),
      row: (
        <tr data-trust={r.trust_level}>
          <th scope="row" className="font-medium">
            <Link href={`${base}/${r.id}`} className="link">{name}</Link>
            {r.scope === 'state' && f.scope === 'all' ? <span className="block text-xs font-normal text-muted">{t('programmes.figures.scopes.state')}</span> : null}
          </th>
          <td className="text-sm">{breakdown}</td>
          <td className="num text-sm">{value}</td>
          <td className="whitespace-nowrap text-sm tabular">{formatDay(locale, r.as_of)}</td>
          <td className="text-sm">
            {sourceLabel(r.source_system)}
            {r.quality_flag ? <span className="block"><span className="flag">{t(`programmes.figures.quality.${r.quality_flag}`)}</span></span> : null}
          </td>
          <td><span className="trust" data-tone={trustTone(r.trust_level)}>{t(`dashboard.trust.${r.trust_level}`)}</span></td>
          {canUpdate ? <td>{update}</td> : null}
        </tr>
      ),
    };
  });
  const groups = [...categories, 'other'].map((cat) => {
    const n = items.filter((i) => i.group === cat).length;
    return { id: cat, title: cat === 'other' ? t('programmes.figures.otherGroup') : catLabel(cat), subtitle: t('programmes.figures.count', { n }) };
  });
  const shownCount = items.filter((i) => i.facets?.shown === 'shown').length;
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div className="grid gap-1">
          <h1 className="text-2xl font-semibold">{t('programmes.figures.title')}</h1>
          <p className="text-sm text-muted">{districtName}</p>
          <p className="max-w-prose text-sm text-muted">{t('programmes.figures.intro')}</p>
        </div>
        {canUpdate ? <Link href={`${base}/new`} className="btn btn-primary">{t('programmes.figures.record')}</Link> : null}
      </header>

      <nav aria-label={t('programmes.figures.scope')} className="seg" data-testid="figure-scope">
        {(['district', 'state', 'all'] as const).map((x) => (
          <Link key={x} href={x === 'district' ? base : `${base}?scope=${x}`} aria-current={x === f.scope ? 'page' : undefined}>
            {t(`programmes.figures.scopes.${x}`)}
          </Link>
        ))}
      </nav>
      <p className="sr-only" data-testid="figure-count">{t('programmes.figures.count', { n: rows.length })}</p>

      <Collection id="figures" testId="figure" label={t('programmes.figures.title')} level={2}
        groups={groups} items={items} pageSize={9} open={f.category ? [f.category] : 'first'}
        initialSelection={f.trust ? { trust: [f.trust] } : {}}
        columns={[
          { label: t('programmes.figures.columns.indicator') }, { label: t('programmes.figures.columns.breakdown') },
          { label: t('programmes.figures.columns.value'), className: 'num' }, { label: t('programmes.figures.columns.asOf') },
          { label: t('programmes.figures.columns.source') }, { label: t('programmes.figures.columns.trust') },
          ...(canUpdate ? [{ label: t('dashboard.table.actions') }] : []),
        ]}
        sorts={[
          { id: 'name', label: t('collection.sortName'), key: 'name', dir: 'asc' },
          { id: 'asOf', label: t('collection.sortNewest'), key: 'asOf', dir: 'desc' },
          { id: 'value', label: t('collection.sortLargest'), key: 'value', dir: 'desc' },
        ]}
        facets={[
          { id: 'trust', label: t('programmes.figures.trust'), options: TRUST_LEVELS.map((x) => ({ value: x, label: t(`dashboard.trust.${x}`) })) },
          { id: 'source', label: t('programmes.figures.columns.source'), options: sources.map((x) => ({ value: x, label: sourceLabel(x) })) },
          { id: 'shown', label: t('programmes.figures.shownFacet'), options: [{ value: 'shown', label: t('programmes.figures.history.shown') }] },
        ]}
        stats={<ColStats items={[
          { label: t('programmes.figures.stats.figures'), value: rows.length },
          { label: t('programmes.figures.history.shown'), value: shownCount },
        ]} />}
        empty={<EmptyState title={rows.length === 0 && f.scope === 'district' ? t('programmes.figures.emptyDistrict', { district: districtName }) : t('programmes.figures.empty')} />} />
    </div>
  );
}
