import 'fake-indexeddb/auto';
import { IDBFactory } from 'fake-indexeddb';
import { beforeEach, describe, expect, it } from 'vitest';
import { IdbStore } from '../src/lib/fieldapp/idb';
import {
  BATCH_SIZE, Outbox, SENT_RETENTION_MS, backoffMs, type SendItem, type SendResult, type SyncTransport, type TransportResponse,
} from '../src/lib/fieldapp/outbox';
import {
  OUTBOX_KINDS, OUTBOX_REGISTRY, capabilityFunctionNames, fieldReportPayload, fieldVisitPayload, projEventPayload, roundLocation, taskDonePayload,
} from '../src/lib/fieldapp/registry';
import { portalRpc } from '@serp/db';
import { istToday, phoneStatus, syncTime } from '../src/lib/fieldapp/status';

/**
 * The field app's offline outbox (MOBILE_ARCHITECTURE §3, §6.2) on fake-indexeddb: queue, replay order, back-off,
 * idempotent duplicates, conflicts kept as "needs attention", items bound to the account, and the sign-out guard.
 */
const USER = '11111111-1111-4111-8111-111111111111';
const OTHER = '22222222-2222-4222-8222-222222222222';
const D = 'd1';

class FakeServer implements SyncTransport {
  /** client_uuid -> server row id (what the database's unique client_uuid guarantees). */
  readonly rows = new Map<string, string>();
  readonly calls: { items: SendItem[]; pending: number; attention: number; background: boolean }[] = [];
  mode: 'ok' | 'offline' | 'signed_out' = 'ok';
  refuse = new Map<string, 'conflict' | 'rejected' | 'retry'>();

  async send(req: Parameters<SyncTransport['send']>[0]): Promise<TransportResponse> {
    this.calls.push({ items: req.items, pending: req.pending, attention: req.attention, background: req.background });
    if (this.mode === 'offline') throw new TypeError('Failed to fetch');
    if (this.mode === 'signed_out') return { ok: false, error: 'signed_out' };
    const results: SendResult[] = req.items.map((i) => {
      const refused = this.refuse.get(i.clientUuid);
      if (refused) return { clientUuid: i.clientUuid, outcome: refused, message: `server says ${refused}`, ref: null, state: null };
      const known = this.rows.get(i.clientUuid);
      if (known) return { clientUuid: i.clientUuid, outcome: 'duplicate', message: null, ref: known, state: 'pending' };
      const id = `row-${this.rows.size + 1}`;
      this.rows.set(i.clientUuid, id);
      return { clientUuid: i.clientUuid, outcome: 'applied', message: null, ref: id, state: 'pending' };
    });
    return { ok: true, results };
  }
}

