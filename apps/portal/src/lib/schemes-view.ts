import type { Stage } from '@serp/db/schemes';
import { localName } from './names';

/**
 * Display helpers of the scheme screens (pure; unit-tested in test/schemes-view.test.ts). Names come from the registry
 * (data), labels from i18n; nothing here names a programme, district or role.
 */
type T = (key: string, values?: Record<string, string | number>) => string;
type Has = (key: string) => boolean;

/** Label of a configuration code from i18n when known, else the code itself (new codes stay readable). */
export const vocab = (t: T, has: Has, prefix: string, code: string | null | undefined): string =>
  code ? (has(`${prefix}.${code}`) ? t(`${prefix}.${code}`) : code) : '';

export const categoryLabel = (t: T, has: Has, code: string) => vocab(t, has, 'programmes.categories', code);
export const sectorLabel = (t: T, has: Has, code: string | null) => vocab(t, has, 'programmes.sectors', code);
export const beneficiaryLabel = (t: T, has: Has, code: string | null) => vocab(t, has, 'schemes.beneficiary', code);

/** "2026-27" or "2026-27 · Q3 (Oct–Dec)". */
export function periodLabel(t: T, financialYear: string, quarter: number | null): string {
  return quarter === null ? t('schemes.period.year', { fy: financialYear }) : t('schemes.period.quarter', { fy: financialYear, q: quarter, months: t(`schemes.period.months.q${quarter}`) });
}

/** Stage name in the interface language (Telugu when supplied). */
export const stageName = (locale: string, s: Pick<Stage, 'name_en' | 'name_te'>) => localName(locale, s.name_en, s.name_te);

/** Place name: the district or a mandal (Telugu name when present). */
export function placeName(locale: string, t: T, districtName: string, geo: { geoUnitId: string | null; nameEn: string | null; nameTe: string | null }): string {
  if (geo.geoUnitId === null) return t('schemes.place.district', { district: districtName });
  return localName(locale, geo.nameEn, geo.nameTe) || t('schemes.place.mandal');
}

/** Tone of the district status pill (the text always says the state; colour is never the only cue). */
export function runTone(status: 'enabled' | 'disabled' | null): 'ok' | 'warn' | 'ref' {
  return status === 'enabled' ? 'ok' : status === 'disabled' ? 'warn' : 'ref';
}

/** Safe link to a scheme record (codes are dotted words; encoded anyway). */
export const schemeHref = (district: string, code: string, rest = '') => `/d/${district}/schemes/${encodeURIComponent(code)}${rest}`;

/** Period query of the scheme record (keeps only known parameters). */
export function periodHref(base: string, fy: string, quarter: number | null, anchor = '#targets'): string {
  const q = new URLSearchParams({ fy });
  if (quarter !== null) q.set('quarter', String(quarter));
  return `${base}?${q.toString()}${anchor}`;
}
