import { describe, expect, it } from 'vitest';
import { auditEventSchema, auditRpc, recycleItemSchema, type AuditEvent } from '@serp/db/audit';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import {
  auditCsv, auditErrorKey, auditFilterSchema, decodeCursor, encodeCursor, exportFileName, fieldChanges, filterQuery, istTime, minusDays,
  purgeCode, recordHref, recycleErrorKey, todayIst, valueText, withDefaults,
} from '@/lib/audit-view';

/** Audit explorer and recycle bin helpers (DATABASE_DESIGN §11.1-§11.2): diff, CSV escaping, cursor, filters, links, errors. */

const ev = (over: Partial<AuditEvent> = {}): AuditEvent => auditEventSchema.parse({
  id: '0b2c4a1e-1111-4222-8333-944455556666', at: '2026-11-30T04:30:00Z', district_id: null, district_code: 'pilot-a', action: 'update',
  entity_type: 'content.products', entity_id: '7d4e1b2a-1111-4222-8333-944455556666', actor_user_id: null, actor_name: null,
  actor_role_keys: ['district_admin'], before: { name_en: 'Old' }, after: { name_en: 'New' }, request_id: null, ...over,
});
const labels = { header: ['at', 'district', 'actor', 'roles', 'code', 'action', 'type', 'record', 'fields', 'before', 'after', 'request'], action: (c: string) => c, actor: () => 'System' };
const parseCsvLine = (csv: string) => csv.replace(/^﻿/, '').split('\r\n').filter(Boolean);

describe('field-level diff', () => {
  it('an update lists only the changed columns, before and after', () => {
    expect(fieldChanges('update', { name_en: 'Old', price_inr: 10 }, { name_en: 'New', price_inr: 12 })).toEqual([
      { field: 'name_en', before: 'Old', after: 'New', kind: 'changed' },
      { field: 'price_inr', before: 10, after: 12, kind: 'changed' },
    ]);
  });
  it('an insert shows every new value except housekeeping, sorted', () => {
    const out = fieldChanges('insert', null, { status: 'draft', created_at: 'x', updated_by: 'y', row_version: 1, name_en: 'P' });
    expect(out.map((c) => [c.field, c.kind])).toEqual([['name_en', 'added'], ['status', 'added']]);
  });
  it('a delete shows the old row as removed values', () => {
    expect(fieldChanges('delete', { code: 'x', updated_at: 'z' }, null)).toEqual([{ field: 'code', before: 'x', after: undefined, kind: 'removed' }]);
  });
  it('masked values stay masked, nulls are empty, objects become JSON', () => {
    const out = fieldChanges('update', { contact_phone: '[masked]', note: null }, { contact_phone: '[masked]', note: { a: 1 } });
    expect(out).toEqual([{ field: 'note', before: null, after: { a: 1 }, kind: 'changed' }]);
    expect(valueText(null)).toBe('');
    expect(valueText('[masked]')).toBe('[masked]');
    expect(valueText({ a: 1 })).toBe('{"a":1}');
    expect(valueText(false)).toBe('false');
  });
  it('app events show their details', () => {
    expect(fieldChanges('recycle_restored', null, { reason: 'mistake' })).toEqual([{ field: 'reason', before: undefined, after: 'mistake', kind: 'added' }]);
  });
});

