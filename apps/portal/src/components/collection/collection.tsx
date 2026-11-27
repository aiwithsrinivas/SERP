'use client';

import Link from 'next/link';
import { useEffect, useId, useMemo, useState, type ReactNode } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import {
  facetCounts, filterItems, groupItems, initialOpen, readView, selectedCount, sortItems, visibleSlice, writeView,
  type CollectionView, type FacetValue, type Selection, type SortSpec, type SortValue,
} from './logic';
import './collection.css';

/**
 * The shared "collection" pattern for long lists (owner request: no endless scrolling). Grouped, collapsible sections
 * (accordion buttons with aria-expanded) with a summary per group; inside, a responsive card grid that shows the first
 * `pageSize` items with "Show all N" in place; an optional cards / table toggle remembered per browser (localStorage,
 * try/catch); a sticky toolbar with search, filter chips, sort and quick stats that folds into a "Filters" panel on phones.
 *
 * The screen prepares everything on the server: each item brings its own card (and table row) already rendered, plus
 * search text, facet values and sort keys. This component only decides what is visible and in which order, so links,
 * trust badges and permission-checked actions stay server-rendered. Never sum across different units here (#87): group
 * summaries are whatever the screen passes.
 */

export interface CollectionItem {
  id: string;
  group: string;
  search?: string;
  facets?: Record<string, FacetValue>;
  sort?: Record<string, SortValue>;
  /** The card (server-rendered). */
  card: ReactNode;
  /** The table row (`<tr>`, server-rendered); the table view is offered only when every item has one. */
  row?: ReactNode;
  /**
   * The table row as plain cells instead (lighter: no second rendered copy of every item in the page payload). Used
   * when `row` is absent.
   */
  cells?: Cell[];
}

/** One table cell as data: text, optionally a link, a muted second line, a status tone, right-aligned numbers. */
export type Cell = string | { text: string; href?: string; sub?: string; tone?: 'ok' | 'warn' | 'bad' | 'info' | 'ref' | 'muted'; num?: boolean; testId?: string };

export interface CollectionGroup {
  id: string;
  title: string;
  /** Under the title (e.g. "34 programmes · 30 with a figure"). */
  subtitle?: string;
  /** Right side of the group header (e.g. a slim distribution bar). Not inside the toggle button. */
  summary?: ReactNode;
}

export interface CollectionFacet {
  id: string;
  label: string;
  options: { value: string; label: string }[];
}

export interface CollectionSortOption extends SortSpec {
  label: string;
}

