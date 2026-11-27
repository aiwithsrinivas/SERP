import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { indexValues, type Indicator } from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { CorrectFigureForm, VerifyFigureForm, WithdrawFigureForm, type FormIndicator } from '@/components/dashboard/figure-forms';
import '@/components/collection/collection.css';
import '@/components/dashboard/dashboard.css';
import { breakdownOf, indicatorName, pairLabels, trustTone, valueText } from '@/lib/dashboard-view';
import { errorParam, safeFrom, toFormValue, updateHref } from '@/lib/figure-forms';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { pickText } from '@/lib/website-view';
import { todayIST } from '@/lib/website-forms';
import {
  aggregateRows, dashboardValues, figureHistory, indicators, programmes, requireFigures, type FiguresSession,
} from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.title') };
}

type Search = { done?: string; error?: string; from?: string };

/**
 * One figure: the drill-through target of every dashboard tile and board card. Shows the value, unit, dates, source,
 * quality flag, trust level, who recorded, corrected and verified it, the indicator's definition, and the HISTORY of
 * its key (every row, withdrawn ones included, and which one the dashboard shows now). Holders of proj.aggregate.create
 * get *Update* (a new row, pre-filled), and while the row is reported *Correct* (in place) and *Withdraw* (with a
 * reason); a verifier withdraws a verified row. Reference rows are read-only. The database enforces all of it.
 */
// helpKey: programmes.figures
export default async function FigurePage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<Search>;
}) {
  const { district, id } = await params;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  if (!uuidSchema.safeParse(id).success) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Figure s={s} district={district} id={id} search={await searchParams} />
    </Suspense>
  );
}

function formIndicator(locale: string, t: (k: string) => string, ind: Indicator): FormIndicator {
  return {
    code: ind.code, name: indicatorName(locale, ind), shape: ind.shape, dimension: ind.dimension, unitLabel: t(`programmes.units.${ind.unit}`),
    integer: ind.unit === 'count', targetLabel: pairLabels(locale, ind).target, achievedLabel: pairLabels(locale, ind).achieved,
  };
}