describe('CSV export (formula injection)', () => {
  it('escapes every cell that a spreadsheet would run as a formula', () => {
    const csv = auditCsv([ev({ entity_id: '=HYPERLINK("http://x")', actor_role_keys: ['+cmd'], request_id: '@SUM(A1)' })], labels);
    const [, row] = parseCsvLine(csv);
    expect(row).toContain(`"'=HYPERLINK(""http://x"")"`);
    expect(row).toContain(`'+cmd`);
    expect(row).toContain(`'@SUM(A1)`);
    expect(row).not.toMatch(/(^|,)[=+@]/);
  });
  it('escapes a leading minus, tab and carriage return too', () => {
    const csv = auditCsv([ev({ entity_id: '-2+3', request_id: '\tx' })], labels);
    const [, row] = parseCsvLine(csv);
    expect(row).toContain(`'-2+3`);
    expect(row).toContain(`"'\tx"`);
  });
  it('quotes JSON before / after and keeps Telugu (UTF-8 BOM)', () => {
    const csv = auditCsv([ev({ after: { name_te: 'ఆవకాయ', note: 'a, "b"' } })], labels);
    expect(csv.startsWith('﻿')).toBe(true);
    expect(csv).toContain('ఆవకాయ');
    expect(csv).toContain('"{""name_te"":""ఆవకాయ"",""note"":""a, \\""b\\""""}"');
  });
  it('writes IST times, the header first and one line per event', () => {
    const csv = auditCsv([ev(), ev({ id: '1b2c4a1e-1111-4222-8333-944455556666' })], labels);
    const lines = parseCsvLine(csv);
    expect(lines).toHaveLength(3);
    expect(lines[0]).toBe(labels.header.join(','));
    expect(lines[1]!.startsWith('2026-11-30 10:00:00,pilot-a,System,district_admin,update,update,content.products,')).toBe(true);
    expect(istTime('2026-11-30T20:00:00Z')).toBe('2026-12-01 01:30:00');
  });
  it('names the file without user text', () => {
    expect(exportFileName('pilot-a', '2026-11-01', '2026-11-30', false)).toBe('audit-pilot-a-2026-11-01-to-2026-11-30.csv');
    expect(exportFileName('x"; rm', '2026-11-01', '2026-11-30', true)).toBe('audit-all-districts-2026-11-01-to-2026-11-30.csv');
  });
});

describe('filters and the keyset cursor', () => {
  it('round-trips a cursor and refuses junk', () => {
    const c = encodeCursor('2026-11-30T04:30:00.000Z', '0b2c4a1e-1111-4222-8333-944455556666');
    expect(decodeCursor(c)).toEqual({ at: '2026-11-30T04:30:00.000Z', id: '0b2c4a1e-1111-4222-8333-944455556666' });
    expect(decodeCursor('2026-11-30_not-a-uuid')).toBeNull();
    expect(decodeCursor('x_0b2c4a1e-1111-4222-8333-944455556666')).toBeNull();
    expect(decodeCursor(undefined)).toBeNull();
  });
  it('validates the filter form and applies the 7-day IST default', () => {
    const ok = auditFilterSchema.safeParse({ from: '', to: '2026-11-30', type: 'content', action: 'update', record: ' abc ' });
    expect(ok.success).toBe(true);
    expect(withDefaults(ok.data!, '2026-12-05')).toMatchObject({ from: '2026-11-23', to: '2026-11-30', type: 'content', record: 'abc' });
    expect(auditFilterSchema.safeParse({ from: '2026-12-01', to: '2026-11-01' }).success).toBe(false);
    expect(auditFilterSchema.safeParse({ from: '2024-01-01', to: '2026-11-01' }).success).toBe(false);
    expect(auditFilterSchema.safeParse({ type: 'x;drop' }).success).toBe(false);
    expect(auditFilterSchema.safeParse({ actor: 'nobody' }).success).toBe(false);
    expect(auditFilterSchema.safeParse({ before: 'junk' }).success).toBe(false);
    expect(minusDays('2026-03-01', 1)).toBe('2026-02-28');
    expect(todayIst(new Date('2026-11-30T19:00:00Z'))).toBe('2026-12-01');
  });
  it('builds the query string without empty values or the old cursor', () => {
    expect(filterQuery({ from: '2026-11-01', to: '2026-11-30', type: undefined, before: 'x' })).toBe('?from=2026-11-01&to=2026-11-30');
    expect(filterQuery({ from: '2026-11-01' }, { before: 'c' })).toBe('?from=2026-11-01&before=c');
  });
});

