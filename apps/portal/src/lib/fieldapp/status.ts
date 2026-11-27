/**
 * The phone's one-line sync status (MOBILE_ARCHITECTURE §6, §6.2): "Synced 08:12" (green), "n waiting" (amber), "No signal"
 * (amber), "Synced 22 Nov 07:52" in amber when older than the district's stale threshold (§6.4), and "needs attention"
 * when the server refused something. Pure, unit-tested.
 */
export type StatusKind = 'offline' | 'attention' | 'waiting' | 'stale' | 'never' | 'synced';

export interface PhoneStatus {
  kind: StatusKind;
  tone: 'ok' | 'warn' | 'bad';
  /** Items waiting (waiting / offline) or needing attention. */
  n: number;
  /** Last successful sync (ISO) when known. */
  at: string | null;
  /** True when the last successful sync is older than the threshold (or there was none). */
  stale: boolean;
}

export function phoneStatus(input: {
  online: boolean;
  queued: number;
  attention: number;
  lastSuccessAt: string | null;
  staleHours: number;
  now: number;
}): PhoneStatus {
  const { online, queued, attention, lastSuccessAt, staleHours, now } = input;
  const stale = !lastSuccessAt || now - Date.parse(lastSuccessAt) > staleHours * 3_600_000;
  if (attention > 0) return { kind: 'attention', tone: 'bad', n: attention, at: lastSuccessAt, stale };
  if (!online) return { kind: 'offline', tone: 'warn', n: queued, at: lastSuccessAt, stale };
  if (queued > 0) return { kind: 'waiting', tone: 'warn', n: queued, at: lastSuccessAt, stale };
  if (!lastSuccessAt) return { kind: 'never', tone: 'warn', n: 0, at: null, stale };
  if (stale) return { kind: 'stale', tone: 'warn', n: 0, at: lastSuccessAt, stale };
  return { kind: 'synced', tone: 'ok', n: 0, at: lastSuccessAt, stale };
}

/** Today's date on the phone in IST (the server refuses a future day; MOBILE_ARCHITECTURE §3 clock skew). */
export function istToday(now: number): string {
  return new Date(now + 5.5 * 3_600_000).toISOString().slice(0, 10);
}

/** "08:12" for today (IST), else "22 Nov 07:52" (MOBILE_ARCHITECTURE §6.2 top bar). */
export function syncTime(at: string, locale: string, now: number): string {
  const tz = 'Asia/Kolkata';
  const loc = locale === 'te' ? 'te-IN' : 'en-IN';
  const sameDay = istToday(Date.parse(at)) === istToday(now);
  const time = new Intl.DateTimeFormat(loc, { timeZone: tz, hour: '2-digit', minute: '2-digit', hour12: false }).format(new Date(at));
  if (sameDay) return time;
  const day = new Intl.DateTimeFormat(loc, { timeZone: tz, day: 'numeric', month: 'short' }).format(new Date(at));
  return `${day} ${time}`;
}
