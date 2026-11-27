import type { PGlite } from '@electric-sql/pglite';
import QRCode from 'qrcode';
import {
  backoffPolicySchema, LOCAL_SESSION_COOKIE, randomToken, recordFailure, retryAfterSeconds, sha256Hex, signValue, verifyValue,
  type Aal, type Assurance, type AuthProvider, type AuthSession, type BackoffPolicy, type ChangePasswordResult, type CookieJar, type ResetResult,
  type SignInResult, type ThrottleState, type TotpEnrolment, type VerifyResult,
} from '@serp/auth';
import { DUMMY_HASH_PROMISE, hashPassword, newTotpSecret, totpFor, validateTotp, verifyPassword } from './crypto';
import { withClaims } from './database';
import { sendLocalMail } from './mail';

/**
 * LOCAL ONLY stand-in for Supabase Auth (ADR-22): same contract as SupabaseAuthProvider. Sessions are rows in
 * local_auth.sessions; the browser holds only an httpOnly, SameSite=Lax cookie with the HMAC-signed session id.
 * The assurance level (aal1 / aal2) lives on the session and is put into request.jwt.claims for every query.
 */
export { LOCAL_SESSION_COOKIE };

export interface LocalAuthDeps {
  db: PGlite;
  dataDir: string;
  sessionSecret: string;
  jar: CookieJar;
  now?: () => number;
}

async function setting<T>(db: PGlite, key: string, parse: (v: unknown) => T): Promise<T> {
  const r = await db.query<{ v: unknown }>('select core.setting($1, null) as v', [key]);
  const v = r.rows[0]?.v;
  if (v === null || v === undefined) throw new Error(`local stand-in: setting ${key} is missing`);
  return parse(v);
}

export class LocalAuthProvider implements AuthProvider {
  readonly mode = 'local' as const;
  private cached: AuthSession | null | undefined;

  constructor(private readonly deps: LocalAuthDeps) {}

  private now(): number {
    return this.deps.now ? this.deps.now() : Date.now();
  }

  private get db(): PGlite {
    return this.deps.db;
  }

  private async sessionId(): Promise<string | null> {
    return verifyValue(this.deps.jar.get(LOCAL_SESSION_COOKIE), this.deps.sessionSecret);
  }

  async getSession(): Promise<AuthSession | null> {
    if (this.cached !== undefined) return this.cached;
    const id = await this.sessionId();
    if (!id || !/^[0-9a-f-]{36}$/.test(id)) return (this.cached = null);
    const r = await this.db.query<{ user_id: string; email: string | null; aal: Aal }>(
      `select s.user_id, u.email, s.aal from local_auth.sessions s join auth.users u on u.id = s.user_id
        where s.id = $1 and s.revoked_at is null and u.deleted_at is null`, [id]);
    const row = r.rows[0];
    if (!row) return (this.cached = null);
    await this.db.query('update local_auth.sessions set last_seen_at = now() where id = $1', [id]);
    return (this.cached = { userId: row.user_id, email: row.email, aal: row.aal });
  }

  /** Claims for this session, as Supabase Auth would put them in the JWT. */
  async claims(): Promise<{ sub: string; role: 'authenticated'; aal: Aal; email: string | null; session_id: string } | null> {
    const s = await this.getSession();
    const id = await this.sessionId();
    if (!s || !id) return null;
    return { sub: s.userId, role: 'authenticated', aal: s.aal, email: s.email, session_id: id };
  }

  private async policy(): Promise<BackoffPolicy> {
    return setting(this.db, 'auth.signin.backoff', (v) => backoffPolicySchema.parse(v));
  }

  private async throttleState(key: string): Promise<ThrottleState | null> {
    const r = await this.db.query<{ failures: number; window_start: Date; locked_until: Date | null }>(
      'select failures, window_start, locked_until from local_auth.attempts where key = $1', [key]);
    const row = r.rows[0];
    return row ? { failures: row.failures, windowStart: row.window_start.getTime(), lockedUntil: row.locked_until?.getTime() ?? 0 } : null;
  }

  private async saveThrottle(key: string, s: ThrottleState): Promise<void> {
    await this.db.query(
      `insert into local_auth.attempts (key, failures, window_start, locked_until) values ($1, $2, $3, $4)
       on conflict (key) do update set failures = excluded.failures, window_start = excluded.window_start, locked_until = excluded.locked_until`,
      [key, s.failures, new Date(s.windowStart), s.lockedUntil > 0 ? new Date(s.lockedUntil) : null]);
  }

