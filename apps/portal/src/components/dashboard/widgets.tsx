import Link from 'next/link';
import type { ReactNode } from 'react';
import {
  mainNumber, progressPct, settingList, settingNumber, sortTargets, summarise, targetRows,
  type DashboardValue, type FigureIndex, type Indicator, type Programme, type TargetSort, type TrustLevel, type Widget,
} from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import {
  badgeDate, barWidth, boardHref, formatFigure, formatPct, indicatorName, pairLabels, programmeName, trustTone,
} from '@/lib/dashboard-view';
import './dashboard.css';

/**
 * Server-rendered widgets of the District overview (PD template; DATABASE_DESIGN §14.1.1). Every number shows its trust
 * badge (level · source · date) and links to its source row; bars are decorative (aria-hidden) and every value is also
 * text in a table, so the table is the accessible fallback of each chart (WCAG 1.1.1, 1.4.1).
 */

export interface Ctx {
  t: (key: string, values?: Record<string, string | number>) => string;
  has: (key: string) => boolean;
  locale: string;
  district: string;
  districtName: string;
  index: FigureIndex;
  indicators: ReadonlyMap<string, Indicator>;
  programmes: readonly Programme[];
  /** The Institution Registry, when the viewer may open it (register-backed values link there; they have no source row). */
  registryHref?: string | null;
}

const crore = (c: Ctx) => c.t('programmes.units.crore');
const fmt = (c: Ctx, v: number | null, unit: Indicator['unit']) => formatFigure(v, unit, c.locale, crore(c));
const sourceLabel = (c: Ctx, s: string) => (c.has(`dashboard.sources.${s}`) ? c.t(`dashboard.sources.${s}`) : s);
const sectorLabel = (c: Ctx, s: string | null) => (s && c.has(`programmes.sectors.${s}`) ? c.t(`programmes.sectors.${s}`) : (s ?? ''));
const figureHref = (c: Ctx, id: string) => `/d/${c.district}/figures/${id}`;

/** "Reference · SERP dashboard · 24 Nov 2026" */
export function TrustBadge({ c, v }: { c: Ctx; v: Pick<DashboardValue, 'trust_level' | 'source_system' | 'as_of'> }) {
  return (
    <span className="trust" data-tone={trustTone(v.trust_level)} data-trust={v.trust_level}>
      {c.t('dashboard.badge', { trust: c.t(`dashboard.trust.${v.trust_level}`), source: sourceLabel(c, v.source_system), date: badgeDate(c.locale, v) })}
    </span>
  );
}

export function Bar({ pct }: { pct: number | null }) {
  return <span className="bar" aria-hidden="true"><i style={{ width: `${barWidth(pct)}%` }} /></span>;
}

function QualityFlag({ c, v }: { c: Ctx; v: DashboardValue }) {
  if (!v.quality_flag) return null;
  const other = v.alternatives[0];
  const unit = v.unit;
  return (
    <span className="flag" data-flag={v.quality_flag}>
      {c.t(`programmes.figures.quality.${v.quality_flag}`)}
      {other && v.quality_flag === 'sources_disagree'
        ? <span className="font-normal text-muted">· {c.t('dashboard.overview.alsoShown', { source: sourceLabel(c, other.source_system), value: fmt(c, other.value ?? other.achieved_value, unit) })}</span>
        : null}
    </span>
  );
}

function SourceLink({ c, v, name }: { c: Ctx; v: DashboardValue | null; name: string }) {
  if (v && !v.report_id && v.source_system === 'register') return <RegisterNote c={c} name={name} />;
  if (!v?.report_id) return null;
  return (
    <Link href={figureHref(c, v.report_id)} className="link text-xs" aria-label={c.t('dashboard.overview.viewSourceOf', { name })}>
      {c.t('dashboard.overview.viewSource')}
    </Link>
  );
}

/** A live count from the registers (OPEN_DECISIONS #82): no source row; the register itself when the viewer may open it. */
function RegisterNote({ c, name }: { c: Ctx; name: string }) {
  return (
    <span className="text-xs text-muted" data-testid="from-register">
      {c.t('dashboard.overview.fromRegister')}
      {c.registryHref ? (
        <>
          {' · '}
          <Link href={c.registryHref} className="link" aria-label={c.t('dashboard.overview.openRegisterOf', { name })}>{c.t('dashboard.overview.openRegister')}</Link>
        </>
      ) : null}
    </span>
  );
}

