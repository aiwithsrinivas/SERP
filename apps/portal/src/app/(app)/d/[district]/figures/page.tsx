import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { TRUST_LEVELS } from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import '@/components/dashboard/dashboard.css';
import { breakdownOf, indicatorName, trustTone, valueText } from '@/lib/dashboard-view';
import { figureFilters } from '@/lib/figure-forms';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { aggregateRows, indicators, programmes, requireFigures, type FiguresSession } from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.title') };
}

type Search = { scope?: string; category?: string; trust?: string };

/**
 * Aggregate figures (PORTAL_SCREEN_INVENTORY §2 #14 "Aggregate report entry"): the district's figures (or the state's)
 * by indicator and programme, filtered by group and trust level, each with its source and trust badge. Recording needs
 * proj.aggregate.create; RLS decides every row.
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
  const [t, locale, registry, progs] = await Promise.all([getTranslations(), getLocale(), indicators(s.be), programmes(s.be)]);
  const categories = [...new Set(registry.map((i) => i.category_code))];
  const f = figureFilters(search, categories);
  const rows = await aggregateRows(s.be, district, f.scope);
  const byCode = new Map(registry.map((i) => [i.code, i]));
  const progMap = new Map(progs.map((p) => [p.code, p]));
  const shown = rows.filter((r) => (!f.category || byCode.get(r.indicator_code)?.category_code === f.category) && (!f.trust || r.trust_level === f.trust));
  const districtName = localName(locale, s.home.district.name_en, s.home.district.name_te);
  const crore = t('programmes.units.crore');
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : x);
  const catLabel = (x: string) => (t.has(`programmes.indicatorCategories.${x}`) ? t(`programmes.indicatorCategories.${x}`) : x);
  const base = `/d/${district}/figures`;
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div className="grid gap-1">
          <h1 className="text-2xl font-semibold">{t('programmes.figures.title')}</h1>
          <p className="text-sm text-muted">{districtName}</p>
          <p className="max-w-prose text-sm text-muted">{t('programmes.figures.intro')}</p>
        </div>
        {s.home.can.figures_create ? <Link href={`${base}/new`} className="btn btn-primary">{t('programmes.figures.record')}</Link> : null}
      </header>

      <form method="get" action={base} className="card grid gap-3 p-4 sm:grid-cols-4 sm:items-end" aria-label={t('programmes.figures.filters')}>
        <div className="grid gap-1.5">
          <label htmlFor="f-scope" className="text-sm font-medium">{t('programmes.figures.scope')}</label>
          <select id="f-scope" name="scope" className="input" defaultValue={f.scope}>
            {(['district', 'state', 'all'] as const).map((x) => <option key={x} value={x}>{t(`programmes.figures.scopes.${x}`)}</option>)}
          </select>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="f-category" className="text-sm font-medium">{t('programmes.figures.category')}</label>
          <select id="f-category" name="category" className="input" defaultValue={f.category ?? ''}>
            <option value="">{t('programmes.figures.allCategories')}</option>
            {categories.map((x) => <option key={x} value={x}>{catLabel(x)}</option>)}
          </select>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor="f-trust" className="text-sm font-medium">{t('programmes.figures.trust')}</label>
          <select id="f-trust" name="trust" className="input" defaultValue={f.trust ?? ''}>
            <option value="">{t('programmes.figures.allTrust')}</option>
            {TRUST_LEVELS.map((x) => <option key={x} value={x}>{t(`dashboard.trust.${x}`)}</option>)}
          </select>
        </div>
        <div className="flex flex-wrap gap-2">
          <button type="submit" className="btn btn-primary">{t('programmes.figures.apply')}</button>
          <Link href={base} className="btn btn-ghost">{t('programmes.figures.reset')}</Link>
        </div>
      </form>

      <section className="card min-w-0" aria-labelledby="fig-list">
        <div className="widget-head">
          <h2 id="fig-list" className="font-semibold">{t(`programmes.figures.scopes.${f.scope}`)}</h2>
          <p className="text-sm text-muted" data-testid="figure-count">{t('programmes.figures.count', { n: shown.length })}</p>
        </div>
        {shown.length === 0 ? (
          <div className="p-4">
            <EmptyState title={rows.length === 0 && f.scope === 'district' ? t('programmes.figures.emptyDistrict', { district: districtName }) : t('programmes.figures.empty')} />
          </div>
        ) : (
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="fig-list">
            <table className="data-table" data-testid="figure-table">
              <thead>
                <tr>
                  <th scope="col">{t('programmes.figures.columns.indicator')}</th>
                  <th scope="col">{t('programmes.figures.columns.breakdown')}</th>
                  <th scope="col" className="num">{t('programmes.figures.columns.value')}</th>
                  <th scope="col">{t('programmes.figures.columns.asOf')}</th>
                  <th scope="col">{t('programmes.figures.columns.source')}</th>
                  <th scope="col">{t('programmes.figures.columns.trust')}</th>
                </tr>
              </thead>
              <tbody>
                {shown.map((r) => {
                  const ind = byCode.get(r.indicator_code);
                  const name = indicatorName(locale, ind, r.indicator_code);
                  const breakdown = breakdownOf(locale, (k) => t(k), (k) => t.has(k), r, progMap);
                  return (
                    <tr key={r.id} data-trust={r.trust_level}>
                      <th scope="row" className="font-medium">
                        <Link href={`${base}/${r.id}`} className="link">{name}</Link>
                        {r.scope === 'state' && f.scope === 'all' ? <span className="block text-xs font-normal text-muted">{t('programmes.figures.scopes.state')}</span> : null}
                      </th>
                      <td className="text-sm">{breakdown}</td>
                      <td className="num text-sm">{valueText(locale, crore, r, ind)}</td>
                      <td className="whitespace-nowrap text-sm tabular">{formatDay(locale, r.as_of)}</td>
                      <td className="text-sm">
                        {sourceLabel(r.source_system)}
                        {r.quality_flag ? <span className="block"><span className="flag">{t(`programmes.figures.quality.${r.quality_flag}`)}</span></span> : null}
                      </td>
                      <td><span className="trust" data-tone={trustTone(r.trust_level)}>{t(`dashboard.trust.${r.trust_level}`)}</span></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}
