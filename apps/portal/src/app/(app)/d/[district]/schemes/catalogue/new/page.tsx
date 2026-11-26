import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { BENEFICIARY_TYPES } from '@serp/db/schemes';
import { LoadingBlock } from '@/components/loading-block';
import { CatalogueForm } from '@/components/schemes/scheme-forms';
import { indicatorName } from '@/lib/dashboard-view';
import { beneficiaryLabel, categoryLabel, sectorLabel } from '@/lib/schemes-view';
import { indicators } from '@/server/dashboard';
import { requireSchemes, schemeCatalogue, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('state.addTitle') };
}

/**
 * Add a scheme to the state master (CLAUDE.md principle 5: a new scheme is a proj.programmes row, not code). Needs the
 * delegated catalogue power (Super Admin, or a delegated State Admin; 403 otherwise). The code is permanent.
 */
// helpKey: schemes.catalogue
export default async function NewSchemePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSchemes(district);
  if (!s.overview.can.manage_catalogue) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <NewScheme s={s} district={district} />
    </Suspense>
  );
}

async function NewScheme({ s, district }: { s: SchemesSession; district: string }) {
  const [t, locale, rows, registry] = await Promise.all([getTranslations(), getLocale(), schemeCatalogue(s.be, district), indicators(s.be)]);
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const has = (k: string) => t.has(k);
  return (
    <div className="grid gap-5" data-help-key="schemes.catalogue">
      <p><Link href={`/d/${district}/schemes/catalogue`} className="link text-sm">{t('schemes.state.back')}</Link></p>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{t('schemes.state.addTitle')}</h1>
        <p className="max-w-prose text-sm text-muted">{t('schemes.state.addIntro')}</p>
      </header>
      <section className="card p-4" aria-label={t('schemes.state.addTitle')}>
        <CatalogueForm district={district} values={null}
          categories={[...new Set(rows.map((r) => r.category_code))].map((c) => ({ value: c, label: categoryLabel(tt, has, c) }))}
          sectors={SECTOR_CODES.map((x) => ({ value: x, label: sectorLabel(tt, has, x) }))}
          beneficiaries={BENEFICIARY_TYPES.map((x) => ({ value: x, label: beneficiaryLabel(tt, has, x) }))}
          measures={registry.filter((i) => i.dimension === 'programme').map((i) => ({ value: i.code, label: indicatorName(locale, i) }))} />
      </section>
    </div>
  );
}
