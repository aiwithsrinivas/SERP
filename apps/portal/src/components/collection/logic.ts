/**
 * Pure logic of the shared collection pattern (search, filter chips, sort, groups, "show all"): no React, no DOM, so it is
 * unit-tested in test/collection.test.ts and runs the same in the browser. Nothing here knows a module, a district or a
 * unit: items carry their own search text, facet values and sort keys, prepared on the server by each screen.
 */

export type FacetValue = string | readonly string[] | null | undefined;
export type SortValue = string | number | null | undefined;

export interface ItemLike {
  id: string;
  group: string;
  search?: string;
  facets?: Readonly<Record<string, FacetValue>>;
  sort?: Readonly<Record<string, SortValue>>;
}

export interface SortSpec {
  id: string;
  /** Key in item.sort. */
  key: string;
  dir: 'asc' | 'desc';
}

export type Selection = Readonly<Record<string, readonly string[]>>;

/** Lower-case, accent-free text for matching (Telugu is left as is; only combining Latin accents are removed). */
export function normalise(text: string): string {
  return text.normalize('NFKD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/\s+/g, ' ').trim();
}

/** Every word of the query must occur in the item's search text. */
export function matchesQuery(item: ItemLike, query: string): boolean {
  const words = normalise(query).split(' ').filter(Boolean);
  if (words.length === 0) return true;
  const hay = normalise(item.search ?? '');
  return words.every((w) => hay.includes(w));
}

const valuesOf = (v: FacetValue): readonly string[] => (v === null || v === undefined ? [] : typeof v === 'string' ? [v] : v);

/** OR within a facet, AND across facets; a facet with nothing selected does not filter. */
export function matchesSelection(item: ItemLike, selection: Selection): boolean {
  for (const [facet, chosen] of Object.entries(selection)) {
    if (chosen.length === 0) continue;
    const have = valuesOf(item.facets?.[facet]);
    if (!have.some((v) => chosen.includes(v))) return false;
  }
  return true;
}

export function filterItems<T extends ItemLike>(items: readonly T[], query: string, selection: Selection): T[] {
  return items.filter((i) => matchesQuery(i, query) && matchesSelection(i, selection));
}

/**
 * How many of the items (after search and the OTHER facets' selections) carry each value of a facet, so a chip shows
 * what choosing it would give.
 */
export function facetCounts(items: readonly ItemLike[], facet: string, query: string, selection: Selection): Map<string, number> {
  const others: Record<string, readonly string[]> = { ...selection, [facet]: [] };
  const counts = new Map<string, number>();
  for (const i of items) {
    if (!matchesQuery(i, query) || !matchesSelection(i, others)) continue;
    for (const v of valuesOf(i.facets?.[facet])) counts.set(v, (counts.get(v) ?? 0) + 1);
  }
  return counts;
}

/** Stable sort by one key; empty values (null, undefined, '') always last, whatever the direction. */
export function sortItems<T extends ItemLike>(items: readonly T[], spec: SortSpec | null, locale = 'en'): T[] {
  if (!spec) return [...items];
  const sign = spec.dir === 'asc' ? 1 : -1;
  return items
    .map((item, index) => ({ item, index }))
    .sort((a, b) => {
      const x = a.item.sort?.[spec.key];
      const y = b.item.sort?.[spec.key];
      const xe = x === null || x === undefined || x === '';
      const ye = y === null || y === undefined || y === '';
      if (xe || ye) return xe === ye ? a.index - b.index : xe ? 1 : -1;
      const c = typeof x === 'number' && typeof y === 'number' ? x - y : String(x).localeCompare(String(y), locale, { numeric: true });
      return c === 0 ? a.index - b.index : sign * c;
    })
    .map((x) => x.item);
}

/** Items per group, in the groups' order; groups without a match are kept (with no items) so counts can say 0. */
export function groupItems<T extends ItemLike>(items: readonly T[], groupIds: readonly string[]): Map<string, T[]> {
  const out = new Map<string, T[]>(groupIds.map((g) => [g, []]));
  for (const i of items) out.get(i.group)?.push(i);
  return out;
}

/** The items a group shows: the first `pageSize`, or all when expanded. */
export function visibleSlice<T>(items: readonly T[], pageSize: number, expanded: boolean): { shown: T[]; hidden: number } {
  if (expanded || items.length <= pageSize) return { shown: [...items], hidden: 0 };
  return { shown: items.slice(0, pageSize), hidden: items.length - pageSize };
}

/** Which groups start open: all, the first one with items, or the listed ids (unknown ids ignored). */
export function initialOpen(groups: readonly { id: string; count: number }[], open: 'all' | 'first' | readonly string[]): string[] {
  if (open === 'all') return groups.map((g) => g.id);
  if (open === 'first') {
    const first = groups.find((g) => g.count > 0) ?? groups[0];
    return first ? [first.id] : [];
  }
  const known = new Set(groups.map((g) => g.id));
  return open.filter((g) => known.has(g));
}

/** Number of chips selected over all facets (shown on the phone's Filters button). */
export function selectedCount(selection: Selection): number {
  return Object.values(selection).reduce((n, v) => n + v.length, 0);
}

export const VIEWS = ['cards', 'table'] as const;
export type CollectionView = (typeof VIEWS)[number];

/** Reads the remembered view (cards / table) from storage; any failure or unknown value gives the default. */
export function readView(storage: Pick<Storage, 'getItem'> | null | undefined, key: string, fallback: CollectionView): CollectionView {
  try {
    const v = storage?.getItem(key);
    return v === 'cards' || v === 'table' ? v : fallback;
  } catch {
    return fallback;
  }
}

export function writeView(storage: Pick<Storage, 'setItem'> | null | undefined, key: string, view: CollectionView): void {
  try {
    storage?.setItem(key, view);
  } catch {
    // Private mode / blocked storage: the choice simply is not remembered.
  }
}
