import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import '@/components/dashboard/dashboard.css';
import '@/components/schemes/schemes.css';
import { indicatorName } from '@/lib/dashboard-view';
import { permissionOf } from '@/lib/nav';
import { categoryLabel, schemeHref } from '@/lib/schemes-view';
import { indicators } from '@/server/dashboard';
import { requireSchemes, schemeCatalogue, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('state.title') };
}

/**
 * The state master (CORE_FOUNDATION §12): every scheme of the catalogue, active or not, with which facts are supplied
 * and its measure. Needs proj.programme.manage to open; adding and editing also need the delegated
 * programme.catalogue.manage (the Super Admin always; a State Admin only once delegated). The same rows serve every
 * district: a change here applies statewide.
 */
// helpKey: schemes.catalogue
export default async function StateCataloguePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSchemes(district);
  if (!s.permissions.has(permissionOf('schemes.state'))) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <StateCatalogue s={s} district={district} />
    </Suspense>
  );
}

async function StateCatalogue({ s, district }: { s: SchemesSession; district: string }) {
  const [t, locale, rows, registry] = await Promise.all([getTranslations(), getLocale(), schemeCatalogue(s.be, district), indicators(s.be)]);
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const has = (k: string) => t.has(k);
  const byCode = new Map(registry.map((i) => [i.code, i]));
  const canEdit = s.overview.can.manage_catalogue;
  const categories = [...new Set(rows.map((r) => r.category_code))];
  const supplied = (r: (typeof rows)[number]) => [r.sector_code, r.beneficiary_type, r.funding_source_en, r.eligibility_summary_en].filter(Boolean).length;
  return (
    <div className="grid gap-5" data-help-key="schemes.catalogue">
      <p><Link href={`/d/${district}/schemes`} className="link text-sm">{t('schemes.record.back')}</Link></p>
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div className="grid gap-1">
          <h1 className="text-2xl font-semibold">{t('schemes.state.title')}</h1>
          <p className="max-w-prose text-sm text-muted">{t('schemes.state.intro')}</p>
        </div>
        {canEdit ? <Link href={`/d/${district}/schemes/catalogue/new`} className="btn btn-primary">{t('schemes.state.add')}</Link> : null}
      </header>
      {canEdit ? <Notice tone="warn">{t('schemes.state.statewide')}</Notice> : <Notice tone="info">{t('schemes.state.readOnly')}</Notice>}
      {categories.length === 0 ? <EmptyState title={t('schemes.catalogue.emptyAll')} /> : categories.map((cat) => {
        const list = rows.filter((r) => r.category_code === cat);
        const id = `cat-${cat.replace(/[^a-z0-9]+/g, '-')}`;
        return (
          <section key={cat} className="card min-w-0" aria-labelledby={id}>
            <div className="widget-head">
              <h2 id={id} className="font-semibold">{categoryLabel(tt, has, cat)}</h2>
              <p className="text-sm text-muted">{t('schemes.catalogue.count', { n: list.length })}</p>
            </div>
            <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={id}>
              <table className="data-table" data-testid="state-table">
                <thead>
                  <tr>
                    <th scope="col">{t('schemes.catalogue.columns.scheme')}</th>
                    <th scope="col">{t('schemes.state.columns.code')}</th>
                    <th scope="col">{t('schemes.state.columns.measure')}</th>
                    <th scope="col" className="num">{t('schemes.state.columns.stages')}</th>
                    <th scope="col" className="num">{t('schemes.state.columns.facts')}</th>
                    <th scope="col">{t('schemes.state.columns.status')}</th>
                    {canEdit ? <th scope="col"><span className="sr-only">{t('schemes.state.columns.actions')}</span></th> : null}
                  </tr>
                </thead>
                <tbody>
                  {list.map((r) => (
                    <tr key={r.code} data-scheme={r.code}>
                      <th scope="row" className="font-medium">
                        <Link href={schemeHref(district, r.code)} className="link">{r.name_en}</Link>
                        {r.name_te ? <span className="block text-xs font-normal text-muted" lang="te">{r.name_te}</span> : null}
                      </th>
                      <td className="text-xs tabular">{r.code}</td>
                      <td className="text-sm">{r.measure_indicator_code ? indicatorName(locale, byCode.get(r.measure_indicator_code), r.measure_indicator_code) : <span className="sch-missing">{t('schemes.record.noMeasure')}</span>}</td>
                      <td className="num text-sm tabular">{r.stages.length}</td>
                      <td className="num text-sm tabular">{t('schemes.state.factsOf', { n: supplied(r), of: 4 })}</td>
                      <td className="text-sm">{t(`schemes.state.status.${r.record_status === 'active' ? 'active' : 'inactive'}`)}</td>
                      {canEdit ? <td><Link href={schemeHref(district, r.code, '/edit')} className="link text-sm" aria-label={t('schemes.state.editOf', { name: r.name_en })}>{t('schemes.state.edit')}</Link></td> : null}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>
        );
      })}
    </div>
  );
}
