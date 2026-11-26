import { createHash } from 'node:crypto';
import type { SupabaseClient } from '@supabase/supabase-js';
import { describe, expect, it, vi } from 'vitest';
import { generateInviteToken } from '../src/index';
import { SupabaseAuthProvider } from '../src/supabase/provider';
import { createSupabaseInvitationService } from '../src/supabase/invite-job';

/**
 * The real Supabase path cannot run here (no Docker, no hosted project). These tests pin the calls it makes
 * and how it maps results, against a mocked supabase-js client. They do NOT prove it works with Supabase Auth.
 */

function mockClient() {
  const auth = {
    getUser: vi.fn(),
    signInWithPassword: vi.fn(),
    signOut: vi.fn().mockResolvedValue({ error: null }),
    resetPasswordForEmail: vi.fn().mockResolvedValue({ data: {}, error: null }),
    exchangeCodeForSession: vi.fn(),
    updateUser: vi.fn(),
    mfa: {
      getAuthenticatorAssuranceLevel: vi.fn().mockResolvedValue({ data: { currentLevel: 'aal1', nextLevel: 'aal2' }, error: null }),
      listFactors: vi.fn().mockResolvedValue({ data: { all: [], totp: [] }, error: null }),
      enroll: vi.fn(),
      unenroll: vi.fn().mockResolvedValue({ error: null }),
      challengeAndVerify: vi.fn(),
    },
    admin: { createUser: vi.fn(), deleteUser: vi.fn().mockResolvedValue({ error: null }) },
  };
  const rpc = vi.fn();
  const schema = vi.fn(() => ({ rpc }));
  const client = { auth, schema } as unknown as SupabaseClient;
  return { client, auth, rpc, schema };
}

