import type { AggregateRow, DashboardValue, Indicator, IndicatorUnit, Programme, TrustLevel } from '@serp/db/dashboard';
import { formatDay, localName } from './names';

/**
 * Display helpers of the dashboard and figures screens (pure; unit-tested in test/dashboard-view.test.ts). Names come
 * from the registries (data), labels from i18n; nothing here names an indicator, programme or district.
 */

export const numberLocale = (locale: string) => (locale === 'te' ? 'te-IN' : 'en-IN');

/** A figure in its unit: 8,29,254 · 87.71% · ₹483 crore (Indian digit grouping). */
export function formatFigure(value: number | null, unit: IndicatorUnit, locale: string, croreWord: string): string {
  if (value === null || !Number.isFinite(value)) return '—';
  const n = new Intl.NumberFormat(numberLocale(locale), { maximumFractionDigits: 2 }).format(value);
  if (unit === 'percent') return `${n}%`;
  if (unit === 'inr_crore') return `₹${n} ${croreWord}`;
  return n;
}

export function formatPct(pct: number | null, locale: string): string {
  if (pct === null) return '—';
  return `${new Intl.NumberFormat(numberLocale(locale), { maximumFractionDigits: 1 }).format(pct)}%`;
}

export const indicatorName = (locale: string, i: Pick<Indicator, 'name_en' | 'name_te'> | null | undefined, fallback = '') =>
  (i ? localName(locale, i.name_en, i.name_te) : fallback) || fallback;

export const programmeName = (locale: string, p: Pick<Programme, 'name_en' | 'name_te'> | null | undefined, fallback = '') =>
  (p ? localName(locale, p.name_en, p.name_te) : fallback) || fallback;

export function pairLabels(locale: string, i: Indicator): { target: string; achieved: string } {
  return {
    target: localName(locale, i.target_label_en, i.target_label_te),
    achieved: localName(locale, i.achieved_label_en, i.achieved_label_te),
  };
}

/** The date shown on a trust badge: the date the figure describes (for SERP reference rows, the capture date). */
export function badgeDate(locale: string, v: Pick<DashboardValue, 'as_of'>): string {
  return formatDay(locale, v.as_of);
}

/** Tone of a trust badge (text always says the level: colour is never the only cue, WCAG 1.4.1). */
export function trustTone(level: TrustLevel): 'ref' | 'warn' | 'ok' | 'info' {
  if (level === 'reference') return 'ref';
  if (level === 'reported') return 'warn';
  if (level === 'verified') return 'info';
  return 'ok';
}

/** Width of a progress bar (0–100) from a percentage that may exceed 100. */
export function barWidth(pct: number | null): number {
  if (pct === null || !Number.isFinite(pct)) return 0;
  return Math.max(0, Math.min(100, pct));
}

/** Safe in-section link for the board (keeps only known parameters). */
export function boardHref(base: string, tab: string | null, sort: string, anchor = ''): string {
  const q = new URLSearchParams();
  if (tab) q.set('tab', tab);
  q.set('sort', sort);
  return `${base}?${q.toString()}${anchor}`;
}

/** Programme name or sector label of a figure row (empty when the indicator has no breakdown). */
export function breakdownOf(locale: string, t: (k: string) => string, has: (k: string) => boolean, r: Pick<AggregateRow, 'programme_code' | 'sector_code'>, progs: ReadonlyMap<string, Programme>): string {
  if (r.programme_code) return programmeName(locale, progs.get(r.programme_code), r.programme_code);
  if (r.sector_code) return has(`programmes.sectors.${r.sector_code}`) ? t(`programmes.sectors.${r.sector_code}`) : r.sector_code;
  return '';
}

/** A figure row as text: the value, or achieved · target with the indicator's labels. */
export function valueText(locale: string, crore: string, r: Pick<AggregateRow, 'value' | 'target_value' | 'achieved_value' | 'unit'>, ind: Indicator | undefined): string {
  if (r.value !== null) return formatFigure(r.value, r.unit, locale, crore);
  const labels = ind ? pairLabels(locale, ind) : { target: '', achieved: '' };
  return `${labels.achieved} ${formatFigure(r.achieved_value, r.unit, locale, crore)} · ${labels.target} ${formatFigure(r.target_value, r.unit, locale, crore)}`;
}
