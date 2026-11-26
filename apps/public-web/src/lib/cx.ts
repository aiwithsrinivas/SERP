/**
 * Class names of the approved design. The prototype renamed the classes that clashed with its staff-portal styles to
 * `pd-<name>` at render time (PD_RN in prototype/index.html); src/styles/pd.css uses the renamed form. `cx` applies the
 * same renaming so components can be written with the design's own names, e.g. cx('btn btn-mango') -> "pd-btn btn-mango".
 */
const RENAMED: ReadonlySet<string> = new Set([
  'aud', 'big', 'brand', 'brand-text', 'btn', 'btn-sm', 'cal', 'card', 'chip', 'crumbs', 'done', 'emblem', 'empty', 'field',
  'grid-2', 'grid-3', 'grid-4', 'hero', 'hint', 'hot', 'ic', 'lead', 'legend', 'mega', 'muted', 'nav-item', 'nav-open', 'num',
  'ok', 'on', 'pr-a', 'pr-k', 'pr-none', 'seg', 'sel', 'sep', 'sr-only', 'status', 'tab', 'tabs', 'task-grid', 'tbl-wrap',
]);

export function cx(...names: (string | false | null | undefined)[]): string {
  return names
    .filter((n): n is string => typeof n === 'string' && n.length > 0)
    .join(' ')
    .split(/\s+/)
    .filter(Boolean)
    .map((n) => (RENAMED.has(n) ? `pd-${n}` : n))
    .join(' ');
}
