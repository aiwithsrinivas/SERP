'use client';

import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { clearFieldCaches, outbox, registerServiceWorker, requestBackgroundSync, swSupported, warmPages } from '@/lib/fieldapp/browser';
import type { OutboxItem, ReplaySummary, SyncRun } from '@/lib/fieldapp/outbox';
import type { OutboxKind } from '@/lib/fieldapp/registry';
import { phoneStatus, type PhoneStatus } from '@/lib/fieldapp/status';

/**
 * State of the field app on this phone (MOBILE_ARCHITECTURE §6.2): the outbox, whether there is signal, the last sync, and
 * when to sync: when the app opens, when signal returns, right after Send, when the user taps the status or Sync now,
 * when the app comes back to the foreground, every minute for items whose back-off is over, and a check-in every 15
 * minutes while open. Automatic syncs are marked as background (they do not keep an idle session alive).
 */
export interface FieldApp {
  userId: string;
  district: string;
  staleHours: number;
  online: boolean;
  ready: boolean;
  items: OutboxItem[];
  counts: { queued: number; attention: number; sent: number };
  lastSuccessAt: string | null;
  runs: SyncRun[];
  syncing: boolean;
  signedOut: boolean;
  lastResult: ReplaySummary | null;
  status: PhoneStatus;
  now: number;
  save(kind: OutboxKind, payload: Record<string, unknown>): Promise<OutboxItem['status'] | 'error'>;
  syncNow(): Promise<ReplaySummary | null>;
  retry(clientUuid: string): Promise<void>;
  discard(clientUuid: string): Promise<void>;
  deviceId(): Promise<string>;
  signOutGuard(confirmedLoss: boolean): Promise<{ cleared: boolean; unsent: number }>;
}

const Ctx = createContext<FieldApp | null>(null);

export function useFieldApp(): FieldApp {
  const v = useContext(Ctx);
  if (!v) throw new Error('useFieldApp outside FieldAppProvider');
  return v;
}

const CHECK_IN_MS = 15 * 60_000;
const TICK_MS = 60_000;
const WARM_EVERY_MS = 10 * 60_000;

