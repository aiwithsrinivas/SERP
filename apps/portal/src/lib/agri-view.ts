import { formatNumber, formatRupees } from '@serp/i18n';
import type { TrustLevel } from '@serp/db/chc';
import { localName } from './names';

/**
 * Presentation rules of the CHC and IFC screens (pure, unit-tested). Buttons follow PERMISSION CODES held in the district
 * (portal.my_context), never role names; hiding is not security, the database decides again on every step.
 */
export const CHC_PERMISSIONS = {
  read: 'chc.centre.read',
  create: 'chc.centre.create',
  update: 'chc.centre.update',
  verify: 'chc.centre.verify',
} as const;

export const IFC_PERMISSIONS = {
  read: 'ifc.cluster.read',
  create: 'ifc.cluster.create',
  update: 'ifc.cluster.update',
  verify: 'ifc.cluster.verify',
} as const;

type Loc = 'te' | 'en';
const loc = (locale: string): Loc => (locale === 'te' ? 'te' : 'en');

/** Rupees with Indian grouping (₹12,34,567); paise shown only when present. */
export function rupees(locale: string, value: number | null | undefined): string {
  if (value === null || value === undefined) return '—';
  return formatRupees(value, loc(locale), Number.isInteger(value) ? 0 : 2);
}

/** A plain number with Indian grouping (12,34,567.5). */
export function num(locale: string, value: number | null | undefined, maxFraction = 2): string {
  if (value === null || value === undefined) return '—';
  return formatNumber(value, loc(locale), { maximumFractionDigits: maxFraction });
}

/** A 0..1 share as a whole percentage, or "—" when there is nothing to measure. */
export function percent(locale: string, share: number | null | undefined): string {
  if (share === null || share === undefined) return '—';
  return `${formatNumber(Math.round(share * 100), loc(locale))}%`;
}

/** Can this user verify this row? Needs the verify code, a reported row and someone else's last change. */
export function canVerifyRow(permissions: ReadonlySet<string>, verifyCode: string, row: { trust_level: TrustLevel; last_changed_by_me: boolean }): boolean {
  return permissions.has(verifyCode) && row.trust_level === 'reported' && !row.last_changed_by_me;
}

/** Tone of a trust chip (text is always shown too: WCAG 1.4.1). */
export function trustTone(level: TrustLevel): 'ok' | 'warn' | 'info' | undefined {
  if (level === 'verified' || level === 'approved' || level === 'published') return 'ok';
  if (level === 'reported') return 'warn';
  return 'info';
}

/** The interface-language name of a place, falling back to the LGD English name. */
export const placeName = (locale: string, en: string | null | undefined, te: string | null | undefined) => localName(locale, en, te);

/** "2026-10-01" → "Oct 2026" in the interface language. */
export function monthLabel(locale: string, isoMonth: string): string {
  return new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { month: 'short', year: 'numeric', timeZone: 'UTC' })
    .format(new Date(`${isoMonth.slice(0, 7)}-01T00:00:00Z`));
}

/** A query parameter that is a quarter start (yyyy-01|04|07|10-01), else null. */
export function quarterParam(value: string | undefined): string | null {
  return value && /^\d{4}-(01|04|07|10)-01$/.test(value) ? value : null;
}

/** Search text match on English or Telugu names (case-insensitive). */
export function matches(query: string, ...values: (string | null | undefined)[]): boolean {
  const q = query.trim().toLowerCase();
  if (!q) return true;
  return values.some((v) => (v ?? '').toLowerCase().includes(q));
}
