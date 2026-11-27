import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { QUARTERS, placeRows, schemeLabel, targetYears } from '@serp/db/schemes';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Bar } from '@/components/dashboard/widgets';
import '@/components/dashboard/dashboard.css';
import { DistrictSchemeForm } from '@/components/schemes/scheme-forms';
import '@/components/schemes/schemes.css';
import '@/components/collection/collection.css';
import { formatFigure, formatPct, indicatorName, trustTone } from '@/lib/dashboard-view';
import { formatDay, localName } from '@/lib/names';
import { updateHref } from '@/lib/figure-forms';
import { isSchemeCode, recordPeriod, schemeDoneParam, schemeErrorParam } from '@/lib/scheme-forms';
import { beneficiaryLabel, categoryLabel, periodHref, periodLabel, placeName, runTone, schemeHref, sectorLabel, stageName } from '@/lib/schemes-view';
import { pickText } from '@/lib/website-view';
import { dashboardHome, indicators } from '@/server/dashboard';
import { requireSchemes, schemeAchievement, schemeCatalogue, schemeTargets, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('record.title') };
}

type Search = { fy?: string; quarter?: string; done?: string; error?: string };

/**
 * Scheme record (PORTAL_SCREEN_INVENTORY §2 #12 "Scheme detail (targets vs achievement by mandal)", #14): the catalogue
 * facts (or "Not supplied by SERP yet"), the stage pipeline, the district's setting (enable / disable for holders of the
 * delegated power), and targets vs achievement for the district and its mandals for a financial year or quarter.
 * Achievement comes from figures or units, never typed; each number carries its trust level and source.
 */
// helpKey: schemes.catalogue
export default async function SchemePage({ params, searchParams }: { params: Promise<{ district: string; code: string }>; searchParams: Promise<Search> }) {
  const { district, code: rawCode } = await params;
  const code = decodeURIComponent(rawCode);
  const s = await requireSchemes(district);
  if (!isSchemeCode(code)) notFound();
  // A real 404 for a code that is not in the catalogue (before streaming starts; the result is cached for the page).
  if (!(await schemeCatalogue(s.be, district, code))[0]) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Scheme s={s} district={district} code={code} search={await searchParams} />
    </Suspense>
  );
}

