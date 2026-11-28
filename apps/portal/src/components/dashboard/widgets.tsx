import Link from 'next/link';
import type { ReactNode } from 'react';
import {
  SECTOR_CODES, mainNumber, progressPct, settingList, settingNumber, summarise, targetRows,
  type DashboardValue, type FigureIndex, type Indicator, type Programme, type TargetRow, type TargetSort, type TrustLevel, type Widget,
} from '@serp/db/dashboard';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColDistribution, ColStats, type Tone } from '@/components/collection/parts';
import '@/components/collection/collection.css';
import { EmptyState } from '@/components/empty-state';
import {
  badgeDate, barWidth, boardHref, formatFigure, formatPct, indicatorName, pairLabels, programmeName, trustTone,
} from '@/lib/dashboard-view';
import { updateHref } from '@/lib/figure-forms';
import './dashboard.css';

/**
 * Server-rendered widgets of the District overview (PD template; DATABASE_DESIGN §14.1.1). Every number shows its trust
 * badge (level · source · date) and links to its source row; bars are decorative (aria-hidden) and every value is also
 * text, so a table or a card is the accessible form of each chart (WCAG 1.1.1, 1.4.1). Holders of proj.aggregate.create
 * get an *Update* action on every figure (OPEN_DECISIONS #162): the record form, already pointed at that indicator and
 * programme or sector, pre-filled with the value shown now. Register counts are not typed (no Update).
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
  /** The viewer holds proj.aggregate.create district-wide: every figure gets an Update action. */
  canUpdate?: boolean;
  /** The screen Update comes back to (an in-district path). */
  from?: string;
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