// ---------------------------------------------------------------------------------------------
// KPI tile
// ---------------------------------------------------------------------------------------------
export function KpiTile({ c, w }: { c: Ctx; w: Widget }) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const programme = w.programme_code ? c.programmes.find((p) => p.code === w.programme_code) : undefined;
  const fig = c.index.get('district', ind.code, w.programme_code);
  const state = c.index.get('state', ind.code, w.programme_code);
  const main = mainNumber(fig);
  const ofInd = w.of_indicator_code ? c.indicators.get(w.of_indicator_code) : undefined;
  const ofFig = ofInd ? c.index.get('district', ofInd.code) : null;
  const of = ind.shape === 'pair' ? (fig?.target_value ?? null) : mainNumber(ofFig);
  const ofLabel = ind.shape === 'pair' ? pairLabels(c.locale, ind).target : indicatorName(c.locale, ofInd);
  const pct = progressPct(main, of);
  const title = programme ? programmeName(c.locale, programme) : indicatorName(c.locale, ind);
  return (
    <article className="card kpi" data-testid="kpi" data-indicator={ind.code} aria-labelledby={`kpi-${w.seq}`}>
      <h3 id={`kpi-${w.seq}`} className="kpi-title">
        {title}
        {programme ? <span className="block text-xs font-normal">{indicatorName(c.locale, ind)}</span> : null}
      </h3>
      <p className="kpi-value" data-empty={main === null}>{fmt(c, main, ind.unit)}</p>
      {fig ? (
        <>
          {of !== null ? (
            <p className="kpi-sub">{c.t('dashboard.overview.ofTarget', { target: fmt(c, of, ind.unit) })} · {c.t('dashboard.overview.pctOf', { pct: formatPct(pct, c.locale), label: ofLabel })}</p>
          ) : null}
          {pct !== null ? <Bar pct={pct} /> : null}
          {w.sub_indicator_codes.map((code) => {
            const sub = c.indicators.get(code);
            if (!sub) return null;
            const sv = c.index.get('district', code, sub.dimension === 'programme' ? w.programme_code : null);
            return sv ? <p key={code} className="kpi-sub">{indicatorName(c.locale, sub)}: <span className="tabular text-fg">{fmt(c, mainNumber(sv), sub.unit)}</span></p> : null;
          })}
          <QualityFlag c={c} v={fig} />
        </>
      ) : (
        <p className="kpi-sub">{c.t('dashboard.overview.awaitingTile')}</p>
      )}
      {state ? (
        <p className="kpi-sub">
          {c.t('dashboard.overview.state', { value: fmt(c, mainNumber(state), ind.unit) })}
          {state.quality_flag ? <><br /><QualityFlag c={c} v={state} /></> : null}
        </p>
      ) : null}
      <div className="kpi-foot">
        {fig ? <TrustBadge c={c} v={fig} /> : state ? <TrustBadge c={c} v={state} /> : null}
        <SourceLink c={c} v={fig ?? state} name={title} />
      </div>
    </article>
  );
}

// ---------------------------------------------------------------------------------------------
// Frame of a table widget
// ---------------------------------------------------------------------------------------------
function WidgetCard({ id, title, intro, actions, children, testId }: {
  id: string; title: string; intro?: string; actions?: ReactNode; children: ReactNode; testId: string;
}) {
  return (
    <section className="card min-w-0" aria-labelledby={id} data-testid={testId} id={`w-${id}`}>
      <div className="widget-head">
        <div className="min-w-0">
          <h2 id={id} className="text-base font-semibold">{title}</h2>
          {intro ? <p className="mt-0.5 text-sm text-muted">{intro}</p> : null}
        </div>
        {actions}
      </div>
      {children}
    </section>
  );
}

function NoFigures({ c, board = false }: { c: Ctx; board?: boolean }) {
  return <div className="p-4"><EmptyState title={board ? c.t('dashboard.board.noFigures') : c.t('dashboard.overview.noData', { district: c.districtName })} /></div>;
}

// ---------------------------------------------------------------------------------------------
// Strategic-targets board (farm + non-farm tabs, sortable; full list on /targets)
// ---------------------------------------------------------------------------------------------
/** District targets shown next to the SERP figures on the full board (scheme catalogue slice 1, DATABASE_DESIGN §14.1.3). */
export interface BoardTargets {
  /** Column heading, e.g. "District target 2026-27". */
  heading: string;
  byProgramme: ReadonlyMap<string, { text: string; trust: TrustLevel; href: string }>;
}