describe('SupabaseAuthProvider (mocked supabase-js)', () => {
  it('getSession validates with getUser and reads the assurance level', async () => {
    const m = mockClient();
    m.auth.getUser.mockResolvedValue({ data: { user: { id: 'u1', email: 'a@example.invalid' } }, error: null });
    m.auth.mfa.getAuthenticatorAssuranceLevel.mockResolvedValue({ data: { currentLevel: 'aal2', nextLevel: 'aal2' }, error: null });
    expect(await new SupabaseAuthProvider(m.client).getSession()).toEqual({ userId: 'u1', email: 'a@example.invalid', aal: 'aal2' });
    m.auth.getUser.mockResolvedValue({ data: { user: null }, error: { message: 'no session' } });
    expect(await new SupabaseAuthProvider(m.client).getSession()).toBeNull();
  });

  it('maps sign-in results: ok, invalid credentials, rate limit, outage', async () => {
    const m = mockClient();
    const p = new SupabaseAuthProvider(m.client);
    m.auth.signInWithPassword.mockResolvedValueOnce({ data: { user: { id: 'u1' } }, error: null });
    expect(await p.signInWithPassword('a@example.invalid', 'pw')).toEqual({ ok: true, userId: 'u1' });
    m.auth.signInWithPassword.mockResolvedValueOnce({ data: { user: null }, error: { code: 'invalid_credentials', status: 400 } });
    expect(await p.signInWithPassword('a@example.invalid', 'pw')).toEqual({ ok: false, reason: 'invalid' });
    m.auth.signInWithPassword.mockResolvedValueOnce({ data: { user: null }, error: { code: 'over_request_rate_limit', status: 429 } });
    expect(await p.signInWithPassword('a@example.invalid', 'pw')).toEqual({ ok: false, reason: 'locked', retryAfterSeconds: null });
    m.auth.signInWithPassword.mockResolvedValueOnce({ data: { user: null }, error: { status: 500 } });
    expect(await p.signInWithPassword('a@example.invalid', 'pw')).toEqual({ ok: false, reason: 'unavailable' });
    expect(m.auth.signInWithPassword).toHaveBeenCalledWith({ email: 'a@example.invalid', password: 'pw' });
  });

  it('TOTP enrolment removes stale unverified factors, then enrolls', async () => {
    const m = mockClient();
    m.auth.mfa.listFactors.mockResolvedValue({ data: { all: [{ id: 'old', factor_type: 'totp', status: 'unverified' }], totp: [] }, error: null });
    m.auth.mfa.enroll.mockResolvedValue({ data: { id: 'f1', type: 'totp', totp: { qr_code: 'data:image/svg+xml;utf-8,<svg/>', secret: 'ABC', uri: 'otpauth://totp/x' } }, error: null });
    const e = await new SupabaseAuthProvider(m.client).enrollTotp();
    expect(m.auth.mfa.unenroll).toHaveBeenCalledWith({ factorId: 'old' });
    expect(m.auth.mfa.enroll).toHaveBeenCalledWith({ factorType: 'totp', friendlyName: 'SERP portal' });
    expect(e).toEqual({ factorId: 'f1', qrImageUrl: 'data:image/svg+xml;utf-8,<svg/>', secret: 'ABC', uri: 'otpauth://totp/x' });
  });

  it('challenge uses the verified factor; no factor and wrong code are reported', async () => {
    const m = mockClient();
    const p = new SupabaseAuthProvider(m.client);
    expect(await p.verifyTotp(null, '123456')).toEqual({ ok: false, reason: 'no_factor' });
    m.auth.mfa.listFactors.mockResolvedValue({ data: { all: [], totp: [{ id: 'f1', status: 'verified' }] }, error: null });
    m.auth.mfa.challengeAndVerify.mockResolvedValueOnce({ data: {}, error: null });
    expect(await p.verifyTotp(null, '123456')).toEqual({ ok: true });
    expect(m.auth.mfa.challengeAndVerify).toHaveBeenCalledWith({ factorId: 'f1', code: '123456' });
    m.auth.mfa.challengeAndVerify.mockResolvedValueOnce({ data: null, error: { code: 'mfa_verification_failed', status: 422 } });
    expect(await p.verifyTotp('f1', '000000')).toEqual({ ok: false, reason: 'invalid' });
  });

  it('assurance counts verified TOTP factors', async () => {
    const m = mockClient();
    m.auth.mfa.listFactors.mockResolvedValue({ data: { all: [], totp: [{ id: 'f1', status: 'verified' }, { id: 'f2', status: 'unverified' }] }, error: null });
    expect(await new SupabaseAuthProvider(m.client).getAssurance()).toEqual({ current: 'aal1', next: 'aal2', verifiedFactors: 1 });
  });

  it('password reset: request ignores the outcome; completion exchanges the code, sets the password, signs out', async () => {
    const m = mockClient();
    const p = new SupabaseAuthProvider(m.client);
    m.auth.resetPasswordForEmail.mockResolvedValueOnce({ data: null, error: { status: 500 } });
    await expect(p.requestPasswordReset('a@example.invalid', 'http://localhost:3001/reset')).resolves.toBeUndefined();
    expect(m.auth.resetPasswordForEmail).toHaveBeenCalledWith('a@example.invalid', { redirectTo: 'http://localhost:3001/reset' });

    m.auth.exchangeCodeForSession.mockResolvedValueOnce({ data: {}, error: null });
    m.auth.updateUser.mockResolvedValueOnce({ data: {}, error: null });
    expect(await p.completePasswordReset({ code: 'abc123' }, 'Long-enough-1A')).toEqual({ ok: true });
    expect(m.auth.updateUser).toHaveBeenCalledWith({ password: 'Long-enough-1A' });
    expect(m.auth.signOut).toHaveBeenCalledWith({ scope: 'global' });

    m.auth.exchangeCodeForSession.mockResolvedValueOnce({ data: {}, error: { code: 'otp_expired' } });
    expect(await p.completePasswordReset({ code: 'abc123' }, 'Long-enough-1A')).toEqual({ ok: false, reason: 'expired' });
    expect(await p.completePasswordReset({ token: 'local-only' }, 'Long-enough-1A')).toEqual({ ok: false, reason: 'invalid' });
  });
});

