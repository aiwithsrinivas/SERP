import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden, notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { BENEFICIARY_TYPES } from '@serp/db/schemes';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { CatalogueForm } from '@/components/schemes/scheme-forms';
import { indicatorName } from '@/lib/dashboard-view';
import { isSchemeCode } from '@/lib/scheme-forms';
import { beneficiaryLabel, categoryLabel, schemeHref, sectorLabel } from '@/lib/schemes-view';
import { indicators } from '@/server/dashboard';
import { requireSchemes, schemeCatalogue, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('state.editTitle') };
}

/**
 * Change a scheme in the state master: names and catalogue facts (each fact with its source; unknown stays empty and
 * shows "Not supplied by SERP yet"), and the measure that gives targets their unit and achievement. Needs the delegated
 * catalogue power (403 otherwise). The change applies to every district.
 */
// helpKey: schemes.catalogue
export default async function EditSchemePage({ params }: { params: Promise<{ district: string; code: string }> }) {
  const { district, code: rawCode } = await params;
  const code = decodeURIComponent(rawCode);
  const s = await requireSchemes(district);
  if (!isSchemeCode(code)) notFound();
  if (!s.overview.can.manage_catalogue) forbidden();
  // A real 404 for a code that is not in the catalogue (before streaming starts; the result is cached for the page).
  if (!(await schemeCatalogue(s.be, district, code))[0]) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <EditScheme s={s} district={district} code={code} />
    </Suspense>
  );
}

async function EditScheme({ s, district, code }: { s: SchemesSession; district: string; code: string }) {
  const [t, locale, rows, registry] = await Promise.all([getTranslations(), getLocale(), schemeCatalogue(s.be, district, code), indicators(s.be)]);
  const r = rows[0];
  if (!r) notFound();
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const has = (k: string) => t.has(k);
  return (
    <div className="grid gap-5" data-help-key="schemes.catalogue">
      <p><Link href={schemeHref(district, code)} className="link text-sm">{t('schemes.targets.backToScheme')}</Link></p>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{t('schemes.state.editHeading', { name: r.name_en })}</h1>
        <p className="text-sm text-muted">{categoryLabel(tt, has, r.category_code)} · <span className="tabular">{r.code}</span></p>
      </header>
      <Notice tone="warn">{t('schemes.state.statewide')}</Notice>
      <section className="card p-4" aria-label={t('schemes.state.editTitle')}>
        <CatalogueForm district={district}
          values={{
            code: r.code, rowVersion: r.row_version, nameEn: r.name_en, nameTe: r.name_te, fullNameEn: r.full_name_en,
            nameConfirmed: r.name_confirmed, sectorCode: r.sector_code, beneficiaryType: r.beneficiary_type,
            fundingSourceEn: r.funding_source_en, eligibilityEn: r.eligibility_summary_en, eligibilityTe: r.eligibility_summary_te,
            factsSourceEn: r.facts_source_en, measureIndicatorCode: r.measure_indicator_code,
          }}
          categories={[]}
          sectors={SECTOR_CODES.map((x) => ({ value: x, label: sectorLabel(tt, has, x) }))}
          beneficiaries={BENEFICIARY_TYPES.map((x) => ({ value: x, label: beneficiaryLabel(tt, has, x) }))}
          measures={registry.filter((i) => i.dimension === 'programme').map((i) => ({ value: i.code, label: indicatorName(locale, i) }))} />
      </section>
    </div>
  );
}
