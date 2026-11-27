/**
 * Browser glue of the field app: the outbox singleton over IndexedDB, the fetch transport to POST /f/api/sync, and the
 * service worker helpers (register with scope /f/, keep pages for offline use, clear every field app cache at sign-out).
 * Imported only by client components.
 */
import { IdbStore } from './idb';
import { MemoryStore, Outbox, type SendResult, type SyncTransport, type TransportResponse } from './outbox';
import { FIELD_APP_VERSION } from './registry';

const OUTCOMES = new Set(['applied', 'duplicate', 'conflict', 'rejected', 'retry']);

export const fetchTransport: SyncTransport = {
  async send(req): Promise<TransportResponse> {
    if (typeof navigator !== 'undefined' && navigator.onLine === false) return { ok: false, error: 'offline' };
    let res: Response;
    try {
      res = await fetch('/f/api/sync', {
        method: 'POST',
        credentials: 'same-origin',
        cache: 'no-store',
        headers: { 'Content-Type': 'application/json', ...(req.background ? { 'x-fa-background': '1' } : {}) },
        body: JSON.stringify({
          district: req.district, deviceId: req.deviceId, appVersion: FIELD_APP_VERSION, pending: req.pending, attention: req.attention,
          items: req.items,
        }),
      });
    } catch {
      return { ok: false, error: 'offline' };
    }
    if (res.status === 401) return { ok: false, error: 'signed_out' };
    if (res.status === 403) return { ok: false, error: 'forbidden' };
    if (!res.ok || !(res.headers.get('content-type') ?? '').includes('application/json')) return { ok: false, error: 'server' };
    const body = (await res.json().catch(() => null)) as { results?: unknown } | null;
    if (!body || !Array.isArray(body.results)) return { ok: false, error: 'server' };
    const results = body.results.filter((r): r is SendResult =>
      typeof r === 'object' && r !== null && typeof (r as SendResult).clientUuid === 'string' && OUTCOMES.has((r as SendResult).outcome));
    return { ok: true, results };
  },
};

let instance: Outbox | null = null;

/** One outbox per page (IndexedDB when the browser has it; memory otherwise, where nothing survives a reload). */
export function outbox(): Outbox {
  if (!instance) {
    let store;
    try {
      store = typeof indexedDB === 'undefined' ? new MemoryStore() : new IdbStore();
    } catch {
      store = new MemoryStore();
    }
    instance = new Outbox(store, fetchTransport);
  }
  return instance;
}

export const swSupported = () => typeof navigator !== 'undefined' && 'serviceWorker' in navigator;

export async function registerServiceWorker(dev: boolean): Promise<ServiceWorkerRegistration | null> {
  if (!swSupported()) return null;
  try {
    return await navigator.serviceWorker.register(dev ? '/sw.js?dev=1' : '/sw.js', { scope: '/f/' });
  } catch {
    return null;
  }
}

function post(message: unknown, timeoutMs = 15_000): Promise<void> {
  return new Promise((resolve) => {
    const target = swSupported() ? navigator.serviceWorker.controller : null;
    if (!target) {
      resolve();
      return;
    }
    const channel = new MessageChannel();
    const timer = setTimeout(resolve, timeoutMs);
    channel.port1.onmessage = () => {
      clearTimeout(timer);
      resolve();
    };
    target.postMessage(message, [channel.port2]);
  });
}

/** Asks the service worker to keep the user's own field app pages (and their static files) for use without signal. */
export function warmPages(urls: string[]): Promise<void> {
  return post({ type: 'fa-warm', urls });
}

/** Deletes every field app cache (pages, assets, shell); used at sign-out. Works with or without the worker. */
export async function clearFieldCaches(): Promise<void> {
  await post({ type: 'fa-clear' });
  if (typeof caches !== 'undefined') {
    for (const key of await caches.keys()) if (key.startsWith('fa-')) await caches.delete(key);
  }
}

/** Background Sync where the browser has it: the worker wakes an open field app page to replay the outbox. */
export async function requestBackgroundSync(): Promise<void> {
  if (!swSupported()) return;
  try {
    const reg = (await navigator.serviceWorker.getRegistration('/f/')) as
      (ServiceWorkerRegistration & { sync?: { register(tag: string): Promise<void> } }) | undefined;
    await reg?.sync?.register('fa-outbox');
  } catch {
    // not available: the online event and the periodic retry still send it
  }
}
