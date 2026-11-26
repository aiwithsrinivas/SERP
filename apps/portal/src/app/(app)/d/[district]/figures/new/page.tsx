import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { LoadingBlock } from '@/components/loading-block';
import { CreateFigureForm, type FormIndicator } from '@/components/dashboard/figure-forms';
import { indicatorName, pairLabels, programmeName } from '@/lib/dashboard-view';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { todayIST } from '@/lib/website-forms';
import { indicators, programmes, requireFigures, type FiguresSession } from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.new.title') };
}

/**
 * Record a reported figure in two steps (no client script needed): choose the indicator, then the fields that indicator
 * takes (value or target + achieved; programme or sector) as the REGISTRY defines it. Needs proj.aggregate.create
 * district-wide (403 otherwise); nothing is pre-filled.
 */
// helpKey: programmes.figures
export default async function NewFigurePage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ indicator?: string }>;
}) {
  const { district } = await params;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  if (!s.home.can.figures_create) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <NewFigure s={s} district={district} chosen={(await searchParams).indicator ?? null} />
    </Suspense>
  );
}

async function NewFigure({ s, district, chosen }: { s: FiguresSession; district: string; chosen: string | null }) {
  const [t, locale, registry, progs] = await Promise.all([getTranslations(), getLocale(), indicators(s.be), programmes(s.be)]);
  const indicator = registry.find((i) => i.code === chosen) ?? null;
  const categories = [...new Set(registry.map((i) => i.category_code))];
  const catLabel = (x: string) => (t.has(`programmes.indicatorCategories.${x}`) ? t(`programmes.indicatorCategories.${x}`) : x);
  const progCats = [...new Set(progs.map((p) => p.category_code))];
  const progLabel = (x: string) => (t.has(`programmes.categories.${x}`) ? t(`programmes.categories.${x}`) : x);
  const base = `/d/${district}/figures`;
  const form: FormIndicator | null = indicator ? {
    code: indicator.code,
    name: indicatorName(locale, indicator),
    shape: indicator.shape,
    dimension: indicator.dimension,
    unitLabel: t(`programmes.units.${indicator.unit}`),
    integer: indicator.unit === 'count',
    targetLabel: pairLabels(locale, indicator).target,
    achievedLabel: pairLabels(locale, indicator).achieved,
  } : null;
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <p><Link href={base} className="link text-sm">{t('programmes.figures.detail.back')}</Link></p>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{t('programmes.figures.new.title')}</h1>
        <p className="text-sm text-muted">{localName(locale, s.home.district.name_en, s.home.district.name_te)}</p>
        <p className="max-w-prose text-sm text-muted">{t('programmes.figures.new.intro')}</p>
      </header>

      <section className="card grid gap-3 p-4" aria-labelledby="step1">
        <h2 id="step1" className="font-semibold">{t('programmes.figures.new.step1')}</h2>
        {form ? (
          <p className="flex flex-wrap items-center gap-3 text-sm">
            <span className="font-medium" data-testid="chosen-indicator">{form.name}</span>
            <Link href={`${base}/new`} className="link">{t('programmes.figures.new.change')}</Link>
          </p>
        ) : (
          <form method="get" action={`${base}/new`} className="grid gap-3 sm:grid-cols-[minmax(0,1fr)_auto] sm:items-end">
            <div className="grid gap-1.5">
              <label htmlFor="f-indicator" className="text-sm font-medium">{t('programmes.figures.new.indicator')}</label>
              <select id="f-indicator" name="indicator" className="input" defaultValue="" required>
                <option value="">{t('programmes.figures.new.choose')}</option>
                {categories.map((cat) => (
                  <optgroup key={cat} label={catLabel(cat)}>
                    {registry.filter((i) => i.category_code === cat).map((i) => <option key={i.code} value={i.code}>{indicatorName(locale, i)}</option>)}
                  </optgroup>
                ))}
              </select>
            </div>
            <button type="submit" className="btn btn-primary">{t('programmes.figures.new.continue')}</button>
          </form>
        )}
      </section>

      {form ? (
        <section className="card grid gap-3 p-4" aria-labelledby="step2">
          <h2 id="step2" className="font-semibold">{t('programmes.figures.new.step2')}</h2>
          <CreateFigureForm district={district} indicator={form} today={todayIST()}
            programmes={progCats.map((cat) => ({
              group: progLabel(cat),
              options: progs.filter((p) => p.category_code === cat).map((p) => ({ value: p.code, label: programmeName(locale, p) })),
            }))}
            sectors={SECTOR_CODES.map((x) => ({ value: x, label: t(`programmes.sectors.${x}`) }))} />
        </section>
      ) : null}
    </div>
  );
}
