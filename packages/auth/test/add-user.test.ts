import type { SupabaseClient } from '@supabase/supabase-js';
import type { MyContext } from '@serp/db';
import { describe, expect, it, vi } from 'vitest';
import {
  accessDecision, addUserFormSchema, generateTemporaryPassword, passwordSchema, safeNextPath, TEMP_PASSWORD_ALPHABET,
  TEMP_PASSWORD_BITS, TEMP_PASSWORD_LENGTH, userStatusFormSchema, type Assurance,
} from '../src/index';
import { SupabaseAuthProvider } from '../src/supabase/provider';
import { createSupabaseUserAdminService } from '../src/supabase/user-admin-job';

/** Admin "Add user" (ROLE_PERMISSION_MATRIX §1.3): temporary passwords, form schemas, the forced change, the Supabase job. */

describe('temporary passwords', () => {
  it('are 16 characters from the unambiguous alphabet in four groups and meet the account policy', () => {
    for (let i = 0; i < 500; i += 1) {
      const p = generateTemporaryPassword();
      expect(p).toMatch(/^[^-]{4}-[^-]{4}-[^-]{4}-[^-]{4}$/);
      const raw = p.replaceAll('-', '');
      expect(raw).toHaveLength(TEMP_PASSWORD_LENGTH);
      for (const c of raw) expect(TEMP_PASSWORD_ALPHABET).toContain(c);
      expect(passwordSchema.safeParse(p).success).toBe(true);
    }
  });
  it('carry at least 90 bits of entropy and avoid look-alike characters', () => {
    expect(TEMP_PASSWORD_BITS).toBeGreaterThan(90);
    expect(new Set(TEMP_PASSWORD_ALPHABET).size).toBe(TEMP_PASSWORD_ALPHABET.length);
    for (const c of '0O1lI5S2Z') expect(TEMP_PASSWORD_ALPHABET).not.toContain(c);
  });
  it('do not repeat and use every character of the alphabet (uniform source)', () => {
    const seen = new Set<string>();
    const counts = new Map<string, number>();
    for (let i = 0; i < 2000; i += 1) {
      const p = generateTemporaryPassword();
      seen.add(p);
      for (const c of p.replaceAll('-', '')) counts.set(c, (counts.get(c) ?? 0) + 1);
    }
    expect(seen.size).toBe(2000);
    expect(counts.size).toBe(TEMP_PASSWORD_ALPHABET.length);
    // Uniform within each character class. Across classes the policy check (a password needs a lower-case letter, a
    // capital and a digit) slightly favours digits, the smallest class; that costs well under one bit.
    for (const cls of [/[a-z]/, /[A-Z]/, /[0-9]/]) {
      const ns = [...counts].filter(([c]) => cls.test(c)).map(([, n]) => n);
      const mean = ns.reduce((a, b) => a + b, 0) / ns.length;
      for (const n of ns) expect(Math.abs(n - mean) / mean).toBeLessThan(0.2);
    }
  });
  it('use WebCrypto, never Math.random, and reject biased bytes', () => {
    const random = vi.spyOn(Math, 'random');
    const crypto = vi.spyOn(globalThis.crypto, 'getRandomValues');
    generateTemporaryPassword();
    expect(random).not.toHaveBeenCalled();
    expect(crypto).toHaveBeenCalled();
    random.mockRestore();
    crypto.mockRestore();
    // A source that only returns bytes >= the largest multiple of the alphabet size never produces a character.
    const limit = 256 - (256 % TEMP_PASSWORD_ALPHABET.length);
    let calls = 0;
    const pattern = [0, 30, 50]; // a lower-case letter, a capital and a digit of the alphabet
    const biased = (bytes: Uint8Array) => {
      calls += 1;
      bytes.forEach((_, i) => { bytes[i] = calls < 3 ? limit + (i % (256 - limit)) : pattern[i % 3]!; });
    };
    const p = generateTemporaryPassword(biased);
    expect(calls).toBeGreaterThanOrEqual(3);
    expect(new Set(p.replaceAll('-', ''))).toEqual(new Set(pattern.map((i) => TEMP_PASSWORD_ALPHABET[i])));
  });
  it('fail loudly when the random source cannot satisfy the policy', () => {
    expect(() => generateTemporaryPassword((b) => b.fill(0))).toThrow(/random source/);
  });
});

