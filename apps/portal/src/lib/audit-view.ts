import { z } from 'zod';
import type { AuditEvent } from '@serp/db/audit';
import { toCsv } from './exchange-file';

/**
 * Pure helpers of the Audit explorer and the recycle bin (DATABASE_DESIGN §11.1-§11.2): the filter form, the keyset cursor,
 * the field-level before / after diff, links back to record pages and the CSV export (every cell escaped against formula
 * injection by exchange-file toCsv). What a user may read is decided in the database; nothing here filters by role.
 * Unit-tested in test/audit-view.test.ts.
 */

/** Events per page of the explorer (the database allows at most 200). */
export const AUDIT_PAGE_SIZE = 50;
/** Rows per page of the recycle bin (the database allows at most 100). */
export const RECYCLE_PAGE_SIZE = 30;
/** Default date range of the explorer, in IST calendar days ending today. */
export const AUDIT_DEFAULT_DAYS = 7;

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Today's calendar date in India (IST, UTC+5:30), as YYYY-MM-DD. */
export function todayIst(now: Date = new Date()): string {
  return new Date(now.getTime() + 330 * 60_000).toISOString().slice(0, 10);
}

/** A date `days` before an ISO date (UTC arithmetic on calendar dates). */
export function minusDays(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - days);
  return d.toISOString().slice(0, 10);
}

const blank = (v: unknown) => (typeof v === 'string' && v.trim() === '' ? undefined : v);
const optional = <T extends z.ZodType>(t: T) => z.preprocess(blank, t.optional());

/** The explorer's GET filters (query string). Unknown or malformed values fail validation; the page then shows an error. */
export const auditFilterSchema = z.object({
  from: optional(z.string().regex(DATE)),
  to: optional(z.string().regex(DATE)),
  type: optional(z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?$/)),
  action: optional(z.string().regex(/^[a-z][a-z_]*$/).max(60)),
  actor: optional(z.string().regex(UUID)),
  record: optional(z.string().trim().min(1).max(200)),
  all: optional(z.enum(['1'])),
  before: optional(z.string().max(100)),
}).superRefine((f, ctx) => {
  if (f.from && f.to && f.from > f.to) ctx.addIssue({ code: 'custom', path: ['to'], message: 'range' });
  if (f.from && f.to && (Date.parse(f.to) - Date.parse(f.from)) / 86_400_000 > 400) ctx.addIssue({ code: 'custom', path: ['from'], message: 'range' });
  if (f.before && !decodeCursor(f.before)) ctx.addIssue({ code: 'custom', path: ['before'], message: 'cursor' });
});
export type AuditFilter = z.infer<typeof auditFilterSchema>;

/** The filter with its defaults: the last AUDIT_DEFAULT_DAYS IST days ending today. */
export function withDefaults(f: AuditFilter, today: string): AuditFilter & { from: string; to: string } {
  const to = f.to ?? today;
  return { ...f, to, from: f.from ?? minusDays(to, AUDIT_DEFAULT_DAYS) };
}

/** Query string of a filter (empty values left out), optionally with a page cursor. */
export function filterQuery(f: AuditFilter, extra: Record<string, string | undefined> = {}): string {
  const p = new URLSearchParams();
  for (const [k, v] of Object.entries({ ...f, before: undefined, ...extra })) if (v) p.set(k, v);
  const s = p.toString();
  return s ? `?${s}` : '';
}

/** Keyset cursor "<ISO time>_<uuid>" of the last row of a page. */
export function encodeCursor(at: string, id: string): string {
  return `${at}_${id}`;
}

export function decodeCursor(value: string | undefined | null): { at: string; id: string } | null {
  if (!value) return null;
  const i = value.lastIndexOf('_');
  if (i < 1) return null;
  const at = value.slice(0, i);
  const id = value.slice(i + 1);
  return UUID.test(id) && !Number.isNaN(Date.parse(at)) && /^\d{4}-\d{2}-\d{2}T/.test(at) ? { at, id } : null;
}

/** Housekeeping columns left out of insert / delete diffs (updates never carry them: the trigger drops them). */
export const HOUSEKEEPING_FIELDS = ['created_at', 'created_by', 'updated_at', 'updated_by', 'row_version'] as const;

export interface FieldChange {
  field: string;
  before: unknown;
  after: unknown;
  kind: 'added' | 'removed' | 'changed';
}

const same = (a: unknown, b: unknown) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);

/**
 * Field-level diff of one event. Row updates carry only the changed columns in before/after; inserts carry the new row
 * (after), deletes the old row (before); app events carry their details in after. Masked values stay "[masked]".
 */
export function fieldChanges(action: string, before: Record<string, unknown> | null, after: Record<string, unknown> | null): FieldChange[] {
  const skip = action === 'update' ? new Set<string>() : new Set<string>(HOUSEKEEPING_FIELDS);
  const keys = [...new Set([...Object.keys(before ?? {}), ...Object.keys(after ?? {})])].filter((k) => !skip.has(k)).sort();
  const out: FieldChange[] = [];
  for (const field of keys) {
    const inBefore = before !== null && Object.hasOwn(before, field);
    const inAfter = after !== null && Object.hasOwn(after, field);
    const b = inBefore ? before![field] : undefined;
    const a = inAfter ? after![field] : undefined;
    if (inBefore && inAfter && same(b, a) && action === 'update') continue;
    out.push({ field, before: b, after: a, kind: inBefore && inAfter ? 'changed' : inAfter ? 'added' : 'removed' });
  }
  return out;
}