describe('Supabase invitation job (mocked admin client)', () => {
  const token = generateInviteToken();
  const hash = createHash('sha256').update(token).digest('hex');
  const preview = {
    status: 'pending', email: 'new@example.invalid', full_name: 'New', district_code: 'district-one', district_name_en: 'District One',
    district_name_te: null, role_name_en: 'CRP', role_name_te: null, scope_name_en: null, scope_name_te: null,
    expires_at: '2030-01-01T00:00:00Z',
  };

  it('previews through portal.invitation_preview with the token hash only', async () => {
    const m = mockClient();
    m.rpc.mockResolvedValueOnce({ data: [preview], error: null });
    const svc = createSupabaseInvitationService(m.client);
    expect((await svc.preview(token))?.email).toBe('new@example.invalid');
    expect(m.schema).toHaveBeenCalledWith('portal');
    expect(m.rpc).toHaveBeenCalledWith('invitation_preview', { p_token_hash: hash });
    expect(await svc.preview('not-a-token')).toBeNull();
  });

  it('accepts: creates the confirmed user, then calls portal.accept_invitation', async () => {
    const m = mockClient();
    m.rpc.mockResolvedValueOnce({ data: [preview], error: null }).mockResolvedValueOnce({ data: 'assignment-id', error: null });
    m.auth.admin.createUser.mockResolvedValueOnce({ data: { user: { id: 'new-user' } }, error: null });
    const r = await createSupabaseInvitationService(m.client).accept(token, { fullName: 'New Person', password: 'Long-enough-1A' });
    expect(r).toEqual({ ok: true, email: 'new@example.invalid' });
    expect(m.auth.admin.createUser).toHaveBeenCalledWith({
      email: 'new@example.invalid', password: 'Long-enough-1A', email_confirm: true, user_metadata: { full_name: 'New Person' },
    });
    expect(m.rpc).toHaveBeenLastCalledWith('accept_invitation', { p_token_hash: hash, p_user_id: 'new-user', p_full_name: 'New Person' });
    expect(m.auth.admin.deleteUser).not.toHaveBeenCalled();
  });

  it('deletes the new Auth user again when the database refuses (no half-created account)', async () => {
    const m = mockClient();
    m.rpc.mockResolvedValueOnce({ data: [preview], error: null })
      .mockResolvedValueOnce({ data: null, error: { code: '42501', message: 'invitation: the inviter is no longer authorised to invite' } });
    m.auth.admin.createUser.mockResolvedValueOnce({ data: { user: { id: 'new-user' } }, error: null });
    const r = await createSupabaseInvitationService(m.client).accept(token, { fullName: 'N', password: 'Long-enough-1A' });
    expect(r).toEqual({ ok: false, reason: 'not_authorised' });
    expect(m.auth.admin.deleteUser).toHaveBeenCalledWith('new-user');
  });

  it('refuses expired, used and duplicate-account invitations', async () => {
    const m = mockClient();
    const svc = createSupabaseInvitationService(m.client);
    m.rpc.mockResolvedValueOnce({ data: [{ ...preview, status: 'expired' }], error: null });
    expect(await svc.accept(token, { fullName: 'N', password: 'x' })).toEqual({ ok: false, reason: 'expired' });
    m.rpc.mockResolvedValueOnce({ data: [{ ...preview, status: 'accepted' }], error: null });
    expect(await svc.accept(token, { fullName: 'N', password: 'x' })).toEqual({ ok: false, reason: 'used' });
    m.rpc.mockResolvedValueOnce({ data: [preview], error: null });
    m.auth.admin.createUser.mockResolvedValueOnce({ data: { user: null }, error: { code: 'email_exists' } });
    expect(await svc.accept(token, { fullName: 'N', password: 'Long-enough-1A' })).toEqual({ ok: false, reason: 'account_exists' });
    m.rpc.mockResolvedValueOnce({ data: [], error: null });
    expect(await svc.accept(token, { fullName: 'N', password: 'x' })).toEqual({ ok: false, reason: 'not_found' });
  });

  it('does not pretend to deliver email without an approved provider', async () => {
    const m = mockClient();
    expect(await createSupabaseInvitationService(m.client).deliver({ to: 'a', link: 'b', districtName: 'c', roleName: 'd', expiresAt: 'e' }))
      .toEqual({ delivered: false, channel: 'not_configured' });
  });
});