  async signInWithPassword(email: string, password: string): Promise<SignInResult> {
    const normalized = email.trim().toLowerCase();
    const key = `signin:${await sha256Hex(normalized)}`;
    const policy = await this.policy();
    const state = await this.throttleState(key);
    const wait = retryAfterSeconds(state, this.now());
    if (wait > 0) return { ok: false, reason: 'locked', retryAfterSeconds: wait };

    const r = await this.db.query<{ id: string; password_hash: string }>(
      `select u.id, c.password_hash from auth.users u join local_auth.credentials c on c.user_id = u.id
        where lower(u.email) = $1 and u.deleted_at is null`, [normalized]);
    const row = r.rows[0];
    const ok = await verifyPassword(password, row?.password_hash ?? (await DUMMY_HASH_PROMISE));
    if (!row || !ok) {
      const next = recordFailure(state, this.now(), policy);
      await this.saveThrottle(key, next);
      const after = retryAfterSeconds(next, this.now());
      return after > 0 ? { ok: false, reason: 'locked', retryAfterSeconds: after } : { ok: false, reason: 'invalid' };
    }

    await this.db.query('delete from local_auth.attempts where key = $1', [key]);
    const created = await this.db.query<{ id: string }>(`insert into local_auth.sessions (user_id, aal) values ($1, 'aal1') returning id`, [row.id]);
    const sessionId = created.rows[0]!.id;
    this.deps.jar.set(LOCAL_SESSION_COOKIE, await signValue(sessionId, this.deps.sessionSecret), {
      httpOnly: true, sameSite: 'lax', secure: false, path: '/',
    });
    this.cached = { userId: row.id, email: normalized, aal: 'aal1' };
    // App-level audit event, written as the user (audit.log_event needs a session user), as on the real path.
    await withClaims(this.db, { sub: row.id, role: 'authenticated', aal: 'aal1', session_id: sessionId }, async (tx) => {
      await tx.query(`select audit.log_event('login', 'auth.session', $1, null, jsonb_build_object('provider', 'local'))`, [sessionId]);
    });
    return { ok: true, userId: row.id };
  }

  async signOut(): Promise<void> {
    const id = await this.sessionId();
    if (id && /^[0-9a-f-]{36}$/.test(id)) await this.db.query('update local_auth.sessions set revoked_at = now() where id = $1', [id]);
    this.deps.jar.delete(LOCAL_SESSION_COOKIE);
    this.cached = null;
  }

  async getAssurance(): Promise<Assurance> {
    const s = await this.getSession();
    if (!s) return { current: 'aal1', next: 'aal1', verifiedFactors: 0 };
    const r = await this.db.query<{ n: number }>(
      `select count(*)::int as n from local_auth.factors where user_id = $1 and status = 'verified'`, [s.userId]);
    const verified = r.rows[0]?.n ?? 0;
    return { current: s.aal, next: verified > 0 ? 'aal2' : 'aal1', verifiedFactors: verified };
  }

  async enrollTotp(): Promise<TotpEnrolment> {
    const s = await this.getSession();
    if (!s) throw new Error('not signed in');
    await this.db.query(`delete from local_auth.factors where user_id = $1 and status = 'unverified'`, [s.userId]);
    const secret = newTotpSecret();
    const r = await this.db.query<{ id: string }>(
      `insert into local_auth.factors (user_id, secret) values ($1, $2) returning id`, [s.userId, secret]);
    const uri = totpFor(secret, s.email ?? s.userId).toString();
    const svg = await QRCode.toString(uri, { type: 'svg', margin: 1, errorCorrectionLevel: 'M' });
    return { factorId: r.rows[0]!.id, qrImageUrl: `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`, secret, uri };
  }