/** A value as one line of text: null / undefined = '', strings as they are, everything else as JSON. */
export function valueText(v: unknown): string {
  if (v === null || v === undefined) return '';
  if (typeof v === 'string') return v;
  if (typeof v === 'number' || typeof v === 'boolean') return String(v);
  return JSON.stringify(v);
}

/**
 * Record pages of the portal by record type (routes are code, not data). Placeholders: {id} = the event's record id,
 * {column} = that column of the row (after, else before). Every placeholder must be a uuid, else there is no link.
 */
export const RECORD_ROUTES: Readonly<Record<string, string>> = {
  'content.products': '/website/products/{id}',
  'content.pages': '/website/pages/{id}',
  'content.posts': '/website/updates/{id}',
  'content.offices': '/website/offices/{id}',
  'content.people': '/website/people/{id}',
  'inst.institutions': '/institutions/{id}',
  'proj.projects': '/projects/{id}',
  'proj.units': '/projects/{project_id}',
  'chc.centres': '/chc/centres/{id}',
  'chc.equipment': '/chc/centres/{centre_id}',
  'chc.bookings': '/chc/centres/{centre_id}',
  'chc.rate_cards': '/chc/centres/{centre_id}',
  'chc.maintenance': '/chc/centres/{centre_id}',
  'ifc.clusters': '/ifc/clusters/{id}',
  'ifc.cluster_areas': '/ifc/clusters/{cluster_id}',
  'ifc.plan_lines': '/ifc/clusters/{cluster_id}',
  'ifc.achievements': '/ifc/clusters/{cluster_id}',
  'mkt.lots': '/market/lots/{id}',
  'mkt.buyers': '/market/buyers/{id}',
  'mkt.enquiries': '/market/enquiries/{id}',
  'mkt.commodities': '/market/commodities/{id}',
  'work.tasks': '/tasks/{id}',
  'work.task_templates': '/tasks/templates/{id}',
  'field.reports': '/field/reports/{id}',
  'field.visits': '/field/visits/{id}',
  'exchange.import_batches': '/exchange/batches/{id}',
};

/** Link to the record page of an event, when its type has one and the record still exists (not for a delete). */
export function recordHref(district: string | null, ev: Pick<AuditEvent, 'action' | 'entity_type' | 'entity_id' | 'before' | 'after'>): string | null {
  const route = RECORD_ROUTES[ev.entity_type];
  if (!route || !district || ev.action === 'delete' || ev.action === 'recycle_purged') return null;
  const row = { ...(ev.before ?? {}), ...(ev.after ?? {}) };
  let ok = true;
  const path = route.replace(/\{([a-z_]+)\}/g, (_m, key: string) => {
    const v = key === 'id' ? ev.entity_id : row[key];
    if (typeof v !== 'string' || !UUID.test(v)) ok = false;
    return typeof v === 'string' ? v : '';
  });
  return ok ? `/d/${district}${path}` : null;
}

export interface AuditCsvLabels {
  header: readonly string[];
  action: (code: string) => string;
  actor: (ev: AuditEvent) => string;
}

/** IST wall-clock time "YYYY-MM-DD HH:MM:SS" of an ISO instant. */
export function istTime(iso: string): string {
  return new Date(Date.parse(iso) + 330 * 60_000).toISOString().replace('T', ' ').slice(0, 19);
}

/** The CSV of an export: one row per event, every cell escaped against formula injection (toCsv). */
export function auditCsv(events: readonly AuditEvent[], labels: AuditCsvLabels): string {
  const rows: (string | null)[][] = [[...labels.header]];
  for (const ev of events) {
    const changes = fieldChanges(ev.action, ev.before, ev.after);
    rows.push([
      istTime(ev.at), ev.district_code, labels.actor(ev), (ev.actor_role_keys ?? []).join(' '), ev.action, labels.action(ev.action),
      ev.entity_type, ev.entity_id, changes.map((c) => c.field).join(' '),
      ev.before ? JSON.stringify(ev.before) : null, ev.after ? JSON.stringify(ev.after) : null, ev.request_id,
    ]);
  }
  return toCsv(rows);
}

/** Stable file name of an export (no user text in it). */
export function exportFileName(district: string, from: string, to: string, all: boolean): string {
  const safe = district.replace(/[^A-Za-z0-9_-]+/g, '-').slice(0, 40) || 'district';
  return `audit-${all ? 'all-districts' : safe}-${from}-to-${to}.csv`;
}

/** The typed confirmation of a permanent deletion: the first 8 characters of the record id (checked again in the database). */
export function purgeCode(id: string): string {
  return id.slice(0, 8);
}

/** Message key (recycleBin.errors.*) for a refusal of restore / purge / delete. */
export function recycleErrorKey(code: string, message: string): string {
  if (code === '23505') return 'duplicate';
  if (code === '23503') return 'blocked';
  if (code === 'P0002') return 'not_found';
  if (code === '42501') return message.startsWith('recycle:') || message.startsWith('website:') ? 'forbidden' : 'workflow';
  if (code === '22023') {
    if (message.includes('linked record')) return 'parent_deleted';
    if (message.includes('rolling back its import')) return 'rolled_back';
    if (message.includes('not in the recycle bin')) return 'not_deleted';
    if (message.includes('type the record code')) return 'confirm';
    if (message.includes('only a draft or withdrawn')) return 'status';
    if (message.includes('reason')) return 'reason';
    if (message.startsWith('recycle:') || message.startsWith('website:')) return 'invalid';
    return 'workflow';
  }
  return 'unavailable';
}

/** Message key (audit.errors.*) for a refusal of the explorer. */
export function auditErrorKey(code: string): string {
  if (code === '42501') return 'forbidden';
  if (code === '22023') return 'invalid';
  return 'unavailable';
}