export function FieldAppProvider({ userId, district, staleHours, warm, children }: {
  userId: string;
  district: string;
  staleHours: number;
  /** The user's own field app pages to keep for use without signal. */
  warm: string[];
  children: ReactNode;
}) {
  const [online, setOnline] = useState(true);
  const [ready, setReady] = useState(false);
  const [items, setItems] = useState<OutboxItem[]>([]);
  const [lastSuccessAt, setLastSuccessAt] = useState<string | null>(null);
  const [runs, setRuns] = useState<SyncRun[]>([]);
  const [syncing, setSyncing] = useState(false);
  const [signedOut, setSignedOut] = useState(false);
  const [lastResult, setLastResult] = useState<ReplaySummary | null>(null);
  const [now, setNow] = useState(() => Date.now());
  const lastRunAt = useRef(0);

  const refresh = useCallback(async () => {
    const box = outbox();
    const [list, last, r] = await Promise.all([box.list(userId), box.lastSuccessAt(), box.runs()]);
    setItems(list.filter((i) => i.district === district));
    setLastSuccessAt(last);
    setRuns(r);
    setNow(Date.now());
  }, [userId, district]);

  const sync = useCallback(async (force: boolean, background: boolean): Promise<ReplaySummary | null> => {
    setSyncing(true);
    try {
      const r = await outbox().replay({ userId, district, force, background });
      lastRunAt.current = Date.now();
      setLastResult(r);
      if (r.error === 'signed_out') {
        setSignedOut(true);
        await clearFieldCaches().catch(() => undefined); // the session ended: no pages of this user stay on the phone
      } else if (r.error === null) {
        setSignedOut(false);
      }
      return r;
    } catch {
      return null;
    } finally {
      setSyncing(false);
      await refresh();
    }
  }, [userId, district, refresh]);

  // Start: service worker, first sync (check-in), listeners.
  useEffect(() => {
    let alive = true;
    setOnline(navigator.onLine);
    void refresh().then(() => alive && setReady(true));
    void registerServiceWorker(process.env.NODE_ENV !== 'production');
    if (navigator.onLine) {
      void sync(false, true).then(() => {
        let last = 0;
        try {
          last = Number(sessionStorage.getItem('fa.warmedAt') ?? 0);
        } catch {
          // storage blocked: warm anyway
        }
        if (Date.now() - last < WARM_EVERY_MS || !swSupported()) return;
        void navigator.serviceWorker.ready.then(() => warmPages(warm)).then(() => {
          try {
            sessionStorage.setItem('fa.warmedAt', String(Date.now()));
          } catch {
            // ignore
          }
        });
      });
    }
    const onOnline = () => {
      setOnline(true);
      void sync(false, true);
    };
    const onOffline = () => setOnline(false);
    const onVisible = () => {
      if (document.visibilityState === 'visible' && navigator.onLine && Date.now() - lastRunAt.current > TICK_MS) void sync(false, true);
    };
    const onMessage = (e: MessageEvent) => {
      if ((e.data as { type?: string } | null)?.type === 'fa-sync' && navigator.onLine) void sync(false, true);
    };
    window.addEventListener('online', onOnline);
    window.addEventListener('offline', onOffline);
    document.addEventListener('visibilitychange', onVisible);
    if (swSupported()) navigator.serviceWorker.addEventListener('message', onMessage);
    const timer = window.setInterval(() => {
      setNow(Date.now());
      if (!navigator.onLine) return;
      void outbox().list(userId).then((list) => {
        const due = list.some((i) => i.district === district && i.status === 'queued' && (!i.nextAttemptAt || Date.parse(i.nextAttemptAt) <= Date.now()));
        if (due || Date.now() - lastRunAt.current > CHECK_IN_MS) void sync(false, true);
      });
    }, TICK_MS);
    return () => {
      alive = false;
      window.removeEventListener('online', onOnline);
      window.removeEventListener('offline', onOffline);
      document.removeEventListener('visibilitychange', onVisible);
      if (swSupported()) navigator.serviceWorker.removeEventListener('message', onMessage);
      window.clearInterval(timer);
    };
    // Start once per user and district (refresh, sync and warm are stable for them).
  }, [userId, district]);

  const save = useCallback(async (kind: OutboxKind, payload: Record<string, unknown>) => {
    let item: OutboxItem;
    try {
      item = await outbox().enqueue({ userId, district, kind, payload });
    } catch {
      return 'error' as const;
    }
    await refresh();
    if (!navigator.onLine) {
      void requestBackgroundSync();
      return 'queued' as const;
    }
    await sync(false, false);
    const after = (await outbox().list(userId)).find((i) => i.clientUuid === item.clientUuid);
    return after?.status ?? 'queued';
  }, [userId, district, refresh, sync]);

  const counts = useMemo(() => ({
    queued: items.filter((i) => i.status === 'queued' || i.status === 'sending').length,
    attention: items.filter((i) => i.status === 'attention').length,
    sent: items.filter((i) => i.status === 'sent').length,
  }), [items]);

  const value: FieldApp = {
    userId, district, staleHours, online, ready, items, counts, lastSuccessAt, runs, syncing, signedOut, lastResult, now,
    status: phoneStatus({ online, queued: counts.queued, attention: counts.attention, lastSuccessAt, staleHours, now }),
    save,
    syncNow: () => sync(true, false),
    retry: async (id) => {
      await outbox().retry(id, userId);
      await refresh();
      if (navigator.onLine) await sync(false, false);
    },
    discard: async (id) => {
      await outbox().discard(id, userId);
      await refresh();
    },
    deviceId: () => outbox().deviceId(),
    signOutGuard: async (confirmedLoss) => {
      const r = await outbox().clearForSignOut(userId, confirmedLoss);
      if (r.cleared) await clearFieldCaches().catch(() => undefined);
      return r;
    },
  };
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}
