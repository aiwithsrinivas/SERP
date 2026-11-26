import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden, notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { QUARTERS, schemeLabel, targetYears } from '@serp/db/schemes';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { TargetValueForm } from '@/components/schemes/scheme-forms';
import '@/components/schemes/schemes.css';
import { indicatorName } from '@/lib/dashboard-view';
import { localName } from '@/lib/names';
import { isSchemeCode, parseTargetKey } from '@/lib/scheme-forms';
import { periodLabel, schemeHref } from '@/lib/schemes-view';
import { mandalOptions } from '@/server/agri-places';
import { indicators } from '@/server/dashboard';
import { requireSchemes, schemeCatalogue, schemeTargets, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('targets.new.title') };
}

type Search = { fy?: string; quarter?: string; place?: string };

/**
 * Set a target in two steps (no client script needed): choose the financial year, the quarter (or the whole year) and
 * the place (the district or one of its mandals), then type the target and its source. Nothing is pre-filled. Needs
 * proj.target.set with the delegated target.set (403 otherwise); the scheme must be enabled for the district.
 */
// helpKey: schemes.targets
export default async function NewTargetPage({ params, searchParams }: { params: Promise<{ district: string; code: string }>; searchParams: Promise<Search> }) {
  const { district, code: rawCode } = await params;
  const code = decodeURIComponent(rawCode);
  const s = await requireSchemes(district);
  if (!isSchemeCode(code)) notFound();
  if (!s.overview.can.targets_set) forbidden();
  // A real 404 for a code that is not in the catalogue (before streaming starts; the result is cached for the page).
  if (!(await schemeCatalogue(s.be, district, code))[0]) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <NewTarget s={s} district={district} code={code} search={await searchParams} />
    </Suspense>
  );
}

async function NewTarget({ s, district, code, search }: { s: SchemesSession; district: string; code: string; search: Search }) {
  const [t, locale, rows, registry] = await Promise.all([getTranslations(), getLocale(), schemeCatalogue(s.be, district, code), indicators(s.be)]);
  const r = rows[0];
  if (!r) notFound();
  const mandals = await mandalOptions(s.be, district, locale);
  const years = targetYears(s.overview.financial_year);
  const key = parseTargetKey(search, { years, places: new Set(mandals.map((m) => m.id)) });
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const base = schemeHref(district, code);
  const districtName = localName(locale, s.overview.district.name_en, s.overview.district.name_te);
  const measure = r.measure_indicator_code ? registry.find((i) => i.code === r.measure_indicator_code) : undefined;
  const placeText = (place: string) => (place === 'district' ? t('schemes.place.district', { district: districtName }) : mandals.find((m) => m.id === place)?.name ?? '');
  const existing = key
    ? (await schemeTargets(s.be, district, { code, fy: key.financialYear }))
      .find((x) => x.quarter === key.quarter && (x.geo_unit_id ?? 'district') === key.place) ?? null
    : null;
  const header = (
    <>
      <p><Link href={`${base}#sch-targets`} className="link text-sm">{t('schemes.targets.backToScheme')}</Link></p>
      <header className="grid gap-1">
        <h1 className="text-2xl font-semibold">{t('schemes.targets.new.title')}</h1>
        <p className="text-sm text-muted">{schemeLabel(locale, r)} · {districtName}</p>
        <p className="max-w-prose text-sm text-muted">{t('schemes.targets.new.intro')}</p>
      </header>
    </>
  );
  if (r.district_status !== 'enabled' || !measure) {
    return (
      <div className="grid gap-5" data-help-key="schemes.targets">
        {header}
        <EmptyState title={r.district_status !== 'enabled' ? t('schemes.targets.enableFirst') : t('schemes.record.noMeasure')} />
      </div>
    );
  }
  return (
    <div className="grid gap-5" data-help-key="schemes.targets">
      {header}
      <section className="card grid gap-3 p-4" aria-labelledby="step1">
        <h2 id="step1" className="font-semibold">{t('schemes.targets.new.step1')}</h2>
        {key ? (
          <p className="flex flex-wrap items-center gap-3 text-sm">
            <span className="font-medium" data-testid="chosen-period">{periodLabel(tt, key.financialYear, key.quarter)} · {placeText(key.place)}</span>
            <Link href={`${base}/targets/new`} className="link">{t('schemes.targets.new.change')}</Link>
          </p>
        ) : (
          <form method="get" action={`${base}/targets/new`} className="grid gap-3 sm:grid-cols-[repeat(3,minmax(0,1fr))_auto] sm:items-end">
            <div className="grid gap-1.5">
              <label htmlFor="f-fy" className="text-sm font-medium">{t('schemes.targets.new.year')}</label>
              <select id="f-fy" name="fy" className="input" defaultValue={search.fy && years.includes(search.fy) ? search.fy : ''} required>
                <option value="">{t('schemes.targets.new.choose')}</option>
                {years.map((y) => <option key={y} value={y}>{y}</option>)}
              </select>
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="f-quarter" className="text-sm font-medium">{t('schemes.targets.new.quarter')}</label>
              <select id="f-quarter" name="quarter" className="input" defaultValue={search.quarter && /^[1-4]$/.test(search.quarter) ? search.quarter : ''}>
                <option value="">{t('schemes.period.wholeYear')}</option>
                {QUARTERS.map((q) => <option key={q} value={String(q)}>{t('schemes.period.qLong', { q, months: t(`schemes.period.months.q${q}`) })}</option>)}
              </select>
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="f-place" className="text-sm font-medium">{t('schemes.targets.new.place')}</label>
              <select id="f-place" name="place" className="input" defaultValue="" required>
                <option value="">{t('schemes.targets.new.choose')}</option>
                <option value="district">{placeText('district')}</option>
                {mandals.length > 0 ? (
                  <optgroup label={t('schemes.targets.new.mandals')}>
                    {mandals.map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}
                  </optgroup>
                ) : null}
              </select>
            </div>
            <button type="submit" className="btn btn-primary">{t('schemes.targets.new.continue')}</button>
          </form>
        )}
      </section>

      {key ? (
        <section className="card grid gap-3 p-4" aria-labelledby="step2">
          <h2 id="step2" className="font-semibold">{t('schemes.targets.new.step2')}</h2>
          {existing ? (
            <Notice tone="warn">
              {t('schemes.targets.new.exists')}{' '}
              <Link href={`${base}/targets/${existing.id}`} className="link">{t('schemes.targets.new.openExisting')}</Link>
            </Notice>
          ) : (
            <>
              <p className="text-sm text-muted">{t('schemes.targets.new.measure', { measure: indicatorName(locale, measure), unit: t(`programmes.units.${measure.unit}`) })}</p>
              <TargetValueForm district={district} code={code} unitLabel={t(`programmes.units.${measure.unit}`)} integer={measure.unit === 'count'}
                period={{ financialYear: key.financialYear, quarter: key.quarter, place: key.place }} id={null} rowVersion={null} />
            </>
          )}
        </section>
      ) : null}
    </div>
  );
}