let now = Date.parse('2026-11-30T03:00:00Z');
const clock = { now: () => now };
let seq = 0;
const uuid = () => `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;
const payload = (title: string) => ({ projectId: uuid(), unitId: null, kind: 'progress_update', toStage: null, note: title, occurredOn: '2026-11-30', title });

let server: FakeServer;
let store: IdbStore;
let box: Outbox;

beforeEach(() => {
  server = new FakeServer();
  store = new IdbStore(new IDBFactory());
  box = new Outbox(store, server, clock, uuid);
  now = Date.parse('2026-11-30T03:00:00Z');
});

describe('queue', () => {
  it('saves an item offline with a client_uuid made on the phone and keeps it across a new outbox (same store)', async () => {
    const item = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('one') });
    expect(item.clientUuid).toMatch(/^[0-9a-f-]{36}$/);
    expect(item.status).toBe('queued');
    const again = new Outbox(store, server, clock, uuid);
    expect((await again.list(USER)).map((i) => i.clientUuid)).toEqual([item.clientUuid]);
    expect(await again.counts(USER)).toEqual({ queued: 1, attention: 0, sent: 0 });
  });

  it('keeps one random device id per installation', async () => {
    const a = await box.deviceId();
    expect(await new Outbox(store, server, clock, uuid).deviceId()).toBe(a);
  });
});

describe('replay', () => {
  it('sends in the order saved and marks items sent', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    now += 1000;
    const b = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('b') });
    const r = await box.replay({ userId: USER, district: D });
    expect(r).toMatchObject({ pushed: 2, failed: 0, error: null });
    expect(server.calls[0]!.items.map((i) => i.clientUuid)).toEqual([a.clientUuid, b.clientUuid]);
    expect((await box.list(USER)).every((i) => i.status === 'sent' && i.ref !== null)).toBe(true);
    expect(await box.lastSuccessAt()).toBe(new Date(now).toISOString());
  });

  it('sends in batches of BATCH_SIZE', async () => {
    for (let k = 0; k < BATCH_SIZE + 3; k += 1) await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload(`i${k}`) });
    await box.replay({ userId: USER, district: D });
    expect(server.calls.map((c) => c.items.length)).toEqual([BATCH_SIZE, 3]);
    expect(server.rows.size).toBe(BATCH_SIZE + 3);
  });

  it('with nothing queued still checks in once (heartbeat for the sync monitor)', async () => {
    await box.replay({ userId: USER, district: D });
    expect(server.calls).toHaveLength(1);
    expect(server.calls[0]!.items).toEqual([]);
  });

  it('offline: keeps items queued with a back-off, then sends them when signal returns', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    server.mode = 'offline';
    expect((await box.replay({ userId: USER, district: D })).error).toBe('offline');
    const [item] = await box.list(USER);
    expect(item).toMatchObject({ status: 'queued', attempts: 1, lastError: 'offline' });
    expect(Date.parse(item!.nextAttemptAt!) - now).toBe(backoffMs(1));

    server.mode = 'ok';
    const callsBefore = server.calls.length;
    await box.replay({ userId: USER, district: D, background: true });
    expect(server.calls.at(-1)!.items).toEqual([]); // still inside the back-off: not sent automatically
    expect(server.calls.length).toBe(callsBefore + 1);
    now += backoffMs(1);
    await box.replay({ userId: USER, district: D, background: true });
    expect((await box.list(USER))[0]!.status).toBe('sent');
    expect(server.calls.at(-1)!.background).toBe(true);
  });

  it('Sync now ignores the back-off', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    server.mode = 'offline';
    await box.replay({ userId: USER, district: D });
    server.mode = 'ok';
    await box.replay({ userId: USER, district: D, force: true });
    expect((await box.list(USER))[0]!.status).toBe('sent');
  });

  it('back-off doubles and is capped at 30 minutes', () => {
    expect([1, 2, 3, 4].map(backoffMs)).toEqual([30_000, 60_000, 120_000, 240_000]);
    expect(backoffMs(20)).toBe(30 * 60_000);
    expect(backoffMs(0)).toBe(0);
  });

  it('signed out: nothing is lost, the items wait for the next sign-in', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    server.mode = 'signed_out';
    expect((await box.replay({ userId: USER, district: D })).error).toBe('signed_out');
    expect((await box.list(USER))[0]).toMatchObject({ status: 'queued', lastError: 'signed_out' });
  });
});

describe('idempotency', () => {
  it('a replay of an item the server already has counts as sent and creates nothing new', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    await box.replay({ userId: USER, district: D });
    expect(server.rows.size).toBe(1);
    // Forced replay of the same item (e.g. the response was lost and the phone sends again).
    const sent = (await store.get(a.clientUuid))!;
    await store.put({ ...sent, status: 'queued' });
    await box.replay({ userId: USER, district: D, force: true });
    expect(server.rows.size).toBe(1);
    expect(await store.get(a.clientUuid)).toMatchObject({ status: 'sent', outcome: 'duplicate', ref: 'row-1' });
  });

  it('an item left "sending" by a closed app is sent again after a while, without a duplicate on the server', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    await box.replay({ userId: USER, district: D });
    const sent = (await store.get(a.clientUuid))!;
    await store.put({ ...sent, status: 'sending', lastAttemptAt: new Date(now).toISOString() });
    now += 3 * 60_000;
    await box.replay({ userId: USER, district: D });
    expect(server.rows.size).toBe(1);
    expect((await store.get(a.clientUuid))!.outcome).toBe('duplicate');
  });

  it('two replays at once share one run', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    const [x, y] = await Promise.all([box.replay({ userId: USER, district: D }), box.replay({ userId: USER, district: D })]);
    expect(x).toBe(y);
    expect(server.calls).toHaveLength(1);
  });
});

describe('conflicts are never dropped', () => {
  it('keeps a refused item as needs attention with the server message; other items still go', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    const b = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('b') });
    server.refuse.set(a.clientUuid, 'conflict');
    const r = await box.replay({ userId: USER, district: D });
    expect(r).toMatchObject({ pushed: 1, failed: 1 });
    expect(await store.get(a.clientUuid)).toMatchObject({ status: 'attention', outcome: 'conflict', serverMessage: 'server says conflict' });
    expect((await store.get(b.clientUuid))!.status).toBe('sent');
    // Not sent again automatically ...
    await box.replay({ userId: USER, district: D, force: true });
    expect((await store.get(a.clientUuid))!.status).toBe('attention');
    // ... until the user retries it.
    server.refuse.delete(a.clientUuid);
    await box.retry(a.clientUuid, USER);
    await box.replay({ userId: USER, district: D });
    expect((await store.get(a.clientUuid))!.status).toBe('sent');
  });

  it('a per-item temporary failure stays queued', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    server.refuse.set(a.clientUuid, 'retry');
    await box.replay({ userId: USER, district: D });
    expect(await store.get(a.clientUuid)).toMatchObject({ status: 'queued', attempts: 1 });
  });

  it('a rejected item stays until the user discards it', async () => {
    const a = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    server.refuse.set(a.clientUuid, 'rejected');
    await box.replay({ userId: USER, district: D });
    expect((await box.unsent(USER)).map((i) => i.clientUuid)).toEqual([a.clientUuid]);
    await box.discard(a.clientUuid, OTHER); // another account cannot discard it
    expect(await store.get(a.clientUuid)).toBeDefined();
    await box.discard(a.clientUuid, USER);
    expect(await store.get(a.clientUuid)).toBeUndefined();
  });
});

describe('accounts and districts', () => {
  it('sends only the signed-in account\'s items for the district', async () => {
    await box.enqueue({ userId: OTHER, district: D, kind: 'proj_event', payload: payload('theirs') });
    await box.enqueue({ userId: USER, district: 'd2', kind: 'proj_event', payload: payload('other district') });
    const mine = await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('mine') });
    await box.replay({ userId: USER, district: D });
    expect(server.calls[0]!.items.map((i) => i.clientUuid)).toEqual([mine.clientUuid]);
    expect((await box.list(OTHER))[0]!.status).toBe('queued');
  });
});

describe('sign-out guard', () => {
  it('refuses to clear while items are unsent, unless the loss is confirmed', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    expect(await box.clearForSignOut(USER, false)).toEqual({ cleared: false, unsent: 1 });
    expect(await box.list(USER)).toHaveLength(1);
    expect(await box.clearForSignOut(USER, true)).toEqual({ cleared: true, unsent: 1 });
    expect(await box.list(USER)).toHaveLength(0);
  });

  it('clears at once when everything was sent, and keeps another account\'s items and the device id', async () => {
    const device = await box.deviceId();
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    await box.enqueue({ userId: OTHER, district: D, kind: 'proj_event', payload: payload('b') });
    await box.replay({ userId: USER, district: D });
    expect(await box.clearForSignOut(USER, false)).toEqual({ cleared: true, unsent: 0 });
    expect(await box.list(USER)).toHaveLength(0);
    expect(await box.list(OTHER)).toHaveLength(1);
    expect(await box.deviceId()).toBe(device);
    expect(await box.runs()).toEqual([]);
  });

  it('purges sent items 30 days after they were sent', async () => {
    await box.enqueue({ userId: USER, district: D, kind: 'proj_event', payload: payload('a') });
    await box.replay({ userId: USER, district: D });
    now += SENT_RETENTION_MS + 1000;
    await box.replay({ userId: USER, district: D });
    expect(await box.list(USER)).toHaveLength(0);
  });

  it('keeps the last five sync runs', async () => {
    for (let k = 0; k < 7; k += 1) {
      now += 1000;
      await box.replay({ userId: USER, district: D });
    }
    expect(await box.runs()).toHaveLength(5);
  });
});

describe('registry', () => {
  it('wires every kind to a user (security-invoker) function of the portal RPC catalogue (OPEN_DECISIONS #273)', () => {
    expect(OUTBOX_KINDS.filter((k) => OUTBOX_REGISTRY[k].enabled)).toEqual(['proj_event', 'field_visit', 'field_report', 'task_done']);
    expect(capabilityFunctionNames()).toEqual(expect.arrayContaining(['proj_record_event', 'field_save_visit', 'field_save_report', 'work_mark_done', 'work_tasks']));
    for (const k of OUTBOX_KINDS) {
      const def = OUTBOX_REGISTRY[k];
      const entry = (portalRpc as Record<string, { args: readonly string[]; service: boolean }>)[def.rpc];
      expect(entry, def.rpc).toBeDefined();
      expect(entry!.service).toBe(false);
      expect(entry!.args).toContain('p_client_uuid');
    }
  });

  it('maps a visit to portal.field_save_visit (location only with consent, every catalogue argument)', () => {
    const base = { visitedOn: '2026-11-30', purpose: 'monitoring', notes: 'Met the group', geoUnitId: uuid(), subjectType: null, subjectId: null,
      taskId: null, title: 'Village' };
    const plain = fieldVisitPayload.parse({ ...base, location: null });
    const args = OUTBOX_REGISTRY.field_visit.toArgs('d1', plain, 'cu');
    expect(Object.keys(args).sort()).toEqual([...portalRpc.field_save_visit.args].sort());
    expect(args).toMatchObject({ p_location_consent: 'false', p_location_precision: 'none', p_latitude: null, p_source: 'field_app', p_client_uuid: 'cu' });
    const located = fieldVisitPayload.parse({ ...base, location: roundLocation('coarse', 18.123456, 83.456789, 12.34) });
    expect(OUTBOX_REGISTRY.field_visit.toArgs('d1', located, 'cu')).toMatchObject({ p_location_consent: 'true', p_location_precision: 'coarse',
      p_latitude: '18.12', p_longitude: '83.46', p_accuracy_m: '12.3' });
    expect(roundLocation('exact', 18.1234567, 83.4567891, null)).toEqual({ precision: 'exact', latitude: 18.12346, longitude: 83.45679, accuracyM: null });
    expect(fieldVisitPayload.safeParse({ ...base, subjectType: 'project_unit', location: null }).success).toBe(false);
    expect(OUTBOX_REGISTRY.field_visit.interpret([{ saved_id: uuid(), duplicate: true }]).duplicate).toBe(true);
  });

  it('maps a report to portal.field_save_report as sent, with its task', () => {
    const task = uuid();
    const p = fieldReportPayload.parse({ formVersionId: uuid(), formKey: 'x.sample', periodStart: '2026-11-01', periodEnd: '2026-11-30', geoUnitId: uuid(),
      subjectType: null, subjectId: null, answers: { a: 1 }, taskId: task, title: 'Report' });
    const args = OUTBOX_REGISTRY.field_report.toArgs('d1', p, 'cu');
    expect(Object.keys(args).sort()).toEqual([...portalRpc.field_save_report.args].sort());
    expect(args).toMatchObject({ p_submit: 'true', p_answers: '{"a":1}', p_task_id: task, p_id: null, p_source: 'field_app', p_client_uuid: 'cu' });
    const r = OUTBOX_REGISTRY.field_report.interpret([{ report_id: uuid(), status: 'submitted', version: 1, duplicate: false }]);
    expect(r).toMatchObject({ duplicate: false, state: 'submitted' });
    expect(fieldReportPayload.safeParse({ ...p, periodEnd: '2026-10-01' }).success).toBe(false);
  });

  it('maps Mark done to portal.work_mark_done; a replay reads as already received', () => {
    const p = taskDonePayload.parse({ taskId: uuid(), note: null, title: 'Task' });
    const args = OUTBOX_REGISTRY.task_done.toArgs('d1', p, 'cu');
    expect(Object.keys(args).sort()).toEqual([...portalRpc.work_mark_done.args].sort());
    expect(OUTBOX_REGISTRY.task_done.interpret([{ task_id: p.taskId, status: 'done', duplicate: true }])).toMatchObject({ duplicate: true, state: 'done' });
    expect(taskDonePayload.safeParse({ ...p, note: 'x'.repeat(301) }).success).toBe(false);
  });

  it('maps a project update to portal.proj_record_event with the client_uuid', () => {
    const p = projEventPayload.parse({ projectId: uuid(), unitId: uuid(), kind: 'status_change', toStage: 'grounded', note: null,
      occurredOn: '2026-11-30', title: 'UNT-1' });
    const args = OUTBOX_REGISTRY.proj_event.toArgs('d1', p, 'cu');
    expect(args).toMatchObject({ p_district_code: 'd1', p_kind: 'status_change', p_to_stage: 'grounded', p_client_uuid: 'cu' });
    expect(OUTBOX_REGISTRY.proj_event.interpret([{ event_id: uuid(), review_state: 'pending', duplicate: true }]).duplicate).toBe(true);
  });

  it('validates what the phone may save', () => {
    const base = { projectId: uuid(), unitId: null, toStage: null, occurredOn: null, title: 't' };
    expect(projEventPayload.safeParse({ ...base, kind: 'progress_update', note: null }).success).toBe(false);
    expect(projEventPayload.safeParse({ ...base, kind: 'status_change', note: null }).success).toBe(false);
    expect(projEventPayload.safeParse({ ...base, kind: 'issue', note: 'x'.repeat(301) }).success).toBe(false);
    expect(projEventPayload.safeParse({ ...base, kind: 'issue', note: 'Pump broken' }).success).toBe(true);
  });
});

describe('phone status line (MOBILE_ARCHITECTURE §6.2)', () => {
  const at = '2026-11-30T02:42:00Z'; // 08:12 IST
  const base = { online: true, queued: 0, attention: 0, lastSuccessAt: at, staleHours: 24, now: Date.parse(at) + 60_000 };
  it('green when synced within the threshold', () => {
    expect(phoneStatus(base)).toMatchObject({ kind: 'synced', tone: 'ok', stale: false });
    expect(syncTime(at, 'en', base.now)).toBe('08:12');
  });
  it('amber: waiting, no signal, never synced, older than the threshold', () => {
    expect(phoneStatus({ ...base, queued: 2 })).toMatchObject({ kind: 'waiting', n: 2, tone: 'warn' });
    expect(phoneStatus({ ...base, online: false, queued: 1 })).toMatchObject({ kind: 'offline', n: 1 });
    expect(phoneStatus({ ...base, lastSuccessAt: null })).toMatchObject({ kind: 'never', stale: true });
    expect(phoneStatus({ ...base, now: Date.parse(at) + 25 * 3_600_000 })).toMatchObject({ kind: 'stale', stale: true });
    expect(phoneStatus({ ...base, staleHours: 48, now: Date.parse(at) + 25 * 3_600_000 })).toMatchObject({ kind: 'synced' });
  });
  it('red when the server refused something, even offline', () => {
    expect(phoneStatus({ ...base, online: false, attention: 1, queued: 3 })).toMatchObject({ kind: 'attention', tone: 'bad', n: 1 });
  });
  it('today is the IST day', () => {
    expect(istToday(Date.parse('2026-11-30T19:00:00Z'))).toBe('2026-12-01');
  });
});
