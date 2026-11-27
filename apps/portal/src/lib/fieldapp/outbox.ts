/**
 * The field app's offline outbox (MOBILE_ARCHITECTURE §3, §6.2): actions saved on the phone with a client_uuid made on the
 * phone, replayed in the order they were saved when there is signal. Pure logic over two small interfaces (a store and a
 * transport) so it is tested without a browser (test/fieldapp-outbox.test.ts with fake-indexeddb).
 *
 * Rules:
 *  - Nothing is silently dropped: an item the server refuses (conflict / rejected) stays as `attention` with the server's
 *    message until the user retries or discards it; network and server trouble keep it `queued` with a back-off.
 *  - Replays are idempotent: the server's functions return the existing row for a known client_uuid (`duplicate`), which
 *    counts as sent.
 *  - Items belong to the account that saved them (userId): only that account's session sends them.
 *  - Sign-out clears the outbox only after the user confirmed that unsent items will be lost.
 */
import type { OutboxKind } from './registry';

export type ItemStatus = 'queued' | 'sending' | 'attention' | 'sent';
export type Outcome = 'applied' | 'duplicate' | 'conflict' | 'rejected' | 'retry';

export interface OutboxItem {
  clientUuid: string;
  userId: string;
  district: string;
  kind: OutboxKind;
  payload: Record<string, unknown>;
  /** ISO time saved on the phone. */
  createdAt: string;
  status: ItemStatus;
  attempts: number;
  lastAttemptAt: string | null;
  /** ISO time before which an automatic replay skips the item (back-off). */
  nextAttemptAt: string | null;
  /** Why the last attempt did not go through (network, signed out, server message). */
  lastError: string | null;
  /** The server's message for a refused item (conflict / rejected). */
  serverMessage: string | null;
  outcome: Outcome | null;
  sentAt: string | null;
  ref: string | null;
  state: string | null;
}

export interface SyncRun {
  at: string;
  ok: boolean;
  pushed: number;
  failed: number;
  /** Why the run did not reach the server (offline, signed_out, server). */
  error: string | null;
}

export interface OutboxStore {
  put(item: OutboxItem): Promise<void>;
  get(clientUuid: string): Promise<OutboxItem | undefined>;
  all(): Promise<OutboxItem[]>;
  delete(clientUuid: string): Promise<void>;
  getMeta<T>(key: string): Promise<T | undefined>;
  setMeta(key: string, value: unknown): Promise<void>;
  deleteMeta(key: string): Promise<void>;
}

export interface SendItem {
  clientUuid: string;
  kind: OutboxKind;
  payload: Record<string, unknown>;
  createdAt: string;
  attempts: number;
}

export interface SendResult {
  clientUuid: string;
  outcome: Outcome;
  message: string | null;
  ref: string | null;
  state: string | null;
}

export type TransportResponse =
  | { ok: true; results: SendResult[] }
  | { ok: false; error: 'offline' | 'signed_out' | 'forbidden' | 'server' };

export interface SyncTransport {
  send(req: { district: string; deviceId: string; items: SendItem[]; pending: number; attention: number; background: boolean }): Promise<TransportResponse>;
}

export interface Clock {
  now(): number;
}

export const BATCH_SIZE = 20;
/** Sent items are kept on the phone for this long, then purged (MOBILE_ARCHITECTURE §4: purged 30 days after sync). */
export const SENT_RETENTION_MS = 30 * 86_400_000;
/** An item left in `sending` (the app was closed mid-send) is treated as queued again after this long. */
export const STUCK_SENDING_MS = 2 * 60_000;
const RUNS_KEPT = 5;

/** Back-off after `attempts` failed attempts: 30 s, 1 min, 2 min, … capped at 30 min. */
export function backoffMs(attempts: number): number {
  if (attempts <= 0) return 0;
  return Math.min(30_000 * 2 ** (attempts - 1), 30 * 60_000);
}

const iso = (ms: number) => new Date(ms).toISOString();

export interface ReplaySummary {
  ran: boolean;
  pushed: number;
  failed: number;
  error: string | null;
}

export class Outbox {
  private running: Promise<ReplaySummary> | null = null;

