/**
 * Idle timeout (SECURITY_DESIGN §3): the limit is configuration (iam.roles.idle_timeout_minutes; 30 minutes for
 * roles that require two-step verification, longer for others). A user's effective limit is the lowest among
 * their active assignments, computed in the database (portal.my_context().idle_timeout_minutes).
 *
 * Mechanism (same for Supabase and the local stand-in): an httpOnly cookie carries {user, last activity,
 * limit}, HMAC-SHA256 signed with a server secret. The proxy checks it on every request and refreshes the
 * timestamp; a stale or missing cookie on a signed-in request ends the session.
 */

export const ACTIVITY_COOKIE = 'serp_activity';

export interface ActivityClaims {
  /** auth user id */
  uid: string;
  /** last activity, epoch milliseconds */
  last: number;
  /** effective idle limit in minutes */
  limit: number;
}

/** Lowest limit among active assignments; null when there is none (no access anyway). */
export function effectiveIdleMinutes(limits: readonly (number | null | undefined)[]): number | null {
  const valid = limits.filter((v): v is number => typeof v === 'number' && Number.isFinite(v) && v > 0);
  return valid.length === 0 ? null : Math.min(...valid);
}

export function isIdle(lastActivityMs: number, nowMs: number, limitMinutes: number): boolean {
  if (!Number.isFinite(lastActivityMs) || !Number.isFinite(limitMinutes) || limitMinutes <= 0) return true;
  if (lastActivityMs > nowMs + 60_000) return true; // a timestamp from the future is not trusted
  return nowMs - lastActivityMs > limitMinutes * 60_000;
}

export type IdleDecision = 'ok' | 'idle' | 'missing' | 'mismatch';

/**
 * Decision for a request that carries a session: `ok` (refresh the cookie), `idle` (limit exceeded),
 * `missing` (no or forged cookie) or `mismatch` (cookie belongs to another user). Anything but `ok` ends the
 * session.
 */
export function idleDecision(claims: ActivityClaims | null, nowMs: number, sessionUserId?: string): IdleDecision {
  if (!claims) return 'missing';
  if (sessionUserId && claims.uid !== sessionUserId) return 'mismatch';
  return isIdle(claims.last, nowMs, claims.limit) ? 'idle' : 'ok';
}

const enc = new TextEncoder();

function b64url(bytes: Uint8Array): string {
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function fromB64url(value: string): Uint8Array<ArrayBuffer> {
  const padded = value.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((value.length + 3) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(new ArrayBuffer(binary.length));
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

async function hmacKey(secret: string): Promise<CryptoKey> {
  if (secret.length < 32) throw new Error('session secret must be at least 32 characters');
  return crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
}

/** `<base64url(json)>.<base64url(hmac)>` */
export async function signValue(payload: string, secret: string): Promise<string> {
  const body = b64url(enc.encode(payload));
  const sig = await crypto.subtle.sign('HMAC', await hmacKey(secret), enc.encode(body));
  return `${body}.${b64url(new Uint8Array(sig))}`;
}

/** Verifies the signature in constant time (WebCrypto verify) and returns the payload, or null. */
export async function verifyValue(value: string | undefined, secret: string): Promise<string | null> {
  if (!value || value.length > 2048) return null;
  const dot = value.indexOf('.');
  if (dot <= 0 || dot !== value.lastIndexOf('.')) return null;
  const body = value.slice(0, dot);
  try {
    const ok = await crypto.subtle.verify('HMAC', await hmacKey(secret), fromB64url(value.slice(dot + 1)), enc.encode(body));
    return ok ? new TextDecoder().decode(fromB64url(body)) : null;
  } catch {
    return null;
  }
}

export async function signActivity(claims: ActivityClaims, secret: string): Promise<string> {
  return signValue(JSON.stringify({ u: claims.uid, t: claims.last, m: claims.limit }), secret);
}

export async function verifyActivity(value: string | undefined, secret: string): Promise<ActivityClaims | null> {
  const payload = await verifyValue(value, secret);
  if (!payload) return null;
  try {
    const p = JSON.parse(payload) as { u?: unknown; t?: unknown; m?: unknown };
    if (typeof p.u !== 'string' || typeof p.t !== 'number' || typeof p.m !== 'number') return null;
    return { uid: p.u, last: p.t, limit: p.m };
  } catch {
    return null;
  }
}

/** Session cookie of the local stand-in (the Supabase path uses @supabase/ssr's `sb-<ref>-auth-token` cookies). */
export const LOCAL_SESSION_COOKIE = 'serp_local_session';

/** True for a session cookie of either path: the local stand-in's, or @supabase/ssr's (possibly chunked) cookies. */
export function isSessionCookieName(name: string): boolean {
  return name === LOCAL_SESSION_COOKIE || /^sb-[a-z0-9]+-auth-token(\.\d+)?$/.test(name);
}

/** True when the request carries a session cookie of either path (used by the proxy before any database call). */
export function hasSessionCookie(names: readonly string[]): boolean {
  return names.some(isSessionCookieName);
}
