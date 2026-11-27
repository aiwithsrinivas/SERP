import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { BENEFICIARY_TYPES, NOT_SUPPLIED, RUN_FILTERS, catalogueFilters, filterCatalogue, schemeLabel } from '@serp/db/schemes';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColFact, ColStats } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import '@/components/dashboard/dashboard.css';
import '@/components/schemes/schemes.css';
import { localName } from '@/lib/names';
import { beneficiaryLabel, categoryLabel, runTone, schemeHref, sectorLabel } from '@/lib/schemes-view';
import { requireSchemes, schemeCatalogue, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('catalogue.title') };
}

type Search = { category?: string; sector?: string; beneficiary?: string; run?: string; q?: string };

/**
 * Scheme catalogue (PORTAL_SCREEN_INVENTORY §2 #14 "Scheme registry"): every scheme of the state master with its
 * category, sector and beneficiary type (or "Not supplied by SERP yet"), and whether this district runs it. Filters are
 * a plain GET form. Needs proj.programme.read; RLS decides the district rows.
 */
// helpKey: schemes.catalogue
export default async function SchemesPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Search> }) {
  const { district } = await params;
  const s = await requireSchemes(district);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Catalogue s={s} district={district} search={await searchParams} />
    </Suspense>
  );
}

async function Catalogue({ s, district, search }: { s: SchemesSession; district: string; search: Search }) {
  const [t, locale, all] = await Promise.all([getTranslations(), getLocale(), schemeCatalogue(s.be, district)]);
  const rows = all.filter((r) => r.record_status === 'active');
  const categories = [...new Set(rows.map((r) => r.category_code))];
  const f = catalogueFilters(search, categories, SECTOR_CODES);
  const shown = filterCatalogue(rows, f);
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const has = (k: string) => t.has(k);
  const districtName = localName(locale, s.overview.district.name_en, s.overview.district.name_te);
  const base = `/d/${district}/schemes`;
  const enabled = rows.filter((r) => r.district_status === 'enabled').length;
  const notSupplied = t('schemes.notSupplied');
  const groupIds = [...new Set(shown.map((r) => r.category_code))];
  const items: CollectionItem[] = shown.map((r, i) => {
    const label = schemeLabel(locale, r);
    const sector = r.sector_code ? sectorLabel(tt, has, r.sector_code) : null;
    const beneficiary = r.beneficiary_type ? beneficiaryLabel(tt, has, r.beneficiary_type) : null;
    const run = <span className="sch-pill" data-tone={runTone(r.district_status)}>{t(`schemes.run.${r.district_status ?? 'none'}`)}</span>;
    return {
      id: r.code,
      group: r.category_code,
      sort: { order: i, name: label, targets: r.target_count },
      card: (
        <ColCard testId="scheme-card" data={{ scheme: r.code, run: r.district_status ?? 'none' }} title={label} href={schemeHref(district, r.code)}
          titleNote={[label !== r.name_en ? r.name_en : null, !r.name_confirmed ? t('schemes.nameTbc') : null].filter(Boolean).join(' · ') || null}
          chips={run}
          meta={<>
            <ColFact label={t('schemes.catalogue.columns.sector')}>{sector ?? <span className="sch-missing">{notSupplied}</span>}</ColFact>
            <ColFact label={t('schemes.catalogue.columns.beneficiary')}>{beneficiary ?? <span className="sch-missing">{notSupplied}</span>}</ColFact>
          </>}
          value={r.target_count} valueNote={t('schemes.catalogue.columns.targets')}
          actions={<>
            <ColAction href={schemeHref(district, r.code)} label={t('schemes.catalogue.openOf', { name: label })}>{t('schemes.catalogue.open')}</ColAction>
            {s.overview.can.targets_set && r.district_status === 'enabled'
              ? <ColAction href={schemeHref(district, r.code, '/targets/new')} label={t('dashboard.board.setTargetOf', { name: label })}>{t('dashboard.board.setTarget')}</ColAction> : null}
          </>} />
      ),
      row: (
        <tr data-scheme={r.code} data-run={r.district_status ?? 'none'}>
          <th scope="row" className="font-medium">
            <Link href={schemeHref(district, r.code)} className="link">{label}</Link>
            {label !== r.name_en ? <span className="block text-xs font-normal text-muted">{r.name_en}</span> : null}
            {!r.name_confirmed ? <span className="block text-xs font-normal text-muted">{t('schemes.nameTbc')}</span> : null}
          </th>
          <td className="text-sm">{categoryLabel(tt, has, r.category_code)}</td>
          <td className="text-sm">{sector ?? <span className="sch-missing">{notSupplied}</span>}</td>
          <td className="text-sm">{beneficiary ?? <span className="sch-missing">{notSupplied}</span>}</td>
          <td>{run}</td>
          <td className="num text-sm tabular">{r.target_count}</td>
        </tr>
      ),
    };
  });
  return (
    <div className="grid gap-5" data-help-key="schemes.catalogue">
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div className="grid gap-1">
          <h1 className="text-2xl font-semibold">{t('schemes.catalogue.title')}</h1>
          <p className="text-sm text-muted">{districtName}</p>
          <p className="max-w-prose text-sm text-muted">{t('schemes.catalogue.intro')}</p>
        </div>
        {s.overview.can.manage_catalogue ? <Link href={`${base}/catalogue`} className="btn btn-ghost">{t('schemes.catalogue.stateView')}</Link> : null}
      </header>

      <p className="text-sm" data-testid="scheme-summary">{t('schemes.catalogue.summary', { n: rows.length, enabled, district: districtName })}</p>

      <form method="get" action={base} className="card grid gap-3 p-4" aria-label={t('schemes.catalogue.filters')}>
        <div className="sch-filters">
          <div className="grid gap-1.5">
            <label htmlFor="f-q" className="text-sm font-medium">{t('schemes.catalogue.search')}</label>
            <input id="f-q" name="q" className="input" defaultValue={f.q} maxLength={80} autoComplete="off" />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="f-category" className="text-sm font-medium">{t('schemes.catalogue.category')}</label>
            <select id="f-category" name="category" className="input" defaultValue={f.category ?? ''}>
              <option value="">{t('schemes.catalogue.allCategories')}</option>
              {categories.map((x) => <option key={x} value={x}>{categoryLabel(tt, has, x)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="f-sector" className="text-sm font-medium">{t('schemes.catalogue.sector')}</label>
            <select id="f-sector" name="sector" className="input" defaultValue={f.sector ?? ''}>
              <option value="">{t('schemes.catalogue.allSectors')}</option>
              {SECTOR_CODES.map((x) => <option key={x} value={x}>{sectorLabel(tt, has, x)}</option>)}
              <option value={NOT_SUPPLIED}>{notSupplied}</option>
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="f-beneficiary" className="text-sm font-medium">{t('schemes.catalogue.beneficiary')}</label>
            <select id="f-beneficiary" name="beneficiary" className="input" defaultValue={f.beneficiary ?? ''}>
              <option value="">{t('schemes.catalogue.allBeneficiaries')}</option>
              {BENEFICIARY_TYPES.map((x) => <option key={x} value={x}>{beneficiaryLabel(tt, has, x)}</option>)}
              <option value={NOT_SUPPLIED}>{notSupplied}</option>
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="f-run" className="text-sm font-medium">{t('schemes.catalogue.run')}</label>
            <select id="f-run" name="run" className="input" defaultValue={f.run}>
              {RUN_FILTERS.map((x) => <option key={x} value={x}>{t(`schemes.catalogue.runOptions.${x}`, { district: districtName })}</option>)}
            </select>
          </div>
        </div>
        <div className="sch-actions">
          <button type="submit" className="btn btn-primary">{t('schemes.catalogue.apply')}</button>
          <Link href={base} className="btn btn-ghost">{t('schemes.catalogue.reset')}</Link>
        </div>
      </form>

      <section className="grid min-w-0 gap-3" aria-labelledby="sch-list">
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <h2 id="sch-list" className="font-semibold">{t('schemes.catalogue.listTitle')}</h2>
          <p className="text-sm text-muted" data-testid="scheme-count">{t('schemes.catalogue.count', { n: shown.length })}</p>
        </div>
        {shown.length === 0 ? (
          <EmptyState title={rows.length === 0 ? t('schemes.catalogue.emptyAll') : t('schemes.catalogue.empty')} />
        ) : (
          <Collection id="schemes" testId="scheme-list" label={t('schemes.catalogue.listTitle')} search={false}
            groups={groupIds.map((g) => ({
              id: g, title: categoryLabel(tt, has, g),
              subtitle: t('schemes.catalogue.groupSummary', { n: shown.filter((r) => r.category_code === g).length, enabled: shown.filter((r) => r.category_code === g && r.district_status === 'enabled').length }),
            }))}
            items={items} pageSize={12} open={groupIds.length <= 2 || f.q ? 'all' : 'first'}
            columns={[
              { label: t('schemes.catalogue.columns.scheme') }, { label: t('schemes.catalogue.columns.category') },
              { label: t('schemes.catalogue.columns.sector') }, { label: t('schemes.catalogue.columns.beneficiary') },
              { label: t('schemes.catalogue.columns.district') }, { label: t('schemes.catalogue.columns.targets'), className: 'num' },
            ]}
            sorts={[
              { id: 'registry', label: t('schemes.catalogue.sortRegistry'), key: 'order', dir: 'asc' },
              { id: 'name', label: t('collection.sortName'), key: 'name', dir: 'asc' },
              { id: 'targets', label: t('schemes.catalogue.sortTargets'), key: 'targets', dir: 'desc' },
            ]}
            stats={<ColStats items={[
              { label: t('schemes.catalogue.stats.schemes'), value: shown.length },
              { label: t('schemes.catalogue.stats.enabled'), value: shown.filter((r) => r.district_status === 'enabled').length },
            ]} />} />
        )}
      </section>
    </div>
  );
}
