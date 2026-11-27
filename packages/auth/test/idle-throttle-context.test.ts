import { describe, expect, it } from 'vitest';
import type { MyContext } from '@serp/db';
import {
  accessDecision, assignmentsIn, effectiveIdleMinutes, hasSessionCookie, isSessionCookieName, LOCAL_SESSION_COOKIE, idleDecision, isIdle, landingPath, lockSeconds, needsTwoStep,
  permissionsIn, recordFailure, retryAfterSeconds, signActivity, signValue, twoStepStatus, verifyActivity, verifyValue,
  type Assurance, type BackoffPolicy,
} from '../src/index';

const SECRET = 'test-secret-that-is-at-least-32-characters-long';

describe('idle timeout', () => {
  it('effective limit = the lowest among active assignments', () => {
    expect(effectiveIdleMinutes([120, 30, 60])).toBe(30);
    expect(effectiveIdleMinutes([null, undefined, 0, -5])).toBeNull();
    expect(effectiveIdleMinutes([])).toBeNull();
  });
  it('is idle strictly after the limit', () => {
    const t0 = Date.UTC(2026, 10, 26, 10, 0, 0);
    expect(isIdle(t0, t0 + 30 * 60_000, 30)).toBe(false);
    expect(isIdle(t0, t0 + 30 * 60_000 + 1, 30)).toBe(true);
    expect(isIdle(t0, t0 + 119 * 60_000, 120)).toBe(false);
  });
  it('distrusts timestamps from the future and invalid limits', () => {
    const now = Date.now();
    expect(isIdle(now + 10 * 60_000, now, 30)).toBe(true);
    expect(isIdle(now, now, 0)).toBe(true);
    expect(isIdle(Number.NaN, now, 30)).toBe(true);
  });
  it('decides ok / idle / missing / mismatch', () => {
    const now = Date.now();
    expect(idleDecision({ uid: 'u1', last: now - 1000, limit: 30 }, now, 'u1')).toBe('ok');
    expect(idleDecision({ uid: 'u1', last: now - 31 * 60_000, limit: 30 }, now, 'u1')).toBe('idle');
    expect(idleDecision(null, now, 'u1')).toBe('missing');
    expect(idleDecision({ uid: 'u2', last: now, limit: 30 }, now, 'u1')).toBe('mismatch');
  });
  it('the activity cookie is signed: round trip, tampering and wrong secret fail', async () => {
    const claims = { uid: 'u1', last: 1_764_150_000_000, limit: 30 };
    const cookie = await signActivity(claims, SECRET);
    expect(await verifyActivity(cookie, SECRET)).toEqual(claims);
    const [body, sig] = cookie.split('.');
    const forged = `${btoa(JSON.stringify({ u: 'u1', t: claims.last, m: 100000 })).replace(/=+$/, '')}.${sig}`;
    expect(await verifyActivity(forged, SECRET)).toBeNull();
    expect(await verifyActivity(`${body}.${sig}x`, SECRET)).toBeNull();
    expect(await verifyActivity(cookie, `${SECRET}-other`)).toBeNull();
    expect(await verifyActivity(undefined, SECRET)).toBeNull();
    expect(await verifyActivity('a.b.c', SECRET)).toBeNull();
  });
  it('refuses short secrets', async () => {
    await expect(signValue('x', 'short')).rejects.toThrow(/32/);
    expect(await verifyValue('x.y', 'short')).toBeNull();
  });
});

describe('sign-in back-off', () => {
  const policy: BackoffPolicy = { free_failures: 5, base_seconds: 30, max_seconds: 900, window_minutes: 15 };
  it('allows the free failures, then doubles up to the cap', () => {
    expect([1, 5, 6, 7, 8, 9, 20].map((n) => lockSeconds(n, policy))).toEqual([0, 0, 30, 60, 120, 240, 900]);
  });
  it('locks after the sixth failure and reports the wait', () => {
    let s = null as ReturnType<typeof recordFailure> | null;
    const t = 1_000_000;
    for (let i = 0; i < 5; i++) s = recordFailure(s, t, policy);
    expect(retryAfterSeconds(s, t)).toBe(0);
    s = recordFailure(s, t, policy);
    expect(s.failures).toBe(6);
    expect(retryAfterSeconds(s, t)).toBe(30);
    expect(retryAfterSeconds(s, t + 30_000)).toBe(0);
  });
  it('restarts the count once the window has passed', () => {
    const t = 1_000_000;
    let s = recordFailure(null, t, policy);
    s = recordFailure(s, t + 1000, policy);
    s = recordFailure(s, t + 16 * 60_000, policy);
    expect(s.failures).toBe(1);
  });
});