export function Collection({
  id, label, groups, items, facets = [], sorts = [], initialSort, search = true, pageSize = 12, open = 'first',
  columns, stats, actions, empty, testId = 'collection', initialSelection, flat = false, defaultView = 'cards', level = 3, initialQuery = '',
}: {
  id: string;
  label: string;
  groups: CollectionGroup[];
  items: CollectionItem[];
  facets?: CollectionFacet[];
  sorts?: CollectionSortOption[];
  initialSort?: string;
  search?: boolean;
  pageSize?: number;
  open?: 'all' | 'first' | string[];
  /** Table header cells; with them (and a row on every item) the cards / table toggle appears. */
  columns?: { label: string; className?: string }[];
  stats?: ReactNode;
  /** Extra controls at the end of the toolbar (e.g. a link to the full list). */
  actions?: ReactNode;
  /** Shown instead of everything when there are no items at all. */
  empty?: ReactNode;
  testId?: string;
  initialSelection?: Record<string, string[]>;
  /** One group without an accordion header. */
  flat?: boolean;
  defaultView?: CollectionView;
  /** Heading level of the group headers (2 on a page whose sections are the groups, 3 inside a widget). */
  level?: 2 | 3;
  /** Search text to start with (e.g. from a `?q=` link). */
  initialQuery?: string;
}) {
  const t = useTranslations('collection');
  const locale = useLocale();
  const uid = useId().replace(/:/g, '');
  const storageKey = `serp.collection.${id}.view`;
  const tableable = Boolean(columns && columns.length > 0 && items.length > 0 && items.every((i) => i.row !== undefined || i.cells !== undefined));

  const [query, setQuery] = useState(initialQuery);
  const [selection, setSelection] = useState<Selection>(initialSelection ?? {});
  const [sortId, setSortId] = useState<string | null>(initialSort ?? sorts[0]?.id ?? null);
  const [view, setView] = useState<CollectionView>(defaultView);
  const [filtersOpen, setFiltersOpen] = useState(false);
  const [expanded, setExpanded] = useState<ReadonlySet<string>>(new Set());
  const counts0 = useMemo(() => groups.map((g) => ({ id: g.id, count: items.filter((i) => i.group === g.id).length })), [groups, items]);
  const [openGroups, setOpenGroups] = useState<ReadonlySet<string>>(() => new Set(flat ? groups.map((g) => g.id) : initialOpen(counts0, open)));

  // The remembered view is read after hydration (the server does not know it), so the first paint matches the server.
  useEffect(() => {
    if (!tableable) return;
    const remembered = readView(typeof window === 'undefined' ? null : window.localStorage, storageKey, defaultView);
    if (remembered !== defaultView) setView(remembered);
  }, [tableable, storageKey, defaultView]);

  const spec = sorts.find((s) => s.id === sortId) ?? null;
  const filtered = useMemo(() => sortItems(filterItems(items, search ? query : '', selection), spec, locale), [items, query, selection, spec, locale, search]);
  const byGroup = useMemo(() => groupItems(filtered, groups.map((g) => g.id)), [filtered, groups]);
  const nSelected = selectedCount(selection);
  const filtering = (search && query.trim() !== '') || nSelected > 0;
  const shownView: CollectionView = tableable ? view : 'cards';

  if (items.length === 0) return <>{empty ?? null}</>;

  const openAll = () => setOpenGroups(new Set(groups.map((g) => g.id)));
  const toggleChip = (facet: string, value: string) => {
    openAll();
    setSelection((prev) => {
      const cur = prev[facet] ?? [];
      const next = cur.includes(value) ? cur.filter((v) => v !== value) : [...cur, value];
      return { ...prev, [facet]: next };
    });
  };
  const clear = () => { setQuery(''); setSelection({}); };
  const chooseView = (v: CollectionView) => {
    setView(v);
    writeView(typeof window === 'undefined' ? null : window.localStorage, storageKey, v);
  };
  const toggleGroup = (g: string) => setOpenGroups((prev) => {
    const next = new Set(prev);
    if (next.has(g)) next.delete(g); else next.add(g);
    return next;
  });
  const setAll = (isOpen: boolean) => setOpenGroups(new Set(isOpen ? groups.map((g) => g.id) : []));
  const toggleExpanded = (g: string) => setExpanded((prev) => {
    const next = new Set(prev);
    if (next.has(g)) next.delete(g); else next.add(g);
    return next;
  });

  const hasControls = search || facets.length > 0 || sorts.length > 1 || tableable;
  const panelId = `${uid}-filters`;

  return (
    <div className="col" data-testid={testId} data-view={shownView}>
      {hasControls || stats ? (
        <div className="col-toolbar" role="search" aria-label={t('toolbar', { name: label })}>
          <div className="col-toolbar-row">
            {search ? (
              <div className="col-search">
                <label htmlFor={`${uid}-q`} className="sr-only">{t('search')}</label>
                <span className="col-search-ic" aria-hidden="true">
                  <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="2"><circle cx="11" cy="11" r="7" /><path d="m20 20-3.5-3.5" /></svg>
                </span>
                <input id={`${uid}-q`} type="search" className="input col-search-input" value={query} placeholder={t('searchPlaceholder')}
                  onChange={(e) => { setQuery(e.target.value); if (e.target.value.trim()) openAll(); }} data-testid={`${testId}-search`} maxLength={100} autoComplete="off" />
              </div>
            ) : null}
            {facets.length > 0 || sorts.length > 1 ? (
              <button type="button" className="btn btn-ghost btn-sm col-filters-toggle" aria-expanded={filtersOpen} aria-controls={panelId}
                onClick={() => setFiltersOpen((v) => !v)}>
                {nSelected > 0 ? t('filtersN', { n: nSelected }) : t('filters')}
              </button>
            ) : null}
            {tableable ? (
              <div className="col-seg" role="group" aria-label={t('view')}>
                {(['cards', 'table'] as const).map((v) => (
                  <button key={v} type="button" aria-pressed={shownView === v} onClick={() => chooseView(v)} data-testid={`${testId}-view-${v}`}>
                    {t(v)}
                  </button>
                ))}
              </div>
            ) : null}
            {actions}
          </div>
          {facets.length > 0 || sorts.length > 1 ? (
            <div id={panelId} className="col-filters" data-open={filtersOpen}>
              {facets.map((f) => {
                const counts = facetCounts(items, f.id, search ? query : '', selection);
                const chosen = selection[f.id] ?? [];
                return (
                  <div key={f.id} className="col-facet" role="group" aria-labelledby={`${uid}-f-${f.id}`}>
                    <span id={`${uid}-f-${f.id}`} className="col-facet-label">{f.label}</span>
                    {f.options.map((o) => {
                      const n = counts.get(o.value) ?? 0;
                      const on = chosen.includes(o.value);
                      if (n === 0 && !on) return null;
                      return (
                        <button key={o.value} type="button" className="col-chip" aria-pressed={on} onClick={() => toggleChip(f.id, o.value)}
                          data-facet={f.id} data-value={o.value}>
                          {o.label}<span className="col-chip-n" aria-label={t('chipCount', { n })}>{n}</span>
                        </button>
                      );
                    })}
                  </div>
                );
              })}
              {sorts.length > 1 ? (
                <div className="col-sort">
                  <label htmlFor={`${uid}-sort`} className="col-facet-label">{t('sort')}</label>
                  <select id={`${uid}-sort`} className="input col-sort-select" value={sortId ?? ''} onChange={(e) => setSortId(e.target.value)}
                    data-testid={`${testId}-sort`}>
                    {sorts.map((s) => <option key={s.id} value={s.id}>{s.label}</option>)}
                  </select>
                </div>
              ) : null}
            </div>
          ) : null}
          <div className="col-statusline">
            <p role="status" aria-live="polite" className="col-result" data-testid={`${testId}-count`}>
              {t('showing', { n: filtered.length, total: items.length })}
            </p>
            {stats ? <div className="col-stats">{stats}</div> : null}
            {filtering ? <button type="button" className="col-linkbtn" onClick={clear}>{t('clear')}</button> : null}
            {!flat && groups.length > 1 ? (
              <span className="col-allbtns">
                <button type="button" className="col-linkbtn" onClick={() => setAll(true)}>{t('openAll')}</button>
                <button type="button" className="col-linkbtn" onClick={() => setAll(false)}>{t('closeAll')}</button>
              </span>
            ) : null}
          </div>
        </div>
      ) : null}

      {filtered.length === 0 ? (
        <div className="col-nomatch" data-testid={`${testId}-nomatch`}>
          <p className="font-semibold">{t('noMatches')}</p>
          <p className="text-sm text-muted">{t('noMatchesBody')}</p>
          <button type="button" className="btn btn-ghost btn-sm" onClick={clear}>{t('clear')}</button>
        </div>
      ) : (
        <div className="col-groups">
          {groups.map((g) => {
            const all = byGroup.get(g.id) ?? [];
            if (all.length === 0 && filtering) return null;
            const total = counts0.find((c) => c.id === g.id)?.count ?? 0;
            if (total === 0) return null;
            const isOpen = flat || openGroups.has(g.id);
            const isExpanded = expanded.has(g.id);
            const { shown, hidden } = visibleSlice(all, pageSize, isExpanded);
            const head = `${uid}-g-${g.id.replace(/[^a-zA-Z0-9_-]/g, '_')}`;
            const body = (
              <>
                {shownView === 'cards' ? (
                  <ul className="col-grid" aria-label={g.title}>
                    {shown.map((i) => <li key={i.id} className="col-cell" data-item={i.id}>{i.card}</li>)}
                  </ul>
                ) : (
                  <div className="table-wrap col-tablewrap" tabIndex={0} role="region" aria-label={g.title}>
                    <table className="data-table col-table" data-testid={`${testId}-table`}>
                      <caption className="sr-only">{g.title}</caption>
                      <thead><tr>{columns!.map((c, n) => <th key={n} scope="col" className={c.className}>{c.label}</th>)}</tr></thead>
                      <tbody>{shown.map((i) => (i.row !== undefined ? <RowSlot key={i.id}>{i.row}</RowSlot> : <CellRow key={i.id} cells={i.cells ?? []} />))}</tbody>
                    </table>
                  </div>
                )}
                {hidden > 0 || isExpanded ? (
                  <div className="col-morebar">
                    <button type="button" className="col-more" aria-expanded={isExpanded} onClick={() => toggleExpanded(g.id)}
                      data-testid={`${testId}-more`}>
                      {isExpanded ? t('showFewer') : t('showAll', { n: all.length })}
                    </button>
                  </div>
                ) : null}
              </>
            );
            if (flat) return <div key={g.id} className="col-flat" data-group={g.id}>{body}</div>;
            return (
              <section key={g.id} className="col-group" data-group={g.id} data-open={isOpen} data-testid={`${testId}-group`}>
                <div className="col-group-head">
                  <Heading level={level} className="col-group-h">
                    <button type="button" id={`${head}-btn`} className="col-group-btn" aria-expanded={isOpen} aria-controls={`${head}-panel`}
                      onClick={() => toggleGroup(g.id)} data-testid={`${testId}-group-toggle`}>
                      <span className="col-chev" aria-hidden="true" />
                      <span className="col-group-title">{g.title}</span>
                      <span className="col-count">{filtering ? t('inGroup', { n: all.length, total }) : total}</span>
                    </button>
                  </Heading>
                  {g.subtitle ? <p className="col-group-sub">{g.subtitle}</p> : null}
                  {g.summary ? <div className="col-group-summary">{g.summary}</div> : null}
                </div>
                <div id={`${head}-panel`} role="region" aria-labelledby={`${head}-btn`} hidden={!isOpen} className="col-group-body">
                  {isOpen ? body : null}
                </div>
              </section>
            );
          })}
        </div>
      )}
    </div>
  );
}

function Heading({ level, className, children }: { level: 2 | 3; className: string; children: ReactNode }) {
  return level === 2 ? <h2 className={className}>{children}</h2> : <h3 className={className}>{children}</h3>;
}

/** A table row drawn from plain cells (the first cell is the row header). */
function CellRow({ cells }: { cells: Cell[] }) {
  return (
    <tr>
      {cells.map((c, n) => {
        const cell = typeof c === 'string' ? { text: c } : c;
        const body = (
          <>
            {cell.href ? <Link href={cell.href} className="link">{cell.text}</Link>
              : cell.tone ? <span className="col-tag" data-tone={cell.tone}>{cell.text}</span> : cell.text}
            {cell.sub ? <span className="block text-xs text-muted">{cell.sub}</span> : null}
          </>
        );
        const cls = cell.num ? 'num' : undefined;
        return n === 0
          ? <th key={n} scope="row" className="font-medium" data-testid={cell.testId}>{body}</th>
          : <td key={n} className={cls} data-testid={cell.testId}>{body}</td>;
      })}
    </tr>
  );
}

/** A server-rendered `<tr>` passed through as is. */
function RowSlot({ children }: { children: ReactNode }) {
  return <>{children}</>;
}