/** *Update* of one figure (indicator × programme × sector), for holders of proj.aggregate.create; never for a register count. */
export function UpdateLink({ c, indicator, programme = null, sector = null, value, name }: {
  c: Ctx; indicator: string; programme?: string | null; sector?: string | null; value: DashboardValue | null; name: string;
}) {
  if (!c.canUpdate || value?.source_system === 'register') return null;
  return (
    <Link href={updateHref(c.district, { indicator, programme, sector }, c.from ?? null)} className="col-act col-act-primary"
      data-testid="update-figure" data-indicator={indicator} data-programme={programme ?? undefined} data-sector={sector ?? undefined}
      aria-label={c.t('dashboard.update.of', { name })}>
      {c.t('dashboard.update.label')}
    </Link>
  );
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
export function KpiTile({ c, w, size }: { c: Ctx; w: Widget; size?: 'small' | 'medium' | 'large' }) {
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
    <article className="card kpi" data-testid="kpi" data-indicator={ind.code} aria-labelledby={`kpi-${w.seq}`} data-size={size && size !== 'small' ? size : undefined}>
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
        <UpdateLink c={c} indicator={ind.code} programme={ind.dimension === 'programme' ? w.programme_code : null} value={fig} name={title} />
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
// Strategic-targets board: farm / non-farm groups of programme cards (collection pattern), full list on /targets
// ---------------------------------------------------------------------------------------------
/** District targets shown next to the SERP figures (scheme catalogue slice 1, DATABASE_DESIGN §14.1.3). */
export interface BoardTargets {
  /** Label, e.g. "District target 2026-27". */
  heading: string;
  byProgramme: ReadonlyMap<string, { text: string; trust: TrustLevel; href: string }>;
  /** Where to set a target for a programme that has none (null = the viewer may not set targets). */
  setHref?: ((code: string) => string) | null;
}

const STATE_TONE: Record<string, Tone> = { met: 'ok', in_progress: 'info', not_started: 'warn', not_active: 'muted', none: 'muted' };
const BOARD_STATES = ['met', 'in_progress', 'not_started', 'not_active', 'none'] as const;

function stateOf(r: TargetRow): (typeof BOARD_STATES)[number] {
  return r.figure ? r.state : 'none';
}

export function TargetsBoard({ c, w, tab, sort, full, targets }: {
  c: Ctx; w: Widget; tab: string | null; sort: TargetSort; base?: string; full: boolean; targets?: BoardTargets;
}) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const categories = settingList(w.settings, 'programme_categories');
  const active = tab && categories.includes(tab) ? tab : (categories[0] ?? null);
  const labels = pairLabels(c.locale, ind);
  const catLabel = (cat: string) => (c.has(`programmes.categories.${cat}`) ? c.t(`programmes.categories.${cat}`) : cat);
  const stateLabel = (s: string) => (s === 'none' ? c.t('dashboard.table.none') : c.t(`dashboard.board.states.${s}`));
  const byCat = categories.map((cat) => ({ cat, rows: targetRows(c.programmes, [cat], c.index, ind.code) }));
  const all = byCat.flatMap((x) => x.rows);
  const summary = summarise(all);
  const limit = settingNumber(w.settings, 'limit', 8);
  const id = full ? 'targets-full' : 'targets';
  const anyTarget = Boolean(targets && targets.byProgramme.size > 0);
  const showBoard = summary.withFigure > 0 || anyTarget || Boolean(c.canUpdate) || Boolean(targets?.setHref);

  const items: CollectionItem[] = byCat.flatMap(({ cat, rows }) => rows.map((r) => {
    const name = programmeName(c.locale, r.programme);
    const st = stateOf(r);
    const target = targets?.byProgramme.get(r.programme.code);
    const setHref = !target && targets?.setHref ? targets.setHref(r.programme.code) : null;
    const pctText = formatPct(r.pct, c.locale);
    const targetBit = target ? (
      <Link href={target.href} className="link text-xs" data-testid="target-link">
        {targets!.heading}: <span className="tabular">{target.text}</span><span className="sr-only"> ({name})</span>
      </Link>
    ) : null;
    const update = <UpdateLink c={c} indicator={ind.code} programme={r.programme.code} value={r.figure} name={name} />;
    const setTarget = setHref ? (
      <Link href={setHref} className="col-act" data-testid="set-target" aria-label={c.t('dashboard.board.setTargetOf', { name })}>{c.t('dashboard.board.setTarget')}</Link>
    ) : target ? (
      <Link href={target.href} className="col-act" data-testid="change-target" aria-label={c.t('dashboard.board.changeTargetOf', { name })}>{c.t('dashboard.board.changeTarget')}</Link>
    ) : null;
    return {
      id: r.programme.code,
      group: cat,
      search: [name, r.programme.full_name_en ?? '', r.programme.name_en, r.programme.code].join(' '),
      facets: { state: st, trust: r.figure?.trust_level ?? 'none' },
      sort: { pct: r.pct, target: r.target, name },
      card: (
        <ColCard testId="target-card" data={{ programme: r.programme.code, state: st }} title={name}
          href={r.figure?.report_id ? figureHref(c, r.figure.report_id) : null} tone={STATE_TONE[st]}
          chips={<ColChip tone={STATE_TONE[st]}>{stateLabel(st)}</ColChip>}
          value={r.figure ? fmt(c, r.achieved, ind.unit) : '—'}
          valueNote={r.figure ? `${labels.achieved} · ${c.t('dashboard.overview.ofTarget', { target: fmt(c, r.target, ind.unit) })} ${labels.target}` : c.t('dashboard.table.none')}
          progress={r.figure ? { pct: r.pct, label: pctText, tone: r.state === 'met' ? 'ok' : 'info' } : null}
          footer={<>{r.figure ? <TrustBadge c={c} v={r.figure} /> : null}{targetBit}</>}
          actions={update || setTarget ? <>{update}{setTarget}</> : null} />
      ),
      // The table form (full board only) as plain cells: no second rendered copy of every card in the page payload.
      ...(full ? {
        cells: [
          { text: name, sub: stateLabel(st), ...(r.figure?.report_id ? { href: figureHref(c, r.figure.report_id) } : {}) },
          { text: r.figure ? fmt(c, r.target, ind.unit) : '—', num: true },
          { text: r.figure ? fmt(c, r.achieved, ind.unit) : '—', num: true },
          { text: pctText, num: true },
          r.figure ? { text: c.t('dashboard.badge', { trust: c.t(`dashboard.trust.${r.figure.trust_level}`), source: sourceLabel(c, r.figure.source_system), date: badgeDate(c.locale, r.figure) }), tone: STATE_TONE[st] === 'ok' ? 'ok' : 'info' as const } : c.t('dashboard.table.none'),
          ...(targets ? [target ? { text: target.text, href: target.href, num: true } : setHref ? { text: c.t('dashboard.board.setTarget'), href: setHref } : '—'] : []),
          ...(c.canUpdate ? [c.canUpdate && r.figure?.source_system !== 'register' ? { text: c.t('dashboard.update.label'), href: updateHref(c.district, { indicator: ind.code, programme: r.programme.code }, c.from ?? null) } : ''] : []),
        ],
      } : {}),
    };
  }));

  const groups = byCat.map(({ cat, rows }) => {
    const s = summarise(rows);
    const count = (st: string) => rows.filter((r) => stateOf(r) === st).length;
    return {
      id: cat,
      title: catLabel(cat),
      subtitle: c.t('dashboard.board.summary', { n: s.programmes, withFigure: s.withFigure }),
      summary: (
        <ColDistribution label={c.t('dashboard.board.distribution', { group: catLabel(cat) })}
          parts={BOARD_STATES.map((st) => ({ label: stateLabel(st), n: count(st), tone: STATE_TONE[st]! }))} />
      ),
    };
  });

  const columns = [
    { label: c.t('dashboard.table.programme') }, { label: labels.target, className: 'num' }, { label: labels.achieved, className: 'num' },
    { label: c.t('dashboard.table.progress') }, { label: c.t('dashboard.table.source') },
    ...(targets ? [{ label: targets.heading, className: 'num' }] : []),
    ...(c.canUpdate ? [{ label: c.t('dashboard.table.actions') }] : []),
  ];

  return (
    <WidgetCard id={id} testId="targets-board" title={c.t('dashboard.widgets.targets_board.title')} intro={c.t('dashboard.widgets.targets_board.intro')}
      actions={!full ? <Link className="btn btn-ghost btn-sm" href={boardHref(`/d/${c.district}/targets`, active, sort)} data-testid="board-full">{c.t('dashboard.board.viewAll', { n: all.length })}</Link> : null}>
      {!showBoard ? <NoFigures c={c} board /> : (
        <div className="grid gap-3 p-3 sm:p-4">
          <p className="text-sm text-muted" data-testid="board-summary">
            {c.t('dashboard.board.summary', { n: summary.programmes, withFigure: summary.withFigure })}
            {summary.notStarted > 0 ? ` · ${c.t('dashboard.board.notStarted', { n: summary.notStarted })}` : ''}
            {summary.notActive > 0 ? ` · ${c.t('dashboard.board.notActive', { n: summary.notActive })}` : ''}
          </p>
          <Collection id={full ? 'targets-full' : 'targets-widget'} testId="targets" label={c.t('dashboard.widgets.targets_board.title')}
            groups={groups} items={items} {...(full ? { columns } : {})} pageSize={full ? 12 : limit} open={full ? 'all' : (active ? [active] : 'first')}
            initialSort={sort}
            sorts={(['lowest', 'largest', 'name'] as const).map((s) => ({
              id: s, label: c.t(`dashboard.board.sort.${s}`), key: s === 'lowest' ? 'pct' : s === 'largest' ? 'target' : 'name', dir: s === 'largest' ? 'desc' as const : 'asc' as const,
            }))}
            facets={[
              { id: 'state', label: c.t('dashboard.board.stateFacet'), options: BOARD_STATES.map((st) => ({ value: st, label: stateLabel(st) })) },
              { id: 'trust', label: c.t('dashboard.trustTitle'), options: [
                ...(['reference', 'reported', 'verified', 'approved', 'published'] as const).map((l) => ({ value: l, label: c.t(`dashboard.trust.${l}`) })),
                { value: 'none', label: c.t('dashboard.table.none') },
              ] },
            ]}
            stats={<ColStats items={[
              { label: c.t('dashboard.board.stats.programmes'), value: summary.programmes },
              { label: c.t('dashboard.board.stats.withFigure'), value: summary.withFigure },
              { label: c.t('dashboard.board.states.met'), value: summary.met },
              { label: c.t('dashboard.board.states.not_started'), value: summary.notStarted },
            ]} />} />
        </div>
      )}
    </WidgetCard>
  );
}

// ---------------------------------------------------------------------------------------------
// Livelihood activities by sector (pair × sector)
// ---------------------------------------------------------------------------------------------
export function SectorTable({ c, w }: { c: Ctx; w: Widget }) {
  const ind = w.indicator_code ? c.indicators.get(w.indicator_code) : undefined;
  if (!ind) return null;
  const labels = pairLabels(c.locale, ind);
  const listed = [...c.index.list('district', ind.code)].sort((a, b) => (b.target_value ?? 0) - (a.target_value ?? 0));
  // A recorder also sees the sectors without a figure yet, each with Update (SCHEME_CATALOGUE §3 vocabulary, #85).
  const rows: { sector: string; v: DashboardValue | null }[] = [
    ...listed.map((v) => ({ sector: v.sector_code ?? '', v })),
    ...(c.canUpdate ? SECTOR_CODES.filter((s) => !listed.some((v) => v.sector_code === s)).map((s) => ({ sector: s, v: null })) : []),
  ];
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
                  {c.canUpdate ? <th scope="col">{c.t('dashboard.table.actions')}</th> : null}
                </tr>
              </thead>
              <tbody>
                {rows.map(({ sector, v }) => {
                  const pct = v ? progressPct(v.achieved_value, v.target_value) : null;
                  const name = sectorLabel(c, sector);
                  return (
                    <tr key={sector} data-sector={sector}>
                      <th scope="row" className="font-medium">{name}</th>
                      <td className="num">{fmt(c, v?.target_value ?? null, ind.unit)}</td>
                      <td className="num">{fmt(c, v?.achieved_value ?? null, ind.unit)}</td>
                      <td className="min-w-[120px]"><span className="tabular text-sm">{formatPct(pct, c.locale)}</span><Bar pct={pct} /></td>
                      <td>{v ? <span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={name} /></span> : <span className="text-xs text-muted">{c.t('dashboard.table.none')}</span>}</td>
                      {c.canUpdate ? <td><UpdateLink c={c} indicator={ind.code} sector={sector} value={v} name={name} /></td> : null}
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
      {!anyDistrict && !c.canUpdate ? <NoFigures c={c} /> : (
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={id}>
          <table className="data-table">
            <caption className="sr-only">{title}</caption>
            <thead>
              <tr>
                <th scope="col">{firstColumn}</th>
                <th scope="col" className="num">{c.districtName}</th>
                <th scope="col" className="num">{c.t('dashboard.table.state')}</th>
                <th scope="col">{c.t('dashboard.table.source')}</th>
                {c.canUpdate ? <th scope="col">{c.t('dashboard.table.actions')}</th> : null}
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
                    {c.canUpdate ? <td>{i.dimension === 'none' ? <UpdateLink c={c} indicator={i.code} value={v} name={name} /> : null}</td> : null}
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
                  {c.canUpdate ? <th scope="col">{c.t('dashboard.table.actions')}</th> : null}
                </tr>
              </thead>
              <tbody>
                {sectorRows.map((v) => (
                  <tr key={v.sector_code}>
                    <th scope="row" className="font-medium">{sectorLabel(c, v.sector_code)}</th>
                    <td className="num">{fmt(c, v.value, sector.unit)}</td>
                    <td><span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={sectorLabel(c, v.sector_code)} /></span></td>
                    {c.canUpdate ? <td><UpdateLink c={c} indicator={sector.code} sector={v.sector_code} value={v} name={sectorLabel(c, v.sector_code)} /></td> : null}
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
    .filter((x) => c.canUpdate || x.v !== null || x.r !== null);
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
                {c.canUpdate ? <th scope="col">{c.t('dashboard.table.actions')}</th> : null}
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
                    {sub ? (
                      <td className="num">
                        <span className="grid justify-items-end gap-1">
                          <span>{fmt(c, r?.value ?? null, sub.unit)}</span>
                          {sub.dimension === 'programme' ? <UpdateLink c={c} indicator={sub.code} programme={p.code} value={r} name={`${name} · ${indicatorName(c.locale, sub)}`} /> : null}
                        </span>
                      </td>
                    ) : null}
                    <td>{v ? <span className="grid gap-1"><TrustBadge c={c} v={v} /><SourceLink c={c} v={v} name={name} /></span> : null}</td>
                    {c.canUpdate ? (
                      <td>
                        <span className="flex flex-wrap gap-1.5">
                          <UpdateLink c={c} indicator={ind.code} programme={p.code} value={v} name={name} />
                        </span>
                      </td>
                    ) : null}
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

// ---------------------------------------------------------------------------------------------
// Dashboard designer widgets (DATABASE_DESIGN §14.1.5): a table of chosen indicators and a text note (te + en)
// ---------------------------------------------------------------------------------------------
const ownTitle = (c: Ctx, w: Widget) => (c.locale === 'te' && w.title_te ? w.title_te : w.title_en);

/** Any registry indicators in one table (district value, state value, source), under the designer's own title. */
export function IndicatorTable({ c, w }: { c: Ctx; w: Widget }) {
  return (
    <IndicatorList c={c} codes={w.sub_indicator_codes} id={`itable-${w.seq}`} testId="indicator-table"
      title={ownTitle(c, w) ?? c.t('dashboardDesigner.widget.tableTitle')} intro="" firstColumn={c.t('dashboardDesigner.widget.indicatorColumn')} />
  );
}

/** A plain-text note (never HTML): Telugu when the screen is Telugu and a Telugu text exists, else the English text. */
export function TextNote({ c, w }: { c: Ctx; w: Widget }) {
  const id = `note-${w.seq}`;
  const te = c.locale === 'te' && Boolean(w.body_te);
  const title = ownTitle(c, w);
  return (
    <section className="card min-w-0 dd-note" aria-labelledby={id} data-testid="text-note" data-seq={w.seq}>
      <div className="widget-head">
        <h2 id={id} className="text-base font-semibold" lang={c.locale === 'te' && title && !w.title_te ? 'en' : undefined}>
          {title ?? c.t('dashboardDesigner.widget.noteTitle')}
        </h2>
      </div>
      <p className="dd-note-body" lang={c.locale === 'te' && !te ? 'en' : undefined}>{te ? w.body_te : w.body_en}</p>
    </section>
  );
}