async function Figure({ s, district, id, search }: { s: FiguresSession; district: string; id: string; search: Search }) {
  // Independent reads in one round: the row, its history, the registries and what the dashboard shows now.
  const [t, locale, rows, history, registry, progs, values] = await Promise.all([
    getTranslations(), getLocale(), aggregateRows(s.be, district, 'all', id), figureHistory(s.be, district, id), indicators(s.be),
    programmes(s.be), dashboardValues(s.be, district),
  ]);
  const base = `/d/${district}/figures`;
  const r = rows[0];
  if (!r) {
    return (
      <div className="grid gap-4" data-help-key="programmes.figures">
        <p><Link href={base} className="link text-sm">{t('programmes.figures.detail.back')}</Link></p>
        <EmptyState title={t('programmes.figures.detail.notFound')} />
      </div>
    );
  }
  const ind = registry.find((i) => i.code === r.indicator_code);
  const progMap = new Map(progs.map((p) => [p.code, p]));
  const breakdown = breakdownOf(locale, (k) => t(k), (k) => t.has(k), r, progMap);
  const title = [indicatorName(locale, ind, r.indicator_code), breakdown].filter(Boolean).join(' · ');
  const crore = t('programmes.units.crore');
  const districtName = localName(locale, s.home.district.name_en, s.home.district.name_te);
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : x);
  const err = errorParam(search.error);
  const me = history.find((h) => h.id === r.id);
  const active = (me?.record_status ?? 'active') === 'active';
  const district_ = r.scope === 'district';
  const can = s.home.can;
  const canVerify = can.figures_verify && district_ && active;
  const ownChange = r.created_by_me || Boolean(me?.corrected_by_me);
  const canCorrect = can.figures_create && district_ && active && r.trust_level === 'reported' && Boolean(ind);
  const canWithdraw = district_ && active && r.trust_level !== 'reference'
    && (can.figures_verify || (can.figures_create && r.trust_level === 'reported'));
  const shownId = indexValues(values).get(r.scope, r.indicator_code, r.programme_code, r.sector_code)?.report_id ?? null;
  const programme = r.programme_code ? progMap.get(r.programme_code) : undefined;
  const from = safeFrom(district, search.from);
  const update = can.figures_create && district_
    ? updateHref(district, { indicator: r.indicator_code, programme: r.programme_code, sector: r.sector_code }, from ?? `${base}/${r.id}`)
    : null;
  const who = (name: string | null, mine: boolean) => (mine ? t('programmes.figures.history.you') : name ?? t('programmes.figures.detail.system'));
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <p className="flex flex-wrap gap-4">
        <Link href={base} className="link text-sm">{t('programmes.figures.detail.back')}</Link>
        {from ? <Link href={from} className="link text-sm" data-testid="back-from">{t('programmes.figures.new.back')}</Link> : null}
      </p>
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div className="grid gap-2">
          <h1 className="text-2xl font-semibold">{title}</h1>
          <p className="flex flex-wrap items-center gap-2">
            <span className="trust" data-tone={trustTone(r.trust_level)} data-testid="figure-trust">{t(`dashboard.trust.${r.trust_level}`)}</span>
            <span className="text-sm text-muted">{sourceLabel(r.source_system)} · {formatDay(locale, r.as_of)}</span>
            {!active ? <span className="pill" data-tone="warn" data-testid="figure-withdrawn">{t('programmes.figures.history.withdrawn')}</span> : null}
            {active && shownId === r.id ? <span className="pill" data-tone="ok" data-testid="figure-shown">{t('programmes.figures.history.shown')}</span> : null}
          </p>
        </div>
        {update ? <Link href={update} className="btn btn-primary" data-testid="figure-update">{t('programmes.figures.update')}</Link> : null}
      </header>
      {search.done === 'created' ? <Notice tone="ok">{t('programmes.figures.done.created')}</Notice> : null}
      {search.done === 'verified' ? <Notice tone="ok">{t('programmes.figures.done.verified')}</Notice> : null}
      {search.done === 'corrected' ? <Notice tone="ok">{t('programmes.figures.done.corrected')}</Notice> : null}
      {search.done === 'withdrawn' ? <Notice tone="ok">{t('programmes.figures.done.withdrawn')}</Notice> : null}
      {err ? <Notice tone="error">{t(`programmes.errors.${err}`)}</Notice> : null}
      {!active && me ? (
        <Notice tone="info">
          {t('programmes.figures.history.withdrawnNote', {
            who: who(me.withdrawn_by_name, false), date: me.withdrawn_at ? formatDay(locale, me.withdrawn_at) : '', reason: me.withdrawn_reason ?? '',
          })}
        </Notice>
      ) : null}

      <section className="card p-4" aria-labelledby="facts">
        <h2 id="facts" className="sr-only">{title}</h2>
        <dl className="facts" data-testid="figure-facts">
          <dt>{t('programmes.figures.detail.value')}</dt>
          <dd className="text-lg font-semibold tabular" data-testid="figure-value">{valueText(locale, crore, r, ind)}</dd>
          <dt>{t('programmes.figures.detail.geography')}</dt>
          <dd>{r.scope === 'state' ? t('programmes.figures.detail.stateScope') : t('programmes.figures.detail.districtScope', { district: districtName })}</dd>
          <dt>{t('programmes.figures.detail.asOf')}</dt>
          <dd>{formatDay(locale, r.as_of)}</dd>
          {r.period_label ? <><dt>{t('programmes.figures.detail.period')}</dt><dd>{r.period_label}</dd></> : null}
          <dt>{t('programmes.figures.detail.captured')}</dt>
          <dd>{formatDay(locale, r.captured_on)}</dd>
          <dt>{t('programmes.figures.detail.sourceSystem')}</dt>
          <dd>{sourceLabel(r.source_system)}</dd>
          <dt>{t('programmes.figures.detail.sourceNote')}</dt>
          <dd data-testid="figure-source">{pickText(locale, r.source_note_en, r.source_note_te)}</dd>
          {r.quality_flag ? (
            <>
              <dt>{t('programmes.figures.detail.quality')}</dt>
              <dd><span className="flag">{t(`programmes.figures.quality.${r.quality_flag}`)}</span>{r.quality_note_en ? <span className="block text-sm">{r.quality_note_en}</span> : null}</dd>
            </>
          ) : null}
          <dt>{t('programmes.figures.detail.recorded')}</dt>
          <dd>{r.created_by_name ?? t('programmes.figures.detail.system')} · {formatDay(locale, r.created_at)}</dd>
          {me?.corrected_at ? <><dt>{t('programmes.figures.history.correctedBy')}</dt><dd>{who(me.corrected_by_name, me.corrected_by_me)} · {formatDay(locale, me.corrected_at)}</dd></> : null}
          {r.verified_at ? <><dt>{t('programmes.figures.detail.verifiedBy')}</dt><dd>{r.verified_by_name ?? ''} · {formatDay(locale, r.verified_at)}</dd></> : null}
          {programme?.full_name_en || programme?.name_note_en ? (
            <><dt>{t('dashboard.table.programme')}</dt><dd>{[programme.full_name_en, programme.name_note_en].filter(Boolean).join(' · ')}</dd></>
          ) : null}
          {ind ? (
            <>
              <dt>{t('programmes.figures.detail.definition')}</dt>
              <dd>{pickText(locale, ind.definition_en, ind.definition_te)}</dd>
              {ind.definition_note_en ? <><dt>{t('programmes.figures.detail.definitionNote')}</dt><dd>{ind.definition_note_en}</dd></> : null}
            </>
          ) : null}
        </dl>
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="verify">
        <h2 id="verify" className="font-semibold">{r.trust_level === 'reported' && canVerify && !ownChange ? t('programmes.figures.detail.verifyTitle') : t('dashboard.trustTitle')}</h2>
        {r.trust_level === 'reference' ? <p className="text-sm text-muted" data-testid="reference-readonly">{t('programmes.figures.detail.referenceReadOnly')}</p>
          : !active ? <p className="text-sm text-muted">{t('programmes.figures.history.withdrawnShort')}</p>
            : r.trust_level !== 'reported' ? <p className="text-sm">{t('programmes.figures.detail.isVerified')}</p>
              : r.created_by_me ? <p className="text-sm text-muted" data-testid="own-figure">{t('programmes.figures.detail.ownFigure')}</p>
                : me?.corrected_by_me ? <p className="text-sm text-muted" data-testid="own-correction">{t('programmes.figures.detail.ownCorrection')}</p>
                  : canVerify ? (
                    <>
                      <p className="max-w-prose text-sm text-muted">{t('programmes.figures.detail.verifyBody')}</p>
                      <VerifyFigureForm district={district} id={r.id} rowVersion={r.row_version} />
                    </>
                  ) : <p className="text-sm text-muted">{t('programmes.figures.detail.noVerify')}</p>}
      </section>

      {canCorrect && ind ? (
        <details className="card col-disclosure" data-testid="correct-section">
          <summary className="col-disclosure-summary">
            <span className="font-semibold">{t('programmes.figures.detail.correctTitle')}</span>
            <span className="text-sm text-muted">{t('programmes.figures.detail.correctIntro')}</span>
          </summary>
          <div className="p-4 pt-0">
            <CorrectFigureForm district={district} id={r.id} rowVersion={r.row_version} indicator={formIndicator(locale, (k) => t(k), ind)} today={todayIST()}
              initial={{
                value: toFormValue(r.value), targetValue: toFormValue(r.target_value), achievedValue: toFormValue(r.achieved_value),
                asOf: r.as_of, periodLabel: r.period_label ?? '', sourceNoteEn: r.source_note_en ?? '', sourceNoteTe: r.source_note_te ?? '',
              }} />
          </div>
        </details>
      ) : null}

      {canWithdraw ? (
        <details className="card col-disclosure" data-testid="withdraw-section">
          <summary className="col-disclosure-summary">
            <span className="font-semibold">{t('programmes.figures.detail.withdrawTitle')}</span>
            <span className="text-sm text-muted">{t('programmes.figures.detail.withdrawIntro')}</span>
          </summary>
          <div className="p-4 pt-0">
            <WithdrawFigureForm district={district} id={r.id} rowVersion={r.row_version} />
          </div>
        </details>
      ) : null}

      <section className="card min-w-0" aria-labelledby="history" data-testid="figure-history">
        <div className="widget-head">
          <div>
            <h2 id="history" className="font-semibold">{t('programmes.figures.history.title')}</h2>
            <p className="mt-0.5 text-sm text-muted">{t('programmes.figures.history.intro', { n: history.length })}</p>
          </div>
        </div>
        {history.length === 0 ? (
          <div className="p-4"><EmptyState title={t('programmes.figures.history.empty')} /></div>
        ) : (
          <ol className="col-timeline">
            {history.map((h) => {
              const isShown = h.id === shownId && h.record_status === 'active';
              const withdrawn = h.record_status !== 'active';
              return (
                <li key={h.id} className="col-timeline-item" data-testid="history-row" data-id={h.id} data-shown={isShown} data-status={h.record_status}
                  aria-current={h.id === r.id ? 'true' : undefined}>
                  <span className="col-timeline-dot" data-tone={withdrawn ? 'muted' : trustTone(h.trust_level)} aria-hidden="true" />
                  <div className="grid gap-1">
                    <p className="flex flex-wrap items-center gap-2">
                      {h.id === r.id ? <span className="font-semibold tabular" data-testid="history-value">{valueText(locale, crore, h, ind)}</span>
                        : <Link href={`${base}/${h.id}`} className="link font-semibold tabular" data-testid="history-value">{valueText(locale, crore, h, ind)}</Link>}
                      <span className="trust" data-tone={trustTone(h.trust_level)}>{t(`dashboard.trust.${h.trust_level}`)}</span>
                      {isShown ? <span className="pill" data-tone="ok">{t('programmes.figures.history.shown')}</span> : null}
                      {withdrawn ? <span className="pill" data-tone="warn">{t('programmes.figures.history.withdrawn')}</span> : null}
                    </p>
                    <p className="text-xs text-muted">
                      {t('programmes.figures.history.asOf', { date: formatDay(locale, h.as_of) })} · {sourceLabel(h.source_system)}
                      {pickText(locale, h.source_note_en, h.source_note_te) ? ` · ${pickText(locale, h.source_note_en, h.source_note_te)}` : ''}
                    </p>
                    <p className="text-xs text-muted">
                      {t('programmes.figures.history.recorded', { who: who(h.created_by_name, h.created_by_me), date: formatDay(locale, h.created_at) })}
                      {h.corrected_at ? ` · ${t('programmes.figures.history.corrected', { who: who(h.corrected_by_name, h.corrected_by_me), date: formatDay(locale, h.corrected_at) })}` : ''}
                      {h.verified_at ? ` · ${t('programmes.figures.history.verified', { who: h.verified_by_name ?? '', date: formatDay(locale, h.verified_at) })}` : ''}
                    </p>
                    {withdrawn ? (
                      <p className="text-xs">
                        {t('programmes.figures.history.withdrawnNote', {
                          who: who(h.withdrawn_by_name, false), date: h.withdrawn_at ? formatDay(locale, h.withdrawn_at) : '', reason: h.withdrawn_reason ?? '',
                        })}
                      </p>
                    ) : null}
                  </div>
                </li>
              );
            })}
          </ol>
        )}
      </section>
    </div>
  );
}