  constructor(private readonly store: OutboxStore, private readonly transport: SyncTransport,
    private readonly clock: Clock = { now: () => Date.now() }, private readonly newUuid: () => string = () => crypto.randomUUID()) {}

  /** The random id of this installation (made once, kept across sign-outs; not a hardware id). */
  async deviceId(): Promise<string> {
    const known = await this.store.getMeta<string>('deviceId');
    if (known) return known;
    const id = this.newUuid();
    await this.store.setMeta('deviceId', id);
    return id;
  }

  async enqueue(input: { userId: string; district: string; kind: OutboxKind; payload: Record<string, unknown> }): Promise<OutboxItem> {
    const item: OutboxItem = {
      clientUuid: this.newUuid(), userId: input.userId, district: input.district, kind: input.kind, payload: input.payload,
      createdAt: iso(this.clock.now()), status: 'queued', attempts: 0, lastAttemptAt: null, nextAttemptAt: null, lastError: null,
      serverMessage: null, outcome: null, sentAt: null, ref: null, state: null,
    };
    await this.store.put(item);
    return item;
  }

  /** This account's items, oldest first. */
  async list(userId: string): Promise<OutboxItem[]> {
    return (await this.store.all()).filter((i) => i.userId === userId).sort((a, b) => a.createdAt.localeCompare(b.createdAt));
  }

  async counts(userId: string): Promise<{ queued: number; attention: number; sent: number }> {
    const items = await this.list(userId);
    return {
      queued: items.filter((i) => i.status === 'queued' || i.status === 'sending').length,
      attention: items.filter((i) => i.status === 'attention').length,
      sent: items.filter((i) => i.status === 'sent').length,
    };
  }

  async runs(): Promise<SyncRun[]> {
    return (await this.store.getMeta<SyncRun[]>('runs')) ?? [];
  }

  async lastSuccessAt(): Promise<string | null> {
    return (await this.store.getMeta<string>('lastSuccessAt')) ?? null;
  }

  /**
   * Sends this account's queued items for one district, oldest first, in batches. `force` ignores the back-off (the user
   * tapped Sync now); `background` marks automatic retries (the server does not count them as user activity). One replay
   * at a time per outbox.
   */
  replay(opts: { userId: string; district: string; force?: boolean; background?: boolean }): Promise<ReplaySummary> {
    this.running ??= this.doReplay(opts).finally(() => {
      this.running = null;
    });
    return this.running;
  }

  private async doReplay({ userId, district, force = false, background = false }: { userId: string; district: string; force?: boolean; background?: boolean }): Promise<ReplaySummary> {
    const now = this.clock.now();
    await this.purgeSent(now);
    const deviceId = await this.deviceId();
    const mine = (await this.list(userId)).filter((i) => i.district === district);
    for (const i of mine) {
      if (i.status === 'sending' && i.lastAttemptAt && now - Date.parse(i.lastAttemptAt) > STUCK_SENDING_MS) {
        await this.store.put({ ...i, status: 'queued' });
        i.status = 'queued';
      }
    }
    const due = mine.filter((i) => i.status === 'queued' && (force || !i.nextAttemptAt || Date.parse(i.nextAttemptAt) <= now));
    let pushed = 0;
    let failed = 0;
    let error: string | null = null;
    // Always one request, also with nothing to send: the server records that this phone synced (heartbeat).
    const batches: OutboxItem[][] = [];
    for (let k = 0; k < due.length; k += BATCH_SIZE) batches.push(due.slice(k, k + BATCH_SIZE));
    if (batches.length === 0) batches.push([]);

    for (const batch of batches) {
      for (const i of batch) await this.store.put({ ...i, status: 'sending', lastAttemptAt: iso(this.clock.now()) });
      const after = await this.counts(userId);
      const response = await this.transport.send({
        district, deviceId, background,
        items: batch.map((i) => ({ clientUuid: i.clientUuid, kind: i.kind, payload: i.payload, createdAt: i.createdAt, attempts: i.attempts })),
        pending: Math.max(after.queued - batch.length, 0), attention: after.attention,
      }).catch((): TransportResponse => ({ ok: false, error: 'offline' }));

      if (!response.ok) {
        error = response.error;
        for (const i of batch) await this.retryLater(i, response.error);
        break; // no signal or no session: the rest waits too
      }
      const byId = new Map(response.results.map((r) => [r.clientUuid, r]));
      for (const i of batch) {
        const r = byId.get(i.clientUuid);
        if (!r || r.outcome === 'retry') {
          failed += 1;
          await this.retryLater(i, r?.message ?? 'server');
        } else if (r.outcome === 'applied' || r.outcome === 'duplicate') {
          pushed += 1;
          await this.store.put({
            ...i, status: 'sent', outcome: r.outcome, sentAt: iso(this.clock.now()), ref: r.ref, state: r.state, lastError: null,
            serverMessage: null, nextAttemptAt: null, attempts: i.attempts + 1, lastAttemptAt: iso(this.clock.now()),
          });
        } else {
          failed += 1;
          await this.store.put({
            ...i, status: 'attention', outcome: r.outcome, serverMessage: r.message, lastError: r.outcome, nextAttemptAt: null,
            attempts: i.attempts + 1, lastAttemptAt: iso(this.clock.now()),
          });
        }
      }
    }
    const at = iso(this.clock.now());
    if (error === null) await this.store.setMeta('lastSuccessAt', at);
    const runs = [{ at, ok: error === null, pushed, failed, error }, ...(await this.runs())].slice(0, RUNS_KEPT);
    await this.store.setMeta('runs', runs);
    return { ran: true, pushed, failed, error };
  }