async function Scheme({ s, district, code, search }: { s: SchemesSession; district: string; code: string; search: Search }) {
  const years = targetYears(s.overview.financial_year);
  const period = recordPeriod(search, s.overview.financial_year, years);
  // One round: the record, the registry, its targets and achievement, and whether the viewer may record figures.
  const [t, locale, rows, registry, targets, achievements, home] = await Promise.all([
    getTranslations(), getLocale(), schemeCatalogue(s.be, district, code), indicators(s.be),
    s.overview.can.targets_read ? schemeTargets(s.be, district, { code, fy: period.fy }) : Promise.resolve([]),
    schemeAchievement(s.be, district, { code, fy: period.fy, quarter: period.quarter }),
    dashboardHome(s.be, district),
  ]);
  const r = rows[0];
  if (!r) notFound();
  // *Update* of the district achievement figure (a new reported row of the measure indicator; OPEN_DECISIONS #162).
  const canUpdate = Boolean(home?.can.figures_create) && r.achievement_source !== 'units';
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const has = (k: string) => t.has(k);
  const districtName = localName(locale, s.overview.district.name_en, s.overview.district.name_te);
  const label = schemeLabel(locale, r);
  const measure = r.measure_indicator_code ? registry.find((i) => i.code === r.measure_indicator_code) : undefined;
  const base = schemeHref(district, code);
  const crore = t('programmes.units.crore');
  const missing = <span className="sch-missing">{t('schemes.notSupplied')}</span>;
  const done = schemeDoneParam(search.done);
  const err = schemeErrorParam(search.error);
  const places = placeRows(targets, achievements, period.quarter, locale);
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : t.has(`schemes.sources.${x}`) ? t(`schemes.sources.${x}`) : x);
  const canSet = s.overview.can.targets_set && r.district_status === 'enabled' && Boolean(measure);
  const eligibility = pickText(locale, r.eligibility_summary_en, r.eligibility_summary_te);
  return (
    <div className="grid gap-5" data-help-key="schemes.catalogue">
      <p><Link href={`/d/${district}/schemes`} className="link text-sm">{t('schemes.record.back')}</Link></p>
      <header className="grid gap-2">
        <h1 className="text-2xl font-semibold">{label}</h1>
        {label !== r.name_en ? <p className="text-sm text-muted">{t('schemes.record.stateName', { name: r.name_en })}</p> : null}
        <p className="flex flex-wrap items-center gap-2">
          <span className="sch-pill" data-tone={runTone(r.district_status)} data-testid="run-status">{t(`schemes.run.${r.district_status ?? 'none'}`)}</span>
          <span className="text-sm text-muted">{categoryLabel(tt, has, r.category_code)} · {districtName}</span>
        </p>
        {s.overview.can.manage_catalogue ? <p><Link href={`${base}/edit`} className="link text-sm">{t('schemes.record.editCatalogue')}</Link></p> : null}
      </header>
      {done ? <Notice tone="ok">{t(`schemes.done.${done}`)}</Notice> : null}
      {err ? <Notice tone="error">{t(`schemes.errors.${err}`)}</Notice> : null}

      <section className="card p-4" aria-labelledby="sch-facts">
        <h2 id="sch-facts" className="mb-3 font-semibold">{t('schemes.record.facts')}</h2>
        <dl className="facts" data-testid="scheme-facts">
          <dt>{t('schemes.record.code')}</dt><dd className="tabular">{r.code}</dd>
          {r.full_name_en ? <><dt>{t('schemes.record.fullName')}</dt><dd>{r.full_name_en}</dd></> : null}
          {!r.name_confirmed ? <><dt>{t('schemes.record.nameNote')}</dt><dd>{r.name_note_en ?? t('schemes.nameTbc')}</dd></> : null}
          <dt>{t('schemes.record.sector')}</dt><dd>{r.sector_code ? sectorLabel(tt, has, r.sector_code) : missing}</dd>
          <dt>{t('schemes.record.beneficiary')}</dt><dd>{r.beneficiary_type ? beneficiaryLabel(tt, has, r.beneficiary_type) : missing}</dd>
          <dt>{t('schemes.record.funding')}</dt><dd>{r.funding_source_en ?? missing}</dd>
          <dt>{t('schemes.record.eligibility')}</dt><dd>{eligibility || missing}</dd>
          {r.facts_source_en ? <><dt>{t('schemes.record.factsSource')}</dt><dd>{r.facts_source_en}</dd></> : null}
          <dt>{t('schemes.record.measure')}</dt>
          <dd>{measure ? `${indicatorName(locale, measure)} (${t(`programmes.units.${measure.unit}`)})` : <span className="sch-missing">{t('schemes.record.noMeasure')}</span>}</dd>
        </dl>
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="sch-stages">
        <h2 id="sch-stages" className="font-semibold">{t('schemes.record.stages')}</h2>
        {r.stages.length === 0 ? <p className="text-sm">{missing}</p> : (
          <ol className="sch-stages" data-testid="scheme-stages">
            {r.stages.map((st, i) => (
              <li key={st.code} className="sch-stage" data-achievement={st.counts_as_achievement === true}>
                <span className="sch-stage-n">{i + 1}</span>{stageName(locale, st)}
                {st.counts_as_achievement ? <span className="sr-only">{t('schemes.record.countsAsAchievement')}</span> : null}
              </li>
            ))}
          </ol>
        )}
        {r.stages.some((st) => st.counts_as_achievement) ? <p className="text-xs text-muted">{t('schemes.record.stagesNote')}</p> : null}
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="sch-district">
        <h2 id="sch-district" className="font-semibold">{t('schemes.district.title', { district: districtName })}</h2>
        <dl className="facts">
          <dt>{t('schemes.district.status')}</dt>
          <dd><span className="sch-pill" data-tone={runTone(r.district_status)}>{t(`schemes.run.${r.district_status ?? 'none'}`)}</span></dd>
          {r.local_name_en || r.local_name_te ? <><dt>{t('schemes.district.localName')}</dt><dd>{[r.local_name_en, r.local_name_te].filter(Boolean).join(' · ')}</dd></> : null}
          {r.district_note_en ? <><dt>{t('schemes.district.note')}</dt><dd>{r.district_note_en}</dd></> : null}
          {r.district_updated_at ? <><dt>{t('schemes.district.changed')}</dt><dd>{formatDay(locale, r.district_updated_at)}</dd></> : null}
          <dt>{t('schemes.district.achievementSource')}</dt>
          <dd>{t(`schemes.district.sources.${r.achievement_source ?? 'aggregate'}`)}</dd>
        </dl>
        {s.overview.can.enable ? (
          <DistrictSchemeForm district={district} code={r.code} status={r.district_status} rowVersion={r.district_row_version}
            localNameEn={r.local_name_en} localNameTe={r.local_name_te} />
        ) : <p className="text-sm text-muted">{t('schemes.district.readOnly')}</p>}
      </section>

      <section className="card min-w-0" aria-labelledby="targets" id="sch-targets">
        <div className="widget-head">
          <div className="min-w-0">
            <h2 id="targets" className="font-semibold">{t('schemes.targets.title')}</h2>
            <p className="mt-0.5 text-sm text-muted">{periodLabel(tt, period.fy, period.quarter)}</p>
          </div>
          <div className="grid gap-2">
            <nav aria-label={t('schemes.period.yearNav')} className="seg">
              {years.map((y) => (
                <Link key={y} href={periodHref(base, y, period.quarter)} aria-current={y === period.fy ? 'true' : undefined} scroll={false}>{y}</Link>
              ))}
            </nav>
            <nav aria-label={t('schemes.period.quarterNav')} className="seg">
              <Link href={periodHref(base, period.fy, null)} aria-current={period.quarter === null ? 'true' : undefined} scroll={false}>{t('schemes.period.wholeYear')}</Link>
              {QUARTERS.map((q) => (
                <Link key={q} href={periodHref(base, period.fy, q)} aria-current={period.quarter === q ? 'true' : undefined} scroll={false}>{t('schemes.period.q', { q })}</Link>
              ))}
            </nav>
          </div>
        </div>
        <div className="grid gap-3 p-4">
          <p className="max-w-prose text-sm text-muted">{t('schemes.targets.intro')}</p>
          {!s.overview.can.figures_read ? <Notice tone="info">{t('schemes.targets.noFigureAccess')}</Notice> : null}
          {canSet ? (
            <p><Link className="btn btn-primary" href={`${base}/targets/new?fy=${encodeURIComponent(period.fy)}${period.quarter ? `&quarter=${period.quarter}` : ''}`}>{t('schemes.targets.set')}</Link></p>
          ) : s.overview.can.targets_set && r.district_status !== 'enabled' ? (
            <p className="text-sm text-muted">{t('schemes.targets.enableFirst')}</p>
          ) : s.overview.can.targets_set && !measure ? (
            <p className="text-sm text-muted">{t('schemes.record.noMeasure')}</p>
          ) : null}
        </div>
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="targets">
          <table className="data-table" data-testid="place-table">
            <caption className="sr-only">{t('schemes.targets.caption', { period: periodLabel(tt, period.fy, period.quarter) })}</caption>
            <thead>
              <tr>
                <th scope="col">{t('schemes.targets.columns.place')}</th>
                <th scope="col" className="num">{t('schemes.targets.columns.target')}</th>
                <th scope="col">{t('schemes.targets.columns.targetTrust')}</th>
                <th scope="col" className="num">{t('schemes.targets.columns.achieved')}</th>
                <th scope="col">{t('schemes.targets.columns.progress')}</th>
                <th scope="col">{t('schemes.targets.columns.source')}</th>
                {canUpdate && measure ? <th scope="col">{t('dashboard.table.actions')}</th> : null}
              </tr>
            </thead>
            <tbody>
              {places.map((p) => {
                const name = placeName(locale, tt, districtName, p);
                const a = p.achievement;
                return (
                  <tr key={p.key} data-place={p.geoUnitId ?? 'district'}>
                    <th scope="row" className="font-medium">{name}</th>
                    <td className="num">
                      {p.target ? (
                        <Link href={`${base}/targets/${p.target.id}`} className="link tabular"
                          aria-label={t('schemes.targets.openTarget', { value: formatFigure(p.target.target_value, p.target.unit, locale, crore), place: name })}>
                          {formatFigure(p.target.target_value, p.target.unit, locale, crore)}
                        </Link>
                      ) : <span className="text-xs text-muted">{t('schemes.targets.noTarget')}</span>}
                    </td>
                    <td>{p.target ? <span className="trust" data-tone={trustTone(p.target.trust_level)} data-trust={p.target.trust_level}>{t(`dashboard.trust.${p.target.trust_level}`)}</span> : null}</td>
                    <td className="num tabular">{a ? formatFigure(a.achieved_value, a.unit, locale, crore) : '—'}</td>
                    <td className="min-w-[120px]">
                      {p.sameUnit ? <><span className="tabular text-sm">{formatPct(p.pct, locale)}</span><Bar pct={p.pct} /></>
                        : <span className="text-xs text-muted">{t('schemes.targets.unitsDiffer')}</span>}
                    </td>
                    <td>
                      {a ? (
                        <span className="grid gap-1">
                          <span className="trust" data-tone={trustTone(a.trust_level)}>
                            {t('dashboard.badge', { trust: t(`dashboard.trust.${a.trust_level}`), source: sourceLabel(a.source_system), date: formatDay(locale, a.as_of) })}
                          </span>
                          {a.report_id && s.overview.can.figures_read
                            ? <Link href={`/d/${district}/figures/${a.report_id}`} className="link text-xs" aria-label={t('dashboard.overview.viewSourceOf', { name })}>{t('dashboard.overview.viewSource')}</Link>
                            : null}
                        </span>
                      ) : <span className="text-xs text-muted">{t('schemes.targets.noAchievement')}</span>}
                    </td>
                    {canUpdate && measure ? (
                      <td>
                        {p.geoUnitId === null && a?.method !== 'units' ? (
                          <Link href={updateHref(district, { indicator: measure.code, programme: code }, base)} className="col-act col-act-primary"
                            data-testid="update-figure" aria-label={t('dashboard.update.of', { name: `${label} · ${name}` })}>
                            {t('dashboard.update.label')}
                          </Link>
                        ) : null}
                      </td>
                    ) : null}
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
