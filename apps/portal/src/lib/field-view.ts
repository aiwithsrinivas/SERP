import type { ReportStatus } from '@serp/db/field';
import { localName } from './names';

/**
 * Presentation rules of the field screens (pure, unit-tested in test/field.test.ts). Buttons follow PERMISSION CODES held
 * in the district (portal.my_context), never role names; hiding is not security: the database decides every step again.
 */
export const FIELD_PERMISSIONS = {
  visitRead: 'field.visit.read',
  visitCreate: 'field.visit.create',
  reportRead: 'field.report.read',
  reportCreate: 'field.report.create',
  reportVerify: 'field.report.verify',
  evidenceRead: 'field.evidence.read',
  evidenceCreate: 'field.evidence.create',
} as const;

type Tone = 'ok' | 'warn' | 'bad' | 'info';

/** Tone of a report status chip (the text is always shown too: WCAG 1.4.1). */
export function statusTone(status: ReportStatus): Tone {
  if (status === 'accepted') return 'ok';
  if (status === 'returned') return 'bad';
  if (status === 'submitted') return 'warn';
  return 'info';
}

/** Status groups of the report lists, in the order a reporter acts on them (returned first). */
export const STATUS_ORDER: readonly ReportStatus[] = ['returned', 'draft', 'submitted', 'accepted'];

export function labelOf(locale: string, en: string | null, te: string | null): string {
  return localName(locale, en ?? '', te);
}

/** "Subject · place" line of a visit or report (subject only when the caller may read it). */
export function whereLine(locale: string, r: {
  subject_name_en: string | null; subject_name_te: string | null; place_name_en: string | null; place_name_te: string | null;
  mandal_name_en: string | null; mandal_name_te: string | null; place_level: string | null;
}): string {
  const place = labelOf(locale, r.place_name_en, r.place_name_te);
  const mandal = r.place_level === 'village' && r.mandal_name_en ? labelOf(locale, r.mandal_name_en, r.mandal_name_te) : null;
  const subject = r.subject_name_en ? labelOf(locale, r.subject_name_en, r.subject_name_te) : null;
  return [subject, place, mandal].filter(Boolean).join(' · ');
}

/** YYYY-MM of a date (the month picker's value). */
export const monthOf = (date: string): string => date.slice(0, 7);

/** The month label of a report period ("November 2026"), or the two dates when the period is not one month. */
export function periodLabel(locale: string, start: string, end: string): string {
  const s = new Date(`${start}T00:00:00Z`);
  const e = new Date(`${end}T00:00:00Z`);
  const fullMonth = start.endsWith('-01') && e.getUTCMonth() === s.getUTCMonth() && new Date(e.getTime() + 86_400_000).getUTCDate() === 1;
  const loc = locale === 'te' ? 'te-IN' : 'en-IN';
  if (fullMonth) return new Intl.DateTimeFormat(loc, { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(s);
  const d = new Intl.DateTimeFormat(loc, { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
  return `${d.format(s)} – ${d.format(e)}`;
}

/** Human file size. */
export function fileSize(bytes: number, locale: string): string {
  const loc = locale === 'te' ? 'te-IN' : 'en-IN';
  if (bytes < 1024 * 1024) return `${new Intl.NumberFormat(loc, { maximumFractionDigits: 0 }).format(Math.max(1, Math.round(bytes / 1024)))} KB`;
  return `${new Intl.NumberFormat(loc, { maximumFractionDigits: 1 }).format(bytes / (1024 * 1024))} MB`;
}

/** Last N months as YYYY-MM, newest first, ending at the month of `today` (the period picker). */
export function recentMonths(today: string, n = 6): string[] {
  const [y, m] = today.split('-').map(Number) as [number, number];
  return Array.from({ length: n }, (_, i) => {
    const d = new Date(Date.UTC(y, m - 1 - i, 1));
    return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`;
  });
}

/** "November 2026" for YYYY-MM (the period picker and the visit groups). */
export function monthLabel(locale: string, month: string): string {
  return new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { month: 'long', year: 'numeric', timeZone: 'UTC' })
    .format(new Date(`${month}-01T00:00:00Z`));
}