  private async retryLater(i: OutboxItem, why: string): Promise<void> {
    const attempts = i.attempts + 1;
    await this.store.put({
      ...i, status: 'queued', attempts, lastError: why, lastAttemptAt: iso(this.clock.now()),
      nextAttemptAt: iso(this.clock.now() + backoffMs(attempts)),
    });
  }

  /** Puts an item that needs attention back in the queue (the user fixed the cause or wants another try). */
  async retry(clientUuid: string, userId: string): Promise<void> {
    const i = await this.store.get(clientUuid);
    if (!i || i.userId !== userId || i.status !== 'attention') return;
    await this.store.put({ ...i, status: 'queued', nextAttemptAt: null });
  }

  /** Removes one item the user chose to give up (only items that are not on the server yet need this). */
  async discard(clientUuid: string, userId: string): Promise<void> {
    const i = await this.store.get(clientUuid);
    if (!i || i.userId !== userId) return;
    await this.store.delete(clientUuid);
  }

  /** Items of this account that are not on the server (queued, sending or needing attention). */
  async unsent(userId: string): Promise<OutboxItem[]> {
    return (await this.list(userId)).filter((i) => i.status !== 'sent');
  }

  /**
   * Sign-out guard: clears this account's items and the sync history. Refuses while items are unsent unless the user
   * confirmed losing them (returns what was refused, so the screen can warn).
   */
  async clearForSignOut(userId: string, confirmedLoss: boolean): Promise<{ cleared: boolean; unsent: number }> {
    const unsent = (await this.unsent(userId)).length;
    if (unsent > 0 && !confirmedLoss) return { cleared: false, unsent };
    for (const i of await this.list(userId)) await this.store.delete(i.clientUuid);
    await this.store.deleteMeta('runs');
    await this.store.deleteMeta('lastSuccessAt');
    return { cleared: true, unsent };
  }

  private async purgeSent(now: number): Promise<void> {
    for (const i of await this.store.all()) {
      if (i.status === 'sent' && i.sentAt && now - Date.parse(i.sentAt) > SENT_RETENTION_MS) await this.store.delete(i.clientUuid);
    }
  }
}

/** In-memory store (tests and browsers without IndexedDB, where nothing survives a reload). */
export class MemoryStore implements OutboxStore {
  private items = new Map<string, OutboxItem>();
  private meta = new Map<string, unknown>();
  async put(item: OutboxItem) { this.items.set(item.clientUuid, structuredClone(item)); }
  async get(id: string) { const v = this.items.get(id); return v ? structuredClone(v) : undefined; }
  async all() { return [...this.items.values()].map((v) => structuredClone(v)); }
  async delete(id: string) { this.items.delete(id); }
  async getMeta<T>(key: string) { return this.meta.get(key) as T | undefined; }
  async setMeta(key: string, value: unknown) { this.meta.set(key, structuredClone(value)); }
  async deleteMeta(key: string) { this.meta.delete(key); }
}
