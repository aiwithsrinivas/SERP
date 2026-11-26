import { formatNumber } from '@serp/i18n';
import type { EnquiryStage, LotStatus, PublicLot } from '@serp/db/market';

/**
 * Presentation rules of the buyer-hub screens (pure, unit-tested). Buttons follow PERMISSION CODES held in the district
 * (portal.my_context), never role names; hiding is not security, the database decides again on every step.
 */
export const MKT_PERMISSIONS = {
  lotRead: 'mkt.lot.read',
  lotCreate: 'mkt.lot.create',
  lotUpdate: 'mkt.lot.update',
  lotCheck: 'mkt.lot.check',
  lotPublish: 'mkt.lot.publish',
  enquiryRead: 'mkt.enquiry.read',
  enquiryCreate: 'mkt.enquiry.create',
  enquiryUpdate: 'mkt.enquiry.update',
  enquiryMatch: 'mkt.enquiry.match',
  enquiryReveal: 'mkt.enquiry.reveal',
  buyerRead: 'mkt.buyer.read',
  buyerManage: 'mkt.buyer.manage',
  commodityManage: 'mkt.commodity.manage',
} as const;

type Loc = 'te' | 'en';
const loc = (locale: string): Loc => (locale === 'te' ? 'te' : 'en');

/** Tonnes with Indian grouping and up to two decimals ("1,250.5"). */
export function tonnes(locale: string, value: number | null | undefined): string {
  if (value === null || value === undefined) return '—';
  return formatNumber(value, loc(locale), { maximumFractionDigits: 2 });
}

/**
 * The quantity as buyers read it (ADR-19 owner decision): a range for an expected harvest, exact tonnes for stock in hand,
 * the capacity for a service. Returns the parts so the page puts them into its translated sentence.
 */
export function quantityParts(locale: string, lot: Pick<PublicLot, 'kind' | 'stage' | 'qty_low_t' | 'qty_high_t' | 'qty_t' | 'capacity_text'>):
  { kind: 'range'; low: string; high: string } | { kind: 'exact'; qty: string } | { kind: 'capacity'; text: string } | { kind: 'none' } {
  if (lot.kind === 'service') return lot.capacity_text ? { kind: 'capacity', text: lot.capacity_text } : { kind: 'none' };
  if (lot.stage === 'expected' && lot.qty_low_t !== null && lot.qty_high_t !== null) {
    return { kind: 'range', low: tonnes(locale, lot.qty_low_t), high: tonnes(locale, lot.qty_high_t) };
  }
  if (lot.stage === 'stock' && lot.qty_t !== null) return { kind: 'exact', qty: tonnes(locale, lot.qty_t) };
  return { kind: 'none' };
}

/** Short month names of the availability window, in calendar order ("Oct, Nov, Dec"). */
export function monthNames(locale: string, months: readonly number[]): string[] {
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { month: 'short', timeZone: 'UTC' });
  return [...months].sort((a, b) => a - b).map((m) => fmt.format(new Date(Date.UTC(2024, m - 1, 1))));
}

/** Tone of a lot status pill (the text is always shown too: WCAG 1.4.1). */
export function lotStatusTone(status: LotStatus, checked: boolean): 'ok' | 'warn' | 'info' | 'bad' {
  if (status === 'published') return 'ok';
  if (status === 'withdrawn') return 'bad';
  return checked ? 'info' : 'warn';
}

/** The lot state staff read first: to check, checked (ready to publish), published or withdrawn. */
export function lotState(status: LotStatus, checked: boolean): 'to_check' | 'checked' | 'published' | 'withdrawn' {
  if (status === 'draft') return checked ? 'checked' : 'to_check';
  return status;
}

/** Can this user check this lot? Needs the check code, an unchecked draft and someone else's last change. */
export function canCheckLot(permissions: ReadonlySet<string>, lot: { status: LotStatus; verified_at: string | null; last_changed_by_me: boolean }): boolean {
  return permissions.has(MKT_PERMISSIONS.lotCheck) && lot.status === 'draft' && lot.verified_at === null && !lot.last_changed_by_me;
}

/** Can this user publish this lot? Needs the publish code, a checked draft or withdrawn lot, and not their own check. */
export function canPublishLot(permissions: ReadonlySet<string>, lot: { status: LotStatus; verified_at: string | null; checked_by_me: boolean }): boolean {
  return permissions.has(MKT_PERMISSIONS.lotPublish) && lot.status !== 'published' && lot.verified_at !== null && !lot.checked_by_me;
}

/** Can this user edit this lot? Needs the update code; a published lot is withdrawn first. */
export function canEditLot(permissions: ReadonlySet<string>, lot: { status: LotStatus }): boolean {
  return permissions.has(MKT_PERMISSIONS.lotUpdate) && lot.status !== 'published';
}

/** Stage pills: open stages info, introduced and later ok, closed muted. */
export function stageTone(stage: EnquiryStage): 'ok' | 'warn' | 'info' | 'bad' {
  if (stage === 'enquiry') return 'warn';
  if (stage === 'matched') return 'info';
  if (stage === 'closed') return 'bad';
  return 'ok';
}

/** The pipeline in order (for the overview and the stage history). */
export const PIPELINE: readonly EnquiryStage[] = ['enquiry', 'matched', 'introduced', 'sample', 'order', 'delivered', 'closed'];

/** The public lot page address of a lot code on the district's public site path (for the preview link text only). */
export function publicLotPath(lotCode: string): string {
  return `/for-buyers/${encodeURIComponent(lotCode)}`;
}