describe('Add user form schema', () => {
  const base = { district: 'district-one', fullName: ' Asha Devi ', email: ' Asha.Devi@Example.Invalid ', roleId: '00000000-0000-4000-8000-000000000001' };
  it('normalises email and name; area district = null; phone optional', () => {
    const r = addUserFormSchema.parse({ ...base, scopeGeoUnitId: 'district', officePhone: '' });
    expect(r).toEqual({ ...base, fullName: 'Asha Devi', email: 'asha.devi@example.invalid', officePhone: null, scopeGeoUnitId: null });
  });
  it('requires the name and a valid email', () => {
    expect(addUserFormSchema.safeParse({ ...base, fullName: '  ' }).error?.issues[0]?.message).toBe('name_required');
    expect(addUserFormSchema.safeParse({ ...base, email: 'nope' }).error?.issues[0]?.message).toBe('email_invalid');
  });
  it('accepts office phone numbers and refuses anything else', () => {
    expect(addUserFormSchema.parse({ ...base, officePhone: '+91 8922 123-456' }).officePhone).toBe('+91 8922 123-456');
    for (const bad of ['call me', '12', '=1+2', '+91 8922 123456 ext 9']) {
      expect(addUserFormSchema.safeParse({ ...base, officePhone: bad }).error?.issues[0]?.message, bad).toBe('phone_invalid');
    }
  });
  it('requires a role id and a uuid or district for the area', () => {
    expect(addUserFormSchema.safeParse({ ...base, roleId: 'pd' }).success).toBe(false);
    expect(addUserFormSchema.safeParse({ ...base, scopeGeoUnitId: 'mandal-1' }).success).toBe(false);
  });
  it('status changes are only active or suspended', () => {
    expect(userStatusFormSchema.safeParse({ district: 'd', userId: base.roleId, status: 'suspended' }).success).toBe(true);
    expect(userStatusFormSchema.safeParse({ district: 'd', userId: base.roleId, status: 'invited' }).success).toBe(false);
  });
  it('the change-password screen is never a sign-in "next" target', () => {
    expect(safeNextPath('/password')).toBeNull();
    expect(safeNextPath('/passwords-and-more')).toBe('/passwords-and-more');
  });
});

function ctx(mustChange: boolean, over: Partial<MyContext> = {}): MyContext {
  return {
    user: { id: '00000000-0000-4000-8000-000000000001', email: 'u@example.invalid', full_name: 'U', preferred_locale: null, status: 'active', must_change_password: mustChange },
    aal: 'aal1', has_active_assignment: true, mfa_required: false, idle_timeout_minutes: 120,
    preferences: { sidebar_state: 'expanded' }, assignments: [], districts: [], state_permissions: [],
    ...over,
  };
}
const aal1: Assurance = { current: 'aal1', next: 'aal1', verifiedFactors: 0 };
const aal1Enrolled: Assurance = { current: 'aal1', next: 'aal2', verifiedFactors: 1 };
const aal2: Assurance = { current: 'aal2', next: 'aal2', verifiedFactors: 1 };

describe('the forced password change (accessDecision)', () => {
  it('a temporary password sends the user to the change screen before anything else', () => {
    expect(accessDecision(ctx(true), aal1)).toEqual({ kind: 'change_password' });
    expect(accessDecision(ctx(true, { mfa_required: true }), aal1)).toEqual({ kind: 'change_password' });
  });
  it('an account with a verified factor answers the code first, then changes the password', () => {
    expect(accessDecision(ctx(true), aal1Enrolled)).toEqual({ kind: 'two_step' });
    expect(accessDecision(ctx(true), aal2)).toEqual({ kind: 'change_password' });
  });
  it('after the change, a role that requires two-step verification enrols it; otherwise the landing page', () => {
    expect(accessDecision(ctx(false, { mfa_required: true }), aal1)).toEqual({ kind: 'two_step' });
    expect(accessDecision(ctx(false), aal1).kind).toBe('ok');
  });
  it('no access and deactivation win over the forced change', () => {
    expect(accessDecision(ctx(true, { has_active_assignment: false }), aal1)).toEqual({ kind: 'no_access' });
    expect(accessDecision(ctx(true, { user: { ...ctx(true).user!, status: 'suspended' } }), aal1)).toEqual({ kind: 'no_access' });
  });
});

function mockAdmin() {
  const admin = {
    createUser: vi.fn(),
    deleteUser: vi.fn().mockResolvedValue({ error: null }),
    updateUserById: vi.fn(),
  };
  const rpc = vi.fn();
  const schema = vi.fn(() => ({ rpc }));
  const client = { auth: { admin, updateUser: vi.fn(), signOut: vi.fn().mockResolvedValue({ error: null }) }, schema } as unknown as SupabaseClient;
  return { client, admin, rpc, schema, auth: (client as unknown as { auth: { updateUser: ReturnType<typeof vi.fn>; signOut: ReturnType<typeof vi.fn> } }).auth };
}
const account = {
  requestId: '00000000-0000-4000-8000-0000000000a1', email: 'new@example.invalid', fullName: 'New Person', officePhone: null,
  temporaryPassword: 'abcd-EFGH-jkmn-3467',
};