export function TargetsBoard({ c, w, tab, sort, base, full, targets }: {
  c: Ctx; w: Widget; tab: string | null; sort: TargetSort; base: string; full: boolean; targets?: BoardTargets;
}) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const categories = settingList(w.settings, 'programme_categories');
  const active = tab && categories.includes(tab) ? tab : (categories[0] ?? null);
  const labels = pairLabels(c.locale, ind);
  const rowsOf = (cat: string) => targetRows(c.programmes, [cat], c.index, ind.code);
  const rows = active ? rowsOf(active) : [];
  const named = rows.map((r) => ({ ...r, name: programmeName(c.locale, r.programme) }));
  const sorted = sortTargets(named, sort, c.locale);
  const limit = full ? sorted.length : settingNumber(w.settings, 'limit', 8);
  const shown = sorted.slice(0, limit);
  const summary = summarise(rows);
  const anchor = full ? '' : '#w-targets';
  const id = full ? 'targets-full' : 'targets';
  const actions = (
    <div className="grid gap-2">
      <nav aria-label={c.t('dashboard.board.tabs')} className="seg">
        {categories.map((cat) => (
          <Link key={cat} href={boardHref(base, cat, sort, anchor)} aria-current={cat === active ? 'true' : undefined} scroll={false}>
            {c.t('dashboard.board.tab', { label: c.has(`programmes.categories.${cat}`) ? c.t(`programmes.categories.${cat}`) : cat, n: rowsOf(cat).length })}
          </Link>
        ))}
      </nav>
      <nav aria-label={c.t('dashboard.board.sortLabel')} className="seg">
        {(['lowest', 'largest', 'name'] as const).map((s) => (
          <Link key={s} href={boardHref(base, active, s, anchor)} aria-current={s === sort ? 'true' : undefined} scroll={false}>
            {c.t(`dashboard.board.sort.${s}`)}
          </Link>
        ))}
      </nav>
    </div>
  );
  return (
    <WidgetCard id={id} testId="targets-board" title={c.t('dashboard.widgets.targets_board.title')} intro={c.t('dashboard.widgets.targets_board.intro')} actions={actions}>
      {summary.withFigure === 0 && !(targets && targets.byProgramme.size > 0) ? <NoFigures c={c} board /> : (
        <>
          <p className="px-4 pt-3 text-sm text-muted" data-testid="board-summary">
            {c.t('dashboard.board.summary', { n: summary.programmes, withFigure: summary.withFigure })}
            {summary.notStarted > 0 ? ` · ${c.t('dashboard.board.notStarted', { n: summary.notStarted })}` : ''}
            {summary.notActive > 0 ? ` · ${c.t('dashboard.board.notActive', { n: summary.notActive })}` : ''}
          </p>
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={id}>
            <table className="data-table" data-testid="targets-table">
              <caption className="sr-only">{c.t('dashboard.widgets.targets_board.title')}</caption>
              <thead>
                <tr>
                  <th scope="col">{c.t('dashboard.table.programme')}</th>
                  <th scope="col" className="num">{labels.target}</th>
                  <th scope="col" className="num">{labels.achieved}</th>
                  <th scope="col">{c.t('dashboard.table.progress')}</th>
                  <th scope="col">{c.t('dashboard.table.source')}</th>
                  {targets ? <th scope="col" className="num">{targets.heading}</th> : null}
                </tr>
              </thead>
              <tbody>
                {shown.map((r) => (
                  <tr key={r.programme.code} data-programme={r.programme.code}>
                    <th scope="row" className="font-medium">
                      {r.name}
                      <span className="block text-xs font-normal text-muted">{c.t(`dashboard.board.states.${r.state}`)}</span>
                    </th>
                    <td className="num">{r.figure ? fmt(c, r.target, ind.unit) : '—'}</td>
                    <td className="num">{r.figure ? fmt(c, r.achieved, ind.unit) : '—'}</td>
                    <td className="min-w-[120px]">
                      <span className="tabular text-sm">{formatPct(r.pct, c.locale)}</span>
                      <Bar pct={r.pct} />
                    </td>
                    <td>
                      {r.figure ? (
                        <span className="grid gap-1">
                          <TrustBadge c={c} v={r.figure} />
                          <SourceLink c={c} v={r.figure} name={r.name} />
                        </span>
                      ) : <span className="text-xs text-muted">{c.t('dashboard.table.none')}</span>}
                    </td>
                    {targets ? <BoardTargetCell c={c} cell={targets.byProgramme.get(r.programme.code)} /> : null}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {!full && sorted.length > shown.length ? (
            <p className="px-4 py-3">
              <Link className="link text-sm" href={boardHref(`/d/${c.district}/targets`, active, sort)}>{c.t('dashboard.board.viewAll', { n: sorted.length })}</Link>
            </p>
          ) : null}
        </>
      )}
    </WidgetCard>
  );
}

function BoardTargetCell({ c, cell }: { c: Ctx; cell: BoardTargets['byProgramme'] extends ReadonlyMap<string, infer V> ? V | undefined : never }) {
  if (!cell) return <td className="num"><span className="text-xs text-muted">—</span></td>;
  return (
    <td className="num">
      <span className="grid justify-items-end gap-1">
        <Link href={cell.href} className="link tabular">{cell.text}</Link>
        <span className="trust" data-tone={trustTone(cell.trust)} data-trust={cell.trust}>{c.t(`dashboard.trust.${cell.trust}`)}</span>
      </span>
    </td>
  );
}

// ---------------------------------------------------------------------------------------------
// Livelihood activities by sector (pair × sector)
// ---------------------------------------------------------------------------------------------
export function SectorTable({ c, w }: { c: Ctx; w: Widget }) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const labels = pairLabels(c.locale, ind);
  const rows = [...c.index.list('district', ind.code)].sort((a, b) => (b.target_value ?? 0) - (a.target_value ?? 0));
  const note = c.locale === 'te' ? null : ind.definition_note_en;
  return (
    <WidgetCard id="sectors" testId="sector-table" title={c.t('dashboard.widgets.livelihood_sectors.title')} intro={c.t('dashboard.widgets.livelihood_sectors.intro')}>
      {rows.length === 0 ? <NoFigures c={c} /> : (
        <>
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="sectors">
            <table className="data-table">
              <caption className="sr-only">{c.t('dashboard.widgets.livelihood_sectors.title')}</caption>
              <thead>
                <tr>
                  <th scope="col">{c.t('dashboard.table.sector')}</th>
                  <th scope="col" className="num">{labels.target}</th>
                  <th scope="col" className="num">{labels.achieved}</th>
                  <th scope="col">{c.t('dashboard.table.progress')}</th>
                  <th scope="col">{c.t('dashboard.table.source')}</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((v) => {
                  const pct = progressPct(v.achieved_value, v.target_value);
                  const name = sectorLabel(c, v.sector_code);
                  return (
                    <tr key={v.sector_code}>
                      <th scope="row" className="font-medium">{name}</th>
                      <td className="num">{fmt(c, v.target_value, ind.unit)}</td>
                      <td className="num">{fmt(c, v.achieved_value, ind.unit)}</td>
                      <td className="min-w-[120px]"><span className="tabular text-sm">{formatPct(pct, c.locale)}</span><Bar pct={pct} /></td>
                      <td><span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={name} /></span></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          {note ? <p className="px-4 py-3 text-xs text-muted">{note}</p> : null}
        </>
      )}
    </WidgetCard>
  );
}

// ---------------------------------------------------------------------------------------------
// List of indicators (entrepreneurs, FNHW): district value, state value, source
// ---------------------------------------------------------------------------------------------
function IndicatorList({ c, codes, id, testId, title, intro, firstColumn, sectorIndicator }: {
  c: Ctx; codes: readonly string[]; id: string; testId: string; title: string; intro: string; firstColumn: string; sectorIndicator?: string;
}) {
  const items = codes.map((code) => c.indicators.get(code)).filter((i): i is Indicator => Boolean(i));
  const anyDistrict = items.some((i) => c.index.get('district', i.code) !== null);
  const sector = sectorIndicator ? c.indicators.get(sectorIndicator) : undefined;
  const sectorRows = sector ? [...c.index.list('district', sector.code)].sort((a, b) => (b.value ?? 0) - (a.value ?? 0)) : [];
  return (
    <WidgetCard id={id} testId={testId} title={title} intro={intro}>
      {!anyDistrict ? <NoFigures c={c} /> : (
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={id}>
          <table className="data-table">
            <caption className="sr-only">{title}</caption>
            <thead>
              <tr>
                <th scope="col">{firstColumn}</th>
                <th scope="col" className="num">{c.districtName}</th>
                <th scope="col" className="num">{c.t('dashboard.table.state')}</th>
                <th scope="col">{c.t('dashboard.table.source')}</th>
              </tr>
            </thead>
            <tbody>
              {items.map((i) => {
                const v = c.index.get('district', i.code);
                const st = c.index.get('state', i.code);
                const name = indicatorName(c.locale, i);
                return (
                  <tr key={i.code} data-indicator={i.code}>
                    <th scope="row" className="font-medium">{name}</th>
                    <td className="num">{fmt(c, mainNumber(v), i.unit)}</td>
                    <td className="num text-muted">{fmt(c, mainNumber(st), i.unit)}</td>
                    <td>{v ? <span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={name} /></span> : <span className="text-xs text-muted">{c.t('dashboard.table.none')}</span>}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
      {sector && sectorRows.length > 0 ? (
        <div className="border-t border-border-subtle">
          <h3 id={`${id}-sector`} className="px-4 pt-3 text-sm font-semibold">{c.t('dashboard.entrepreneurs.bySector')}</h3>
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={`${id}-sector`}>
            <table className="data-table">
              <caption className="sr-only">{indicatorName(c.locale, sector)}</caption>
              <thead>
                <tr>
                  <th scope="col">{c.t('dashboard.table.sector')}</th>
                  <th scope="col" className="num">{c.districtName}</th>
                  <th scope="col">{c.t('dashboard.table.source')}</th>
                </tr>
              </thead>
              <tbody>
                {sectorRows.map((v) => (
                  <tr key={v.sector_code}>
                    <th scope="row" className="font-medium">{sectorLabel(c, v.sector_code)}</th>
                    <td className="num">{fmt(c, v.value, sector.unit)}</td>
                    <td><span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={sectorLabel(c, v.sector_code)} /></span></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      ) : null}
    </WidgetCard>
  );
}

export function EntrepreneurSplit({ c, w }: { c: Ctx; w: Widget }) {
  const codes = [...(w.indicator_code ? [w.indicator_code] : []), ...w.sub_indicator_codes];
  const sectorIndicator = settingList(w.settings, 'sector_indicator')[0];
  return (
    <IndicatorList c={c} codes={codes} id="entrepreneurs" testId="entrepreneurs" title={c.t('dashboard.widgets.entrepreneur_split.title')}
      intro={c.t('dashboard.widgets.entrepreneur_split.intro')} firstColumn={c.t('dashboard.entrepreneurs.enterprises')}
      {...(sectorIndicator ? { sectorIndicator } : {})} />
  );
}

export function FnhwTable({ c, w }: { c: Ctx; w: Widget }) {
  const codes = [...w.sub_indicator_codes, ...(w.indicator_code ? [w.indicator_code] : [])];
  return (
    <IndicatorList c={c} codes={codes} id="fnhw" testId="fnhw" title={c.t('dashboard.widgets.fnhw.title')}
      intro={c.t('dashboard.widgets.fnhw.intro')} firstColumn={c.t('dashboard.table.intervention')} />
  );
}

// ---------------------------------------------------------------------------------------------
// Credit linkages per fund source (pair × programme, plus a sub indicator such as recovery %)
// ---------------------------------------------------------------------------------------------
export function CreditTable({ c, w }: { c: Ctx; w: Widget }) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const labels = pairLabels(c.locale, ind);
  const categories = settingList(w.settings, 'programme_category');
  const sub = w.sub_indicator_codes.map((code) => c.indicators.get(code)).find((i): i is Indicator => Boolean(i));
  const rows = c.programmes
    .filter((p) => categories.includes(p.category_code))
    .map((p) => ({ p, v: c.index.get('district', ind.code, p.code), r: sub ? c.index.get('district', sub.code, p.code) : null }))
    .filter((x) => x.v !== null || x.r !== null);
  return (
    <WidgetCard id="credit" testId="credit-table" title={c.t('dashboard.widgets.credit_linkages.title')} intro={c.t('dashboard.widgets.credit_linkages.intro')}>
      {rows.length === 0 ? <NoFigures c={c} /> : (
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="credit">
          <table className="data-table">
            <caption className="sr-only">{c.t('dashboard.widgets.credit_linkages.title')}</caption>
            <thead>
              <tr>
                <th scope="col">{c.t('dashboard.table.fund')}</th>
                <th scope="col" className="num">{labels.target}</th>
                <th scope="col" className="num">{labels.achieved}</th>
                <th scope="col">{c.t('dashboard.table.progress')}</th>
                {sub ? <th scope="col" className="num">{indicatorName(c.locale, sub)}</th> : null}
                <th scope="col">{c.t('dashboard.table.source')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map(({ p, v, r }) => {
                const pct = progressPct(v?.achieved_value ?? null, v?.target_value ?? null);
                const name = programmeName(c.locale, p);
                return (
                  <tr key={p.code} data-programme={p.code}>
                    <th scope="row" className="font-medium">{name}</th>
                    <td className="num">{fmt(c, v?.target_value ?? null, ind.unit)}</td>
                    <td className="num">{fmt(c, v?.achieved_value ?? null, ind.unit)}</td>
                    <td className="min-w-[120px]"><span className="tabular text-sm">{formatPct(pct, c.locale)}</span><Bar pct={pct} /></td>
                    {sub ? <td className="num">{fmt(c, r?.value ?? null, sub.unit)}</td> : null}
                    <td>{v ? <span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={name} /></span> : null}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </WidgetCard>
  );
}