function ctx(over: Partial<MyContext> = {}): MyContext {
  return {
    user: { id: '00000000-0000-4000-8000-000000000001', email: 'u@example.invalid', full_name: 'U', preferred_locale: null, status: 'active', must_change_password: false },
    aal: 'aal1',
    has_active_assignment: true,
    mfa_required: false,
    idle_timeout_minutes: 120,
    preferences: { sidebar_state: 'expanded' },
    assignments: [],
    districts: [{ id: '00000000-0000-4000-8000-0000000000d1', code: 'district-one', name_en: 'District One', name_te: null, status: 'pilot', default_locale: 'te', permissions: ['geo.unit.read'] }],
    state_permissions: [],
    ...over,
  };
}
const aal1: Assurance = { current: 'aal1', next: 'aal1', verifiedFactors: 0 };
const aal1Enrolled: Assurance = { current: 'aal1', next: 'aal2', verifiedFactors: 1 };
const aal2: Assurance = { current: 'aal2', next: 'aal2', verifiedFactors: 1 };

describe('access decisions (off-boarding and two-step verification)', () => {
  it('no active assignment = no access', () => {
    expect(accessDecision(ctx({ has_active_assignment: false }), aal2)).toEqual({ kind: 'no_access' });
    expect(accessDecision(ctx({ user: null }), aal2)).toEqual({ kind: 'no_access' });
  });
  it('a role that requires MFA sends an aal1 session to /mfa', () => {
    expect(accessDecision(ctx({ mfa_required: true }), aal1)).toEqual({ kind: 'two_step' });
    expect(accessDecision(ctx({ mfa_required: true }), aal2).kind).toBe('ok');
  });
  it('a user who enrolled voluntarily is challenged too', () => {
    expect(needsTwoStep(ctx(), aal1Enrolled)).toBe(true);
    expect(needsTwoStep(ctx(), aal1)).toBe(false);
  });
  it('one district goes straight to its workspace; several go to the chooser', () => {
    expect(landingPath(ctx())).toBe('/d/district-one');
    const two = ctx({ districts: [...ctx().districts, { ...ctx().districts[0]!, id: '00000000-0000-4000-8000-0000000000d2', code: 'district-two' }] });
    expect(landingPath(two)).toBe('/');
  });
  it('permissions come from the district entry of my_context', () => {
    expect(permissionsIn(ctx(), 'district-one').has('geo.unit.read')).toBe(true);
    expect(permissionsIn(ctx(), 'other').size).toBe(0);
  });
  it('two-step status pill', () => {
    expect(twoStepStatus(ctx({ mfa_required: true }), aal1)).toBe('required');
    expect(twoStepStatus(ctx(), aal1Enrolled)).toBe('on');
    expect(twoStepStatus(ctx(), aal1)).toBe('off');
  });
  it('assignments in a district include state-level ones, highest level first', () => {
    const base = ctx().assignments;
    expect(base).toEqual([]);
    const a = (id: string, district: string | null, level: number, state: 'active' | 'ended' = 'active') => ({
      id, state, role_id: id, role_key: 'k', role_name_en: 'R', role_name_te: null, role_level: level, mfa_required: false,
      district_id: district, district_code: null, district_name_en: null, district_name_te: null, scope_geo_unit_id: null,
      scope_level: null, scope_name_en: null, scope_name_te: null, valid_from: '2026-01-01', valid_to: null,
    });
    const c = ctx({ assignments: [a('1', 'd1', 50), a('2', null, 90), a('3', 'd2', 60), a('4', 'd1', 70, 'ended')] });
    expect(assignmentsIn(c, 'd1').map((x) => x.id)).toEqual(['2', '1']);
  });
});

describe('session cookie names (proxy and /session/end)', () => {
  it('recognises the local and the Supabase (chunked) session cookies, and nothing else', () => {
    expect(isSessionCookieName(LOCAL_SESSION_COOKIE)).toBe(true);
    expect(isSessionCookieName('sb-grpcrobgbczjjdixxvfx-auth-token')).toBe(true);
    expect(isSessionCookieName('sb-grpcrobgbczjjdixxvfx-auth-token.1')).toBe(true);
    expect(isSessionCookieName('NEXT_LOCALE')).toBe(false);
    expect(isSessionCookieName('sb-x-auth-token-code-verifier')).toBe(false);
    expect(hasSessionCookie(['NEXT_LOCALE', LOCAL_SESSION_COOKIE])).toBe(true);
    expect(hasSessionCookie(['NEXT_LOCALE'])).toBe(false);
  });
});