describe('Supabase user-administration job (mocked supabase-js; NOT verified against Supabase)', () => {
  it('creates the account with the temporary password, then completes the request in the database', async () => {
    const m = mockAdmin();
    m.admin.createUser.mockResolvedValue({ data: { user: { id: 'u-new' } }, error: null });
    m.rpc.mockResolvedValue({ data: 'asg-1', error: null });
    expect(await createSupabaseUserAdminService(m.client).createAccount(account)).toEqual({ ok: true, userId: 'u-new' });
    expect(m.admin.createUser).toHaveBeenCalledWith({
      email: account.email, password: account.temporaryPassword, email_confirm: true, user_metadata: { full_name: account.fullName },
    });
    expect(m.schema).toHaveBeenCalledWith('portal');
    expect(m.rpc).toHaveBeenCalledWith('add_user_complete', {
      p_request_id: account.requestId, p_user_id: 'u-new', p_full_name: account.fullName, p_office_phone: null,
    });
    // The temporary password goes to Supabase Auth only, never to our database.
    expect(JSON.stringify(m.rpc.mock.calls)).not.toContain(account.temporaryPassword);
    expect(m.admin.deleteUser).not.toHaveBeenCalled();
  });
  it('deletes the new account again when the database refuses the completion (no half-created account)', async () => {
    const m = mockAdmin();
    m.admin.createUser.mockResolvedValue({ data: { user: { id: 'u-new' } }, error: null });
    m.rpc.mockResolvedValue({ data: null, error: { code: '42501', message: 'add user: the administrator is no longer authorised' } });
    expect(await createSupabaseUserAdminService(m.client).createAccount(account)).toEqual({ ok: false, reason: 'not_authorised' });
    expect(m.admin.deleteUser).toHaveBeenCalledWith('u-new');
    m.rpc.mockResolvedValue({ data: null, error: { code: '22023', message: 'add user: request expired' } });
    expect(await createSupabaseUserAdminService(m.client).createAccount(account)).toEqual({ ok: false, reason: 'expired' });
    expect(m.admin.deleteUser).toHaveBeenCalledTimes(2);
  });
  it('reports an existing account and never calls the database then', async () => {
    const m = mockAdmin();
    m.admin.createUser.mockResolvedValue({ data: { user: null }, error: { code: 'email_exists', status: 422 } });
    expect(await createSupabaseUserAdminService(m.client).createAccount(account)).toEqual({ ok: false, reason: 'account_exists' });
    expect(m.rpc).not.toHaveBeenCalled();
    expect(m.admin.deleteUser).not.toHaveBeenCalled();
  });
  it('sets a temporary password by user id and maps failures', async () => {
    const m = mockAdmin();
    const svc = createSupabaseUserAdminService(m.client);
    m.admin.updateUserById.mockResolvedValueOnce({ data: {}, error: null });
    expect(await svc.setTemporaryPassword('u1', 'abcd-EFGH-jkmn-3467')).toEqual({ ok: true });
    expect(m.admin.updateUserById).toHaveBeenCalledWith('u1', { password: 'abcd-EFGH-jkmn-3467' });
    m.admin.updateUserById.mockResolvedValueOnce({ data: null, error: { code: 'user_not_found', status: 404 } });
    expect(await svc.setTemporaryPassword('u1', 'x')).toEqual({ ok: false, reason: 'not_found' });
    m.admin.updateUserById.mockResolvedValueOnce({ data: null, error: { status: 500 } });
    expect(await svc.setTemporaryPassword('u1', 'x')).toEqual({ ok: false, reason: 'unavailable' });
  });
  it('ends the forced change through the service-only function', async () => {
    const m = mockAdmin();
    m.rpc.mockResolvedValueOnce({ data: true, error: null });
    await createSupabaseUserAdminService(m.client).passwordChanged('u1');
    expect(m.rpc).toHaveBeenCalledWith('password_changed', { p_user_id: 'u1' });
    m.rpc.mockResolvedValueOnce({ data: null, error: { code: 'XX000', message: 'down' } });
    await expect(createSupabaseUserAdminService(m.client).passwordChanged('u1')).rejects.toThrow(/could not be recorded/);
  });
  it('the user changes their own password with their own session and other sessions end', async () => {
    const m = mockAdmin();
    const p = new SupabaseAuthProvider(m.client);
    m.auth.updateUser.mockResolvedValueOnce({ data: {}, error: null });
    expect(await p.changePassword('Own-pass-2026')).toEqual({ ok: true });
    expect(m.auth.updateUser).toHaveBeenCalledWith({ password: 'Own-pass-2026' });
    expect(m.auth.signOut).toHaveBeenCalledWith({ scope: 'others' });
    m.auth.updateUser.mockResolvedValueOnce({ data: null, error: { code: 'same_password', status: 422 } });
    expect(await p.changePassword('x')).toEqual({ ok: false, reason: 'same' });
    m.auth.updateUser.mockResolvedValueOnce({ data: null, error: { code: 'insufficient_aal', status: 401 } });
    expect(await p.changePassword('x')).toEqual({ ok: false, reason: 'two_step' });
  });
});