describe('links back to the record', () => {
  it('resolves {id} and parent columns, only for uuids, never for a delete', () => {
    expect(recordHref('pilot-a', ev())).toBe('/d/pilot-a/website/products/7d4e1b2a-1111-4222-8333-944455556666');
    const hire = ev({ entity_type: 'chc.bookings', after: { centre_id: '9d4e1b2a-1111-4222-8333-944455556666' } });
    expect(recordHref('pilot-a', hire)).toBe('/d/pilot-a/chc/centres/9d4e1b2a-1111-4222-8333-944455556666');
    expect(recordHref('pilot-a', ev({ entity_type: 'chc.bookings', after: { note: 'x' } }))).toBeNull();
    expect(recordHref('pilot-a', ev({ action: 'delete' }))).toBeNull();
    expect(recordHref('pilot-a', ev({ entity_type: 'iam.roles' }))).toBeNull();
    expect(recordHref(null, ev())).toBeNull();
    expect(recordHref('pilot-a', ev({ entity_id: '../../x' }))).toBeNull();
  });
});

describe('refusals as plain messages', () => {
  it('maps database refusals to message keys that exist in both languages', () => {
    const keys = [
      recycleErrorKey('23505', 'recycle: a live record'), recycleErrorKey('23503', 'recycle: 1 record(s)'), recycleErrorKey('P0002', 'x'),
      recycleErrorKey('42501', 'recycle: restoring needs'), recycleErrorKey('42501', 'content: an approved item cannot be changed'),
      recycleErrorKey('22023', 'recycle: a linked record in chc.equipment is deleted'), recycleErrorKey('22023', 'recycle: the record is not in the recycle bin'),
      recycleErrorKey('22023', 'recycle: type the record code shown'), recycleErrorKey('22023', 'website: only a draft or withdrawn item can be deleted'),
      recycleErrorKey('22023', 'mkt: withdraw a published lot before changing it'), recycleErrorKey('XX000', 'boom'),
      recycleErrorKey('22023', 'recycle: the record was removed by rolling back its import; import it again instead'),
    ];
    expect(keys).toEqual(['duplicate', 'blocked', 'not_found', 'forbidden', 'workflow', 'parent_deleted', 'not_deleted', 'confirm', 'status', 'workflow', 'unavailable', 'rolled_back']);
    for (const k of keys) {
      expect((en.recycleBin.errors as Record<string, string>)[k], k).toBeTruthy();
      expect((te.recycleBin.errors as Record<string, string>)[k], k).toBeTruthy();
    }
    for (const k of ['42501', '22023', 'XX000'].map(auditErrorKey)) expect((en.audit.errors as Record<string, string>)[k]).toBeTruthy();
  });
  it('the typed confirmation is the first 8 characters of the id', () => {
    expect(purgeCode('0b2c4a1e-1111-4222-8333-944455556666')).toBe('0b2c4a1e');
  });
});

describe('result schemas and catalogue', () => {
  it('parses a recycle bin row with Date objects (PGlite) and strings (PostgREST)', () => {
    const r = recycleItemSchema.parse({ table_name: 'content.products', id: '0b2c4a1e-1111-4222-8333-944455556666', title: 'P', title_te: null,
      details: { status: 'draft', category: null }, deleted_at: new Date('2026-11-30T00:00:00Z'), deleted_by_name: null,
      purge_after: '2026-12-30T00:00:00Z', can_restore: null });
    expect(r.can_restore).toBe(false);
    expect(r.deleted_at).toBe('2026-11-30T00:00:00.000Z');
  });
  it('declares every portal function this slice calls', () => {
    expect(Object.keys(auditRpc).sort()).toEqual(['audit_entity_types', 'audit_event', 'audit_events', 'audit_export', 'audit_scope', 'product_delete',
      'recycle_counts', 'recycle_items', 'recycle_purge', 'recycle_restore', 'recycle_scope', 'recycle_tables']);
  });
});