  async verifyTotp(factorId: string | null, code: string): Promise<VerifyResult> {
    const s = await this.getSession();
    const sessionId = await this.sessionId();
    if (!s || !sessionId) return { ok: false, reason: 'unavailable' };
    const key = `totp:${s.userId}`;
    const policy = await this.policy();
    const state = await this.throttleState(key);
    if (retryAfterSeconds(state, this.now()) > 0) return { ok: false, reason: 'invalid' };

    const r = factorId
      ? await this.db.query<{ id: string; secret: string; last_used_step: string | number | null }>(
          `select id, secret, last_used_step from local_auth.factors where id = $1 and user_id = $2`, [factorId, s.userId])
      : await this.db.query<{ id: string; secret: string; last_used_step: string | number | null }>(
          `select id, secret, last_used_step from local_auth.factors where user_id = $1 and status = 'verified'
            order by verified_at desc limit 1`, [s.userId]);
    const factor = r.rows[0];
    if (!factor) return { ok: false, reason: 'no_factor' };

    const step = validateTotp(factor.secret, code, this.now());
    const lastUsed = factor.last_used_step === null ? null : Number(factor.last_used_step);
    if (step === null || (lastUsed !== null && step <= lastUsed)) {
      await this.saveThrottle(key, recordFailure(state, this.now(), policy));
      return { ok: false, reason: 'invalid' };
    }
    await this.db.query('delete from local_auth.attempts where key = $1', [key]);
    await this.db.query(
      `update local_auth.factors set status = 'verified', verified_at = coalesce(verified_at, now()), last_used_step = $2 where id = $1`,
      [factor.id, step]);
    await this.db.query(`update local_auth.sessions set aal = 'aal2' where id = $1`, [sessionId]);
    this.cached = { ...s, aal: 'aal2' };
    return { ok: true };
  }

  async requestPasswordReset(email: string, redirectTo: string): Promise<void> {
    const normalized = email.trim().toLowerCase();
    const r = await this.db.query<{ id: string }>('select id from auth.users where lower(email) = $1 and deleted_at is null', [normalized]);
    const user = r.rows[0];
    if (!user) return; // same outcome for unknown addresses (no account enumeration)
    const minutes = await setting(this.db, 'auth.reset.ttl_minutes', (v) => {
      const n = Number(v);
      if (!Number.isInteger(n) || n < 1) throw new Error('auth.reset.ttl_minutes must be a positive integer');
      return n;
    });
    const token = randomToken(32);
    await this.db.query(
      `insert into local_auth.reset_tokens (token_hash, user_id, expires_at) values ($1, $2, now() + make_interval(mins => $3))`,
      [await sha256Hex(token), user.id, minutes]);
    sendLocalMail(this.deps.dataDir, {
      to: normalized, kind: 'password_reset', subject: 'Reset your SERP portal password',
      link: `${redirectTo}?token=${encodeURIComponent(token)}`,
    });
  }

  async completePasswordReset(link: { token: string } | { code: string }, newPassword: string): Promise<ResetResult> {
    if (!('token' in link)) return { ok: false, reason: 'invalid' };
    const hash = await sha256Hex(link.token);
    const r = await this.db.query<{ user_id: string; expired: boolean; used: boolean }>(
      `select user_id, expires_at <= now() as expired, used_at is not null as used from local_auth.reset_tokens where token_hash = $1`, [hash]);
    const row = r.rows[0];
    if (!row || row.used) return { ok: false, reason: 'invalid' };
    if (row.expired) return { ok: false, reason: 'expired' };
    const passwordHash = await hashPassword(newPassword);
    await this.db.transaction(async (tx) => {
      await tx.query('update local_auth.reset_tokens set used_at = now() where token_hash = $1', [hash]);
      await tx.query(
        `insert into local_auth.credentials (user_id, password_hash) values ($1, $2)
         on conflict (user_id) do update set password_hash = excluded.password_hash, updated_at = now()`, [row.user_id, passwordHash]);
      await tx.query('update local_auth.sessions set revoked_at = now() where user_id = $1 and revoked_at is null', [row.user_id]);
    });
    return { ok: true };
  }

  async changePassword(newPassword: string): Promise<ChangePasswordResult> {
    const s = await this.getSession();
    const sessionId = await this.sessionId();
    if (!s || !sessionId) return { ok: false, reason: 'unavailable' };
    const r = await this.db.query<{ password_hash: string }>('select password_hash from local_auth.credentials where user_id = $1', [s.userId]);
    const current = r.rows[0]?.password_hash;
    if (!current) return { ok: false, reason: 'unavailable' };
    // Like Supabase Auth (same_password): the new password must differ from the current one.
    if (await verifyPassword(newPassword, current)) return { ok: false, reason: 'same' };
    const passwordHash = await hashPassword(newPassword);
    await this.db.transaction(async (tx) => {
      await tx.query('update local_auth.credentials set password_hash = $2, updated_at = now() where user_id = $1', [s.userId, passwordHash]);
      // This session stays; the user's other sessions end.
      await tx.query('update local_auth.sessions set revoked_at = now() where user_id = $1 and id <> $2 and revoked_at is null', [s.userId, sessionId]);
    });
    return { ok: true };
  }
}
