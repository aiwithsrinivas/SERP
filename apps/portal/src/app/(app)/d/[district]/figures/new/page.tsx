import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SECTOR_CODES, indexValues } from '@serp/db/dashboard';
import { LoadingBlock } from '@/components/loading-block';
import { CreateFigureForm, type FormIndicator } from '@/components/dashboard/figure-forms';
import '@/components/dashboard/dashboard.css';
import { formatFigure, indicatorName, pairLabels, programmeName, trustTone } from '@/lib/dashboard-view';
import { newFigureParams, valueFields } from '@/lib/figure-forms';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { pickText } from '@/lib/website-view';
import { todayIST } from '@/lib/website-forms';
import { dashboardValues, indicators, programmes, requireFigures, type FiguresSession } from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.new.title') };
}

type Search = { indicator?: string; programme?: string; sector?: string; from?: string };

/**
 * Record a reported figure in two steps (no client script needed): choose the indicator, then the fields that indicator
 * takes (value or target + achieved; programme or sector) as the REGISTRY defines it. Needs proj.aggregate.create
 * district-wide (403 otherwise). Opened from *Update* (a tile, a board card, the figures list) it is already pointed at
 * the indicator and programme or sector, shows the value shown now with its trust badge and source, and pre-fills the
 * value fields with it (OPEN_DECISIONS #162); the as-of date starts today (IST). Saving adds a new row (history kept).
 */
// helpKey: programmes.figures
export default async function NewFigurePage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<Search>;
}) {
  const { district } = await params;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  if (!s.home.can.figures_create) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <NewFigure s={s} district={district} search={newFigureParams(await searchParams, district)} />
    </Suspense>
  );
}

async function NewFigure({ s, district, search }: { s: FiguresSession; district: string; search: ReturnType<typeof newFigureParams> }) {
  const [t, locale, registry, progs, values] = await Promise.all([
    getTranslations(), getLocale(), indicators(s.be), programmes(s.be), dashboardValues(s.be, district),
  ]);
  const indicator = registry.find((i) => i.code === search.indicator) ?? null;
  const categories = [...new Set(registry.map((i) => i.category_code))];
  const catLabel = (x: string) => (t.has(`programmes.indicatorCategories.${x}`) ? t(`programmes.indicatorCategories.${x}`) : x);
  const progCats = [...new Set(progs.map((p) => p.category_code))];
  const progLabel = (x: string) => (t.has(`programmes.categories.${x}`) ? t(`programmes.categories.${x}`) : x);
  const base = `/d/${district}/figures`;
  // The key the form points at: programme / sector only when the indicator takes that breakdown and the code is known.
  const programme = indicator?.dimension === 'programme' && progs.some((p) => p.code === search.programme) ? search.programme : null;
  const sector = indicator?.dimension === 'sector' && (SECTOR_CODES as readonly string[]).includes(search.sector ?? '') ? search.sector : null;
  const keyComplete = indicator !== null && (indicator.dimension === 'none' || programme !== null || sector !== null);
  const current = keyComplete && indicator ? indexValues(values).get('district', indicator.code, programme, sector) : null;
  // A register count is not typed here (it is counted from the register); the form then starts empty.
  const shown = current && current.source_system !== 'register' ? current : null;
  const crore = t('programmes.units.crore');
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : x);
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
  const breakdown = programme ? programmeName(locale, progs.find((p) => p.code === programme), programme)
    : sector ? (t.has(`programmes.sectors.${sector}`) ? t(`programmes.sectors.${sector}`) : sector) : null;
  const back = search.from ?? base;
  const note = shown ? pickText(locale, shown.source_note_en, shown.source_note_te) : '';
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <p><Link href={back} className="link text-sm">{search.from ? t('programmes.figures.new.back') : t('programmes.figures.detail.back')}</Link></p>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{keyComplete ? t('programmes.figures.new.updateTitle') : t('programmes.figures.new.title')}</h1>
        <p className="text-sm text-muted">{localName(locale, s.home.district.name_en, s.home.district.name_te)}</p>
        <p className="max-w-prose text-sm text-muted">{keyComplete ? t('programmes.figures.new.updateIntro') : t('programmes.figures.new.intro')}</p>
      </header>

      <section className="card grid gap-3 p-4" aria-labelledby="step1">
        <h2 id="step1" className="font-semibold">{t('programmes.figures.new.step1')}</h2>
        {form ? (
          <p className="flex flex-wrap items-center gap-3 text-sm">
            <span className="font-medium" data-testid="chosen-indicator">{form.name}</span>
            {breakdown ? <span className="text-muted" data-testid="chosen-breakdown">· {breakdown}</span> : null}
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

      {form && keyComplete ? (
        <section className="card grid gap-2 p-4" aria-labelledby="now-shown" data-testid="current-figure">
          <h2 id="now-shown" className="font-semibold">{t('programmes.figures.new.nowShown')}</h2>
          {shown ? (
            <>
              <p className="text-lg font-semibold tabular" data-testid="current-value">
                {shown.value !== null ? formatFigure(shown.value, shown.unit, locale, crore)
                  : `${form.achievedLabel} ${formatFigure(shown.achieved_value, shown.unit, locale, crore)} · ${form.targetLabel} ${formatFigure(shown.target_value, shown.unit, locale, crore)}`}
              </p>
              <p className="flex flex-wrap items-center gap-2 text-sm">
                <span className="trust" data-tone={trustTone(shown.trust_level)} data-trust={shown.trust_level}>
                  {t('dashboard.badge', { trust: t(`dashboard.trust.${shown.trust_level}`), source: sourceLabel(shown.source_system), date: formatDay(locale, shown.as_of) })}
                </span>
                {shown.report_id ? <Link href={`${base}/${shown.report_id}`} className="link text-xs">{t('programmes.figures.new.openCurrent')}</Link> : null}
              </p>
              {note ? <p className="max-w-prose text-xs text-muted">{note}</p> : null}
              <p className="max-w-prose text-sm text-muted">{t('programmes.figures.new.prefilled')}</p>
            </>
          ) : (
            <p className="text-sm text-muted" data-testid="current-none">
              {current?.source_system === 'register' ? t('programmes.figures.new.fromRegister') : t('programmes.figures.new.noneYet')}
            </p>
          )}
        </section>
      ) : null}

      {form ? (
        <section className="card grid gap-3 p-4" aria-labelledby="step2">
          <h2 id="step2" className="font-semibold">{t('programmes.figures.new.step2')}</h2>
          <CreateFigureForm district={district} indicator={form} today={todayIST()} programme={programme} sector={sector}
            initial={valueFields(shown)} from={search.from}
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
