import type { SupabaseClient } from '@supabase/supabase-js';
import type {
  Aal, Assurance, AuthProvider, AuthSession, ChangePasswordResult, ResetResult, SignInResult, TotpEnrolment, VerifyResult,
} from '../provider';

/**
 * The REAL path (ADR-22): Supabase Auth through a cookie-session client created by @supabase/ssr in the portal
 * (publishable key only; the secret key is never used here). Deliberately thin: every method is one or two
 * supabase-js calls plus error mapping. It cannot run on this machine (no Docker / no hosted project), so it is
 * type-checked and unit-tested with a mocked client only. NOT verified against a running Supabase Auth.
 */

interface AuthErrorLike {
  code?: string;
  status?: number;
  message?: string;
}

const toAal = (v: unknown): Aal => (v === 'aal2' ? 'aal2' : 'aal1');

function isRateLimited(e: AuthErrorLike | null | undefined): boolean {
  return Boolean(e && (e.status === 429 || e.code === 'over_request_rate_limit' || e.code === 'over_email_send_rate_limit'));
}

export class SupabaseAuthProvider implements AuthProvider {
  readonly mode = 'supabase' as const;

  constructor(private readonly client: SupabaseClient, private readonly factorName = 'SERP portal') {}

  async getSession(): Promise<AuthSession | null> {
    // getUser() validates the JWT with Supabase Auth (getSession() alone trusts the cookie).
    const { data, error } = await this.client.auth.getUser();
    if (error || !data.user) return null;
    const aal = await this.client.auth.mfa.getAuthenticatorAssuranceLevel();
    return { userId: data.user.id, email: data.user.email ?? null, aal: toAal(aal.data?.currentLevel) };
  }

  async signInWithPassword(email: string, password: string): Promise<SignInResult> {
    const { data, error } = await this.client.auth.signInWithPassword({ email, password });
    if (!error && data.user) return { ok: true, userId: data.user.id };
    if (isRateLimited(error)) return { ok: false, reason: 'locked', retryAfterSeconds: null };
    if (error && (error.code === 'invalid_credentials' || error.status === 400)) return { ok: false, reason: 'invalid' };
    return { ok: false, reason: 'unavailable' };
  }

  async signOut(): Promise<void> {
    await this.client.auth.signOut({ scope: 'local' });
  }

  async getAssurance(): Promise<Assurance> {
    const [aal, factors] = await Promise.all([
      this.client.auth.mfa.getAuthenticatorAssuranceLevel(),
      this.client.auth.mfa.listFactors(),
    ]);
    return {
      current: toAal(aal.data?.currentLevel),
      next: toAal(aal.data?.nextLevel),
      verifiedFactors: (factors.data?.totp ?? []).filter((f) => f.status === 'verified').length,
    };
  }

  async enrollTotp(): Promise<TotpEnrolment> {
    // Remove abandoned, unverified factors first (Supabase limits the number of factors).
    const listed = await this.client.auth.mfa.listFactors();
    for (const f of listed.data?.all ?? []) {
      if (f.factor_type === 'totp' && f.status === 'unverified') await this.client.auth.mfa.unenroll({ factorId: f.id });
    }
    const { data, error } = await this.client.auth.mfa.enroll({ factorType: 'totp', friendlyName: this.factorName });
    if (error || !data || data.type !== 'totp') throw new Error('TOTP enrolment failed');
    return { factorId: data.id, qrImageUrl: data.totp.qr_code, secret: data.totp.secret, uri: data.totp.uri };
  }

  async verifyTotp(factorId: string | null, code: string): Promise<VerifyResult> {
    let id = factorId;
    if (!id) {
      const listed = await this.client.auth.mfa.listFactors();
      id = (listed.data?.totp ?? []).find((f) => f.status === 'verified')?.id ?? null;
      if (!id) return { ok: false, reason: 'no_factor' };
    }
    const { error } = await this.client.auth.mfa.challengeAndVerify({ factorId: id, code });
    if (!error) return { ok: true };
    if (isRateLimited(error)) return { ok: false, reason: 'unavailable' };
    return { ok: false, reason: 'invalid' };
  }

  async requestPasswordReset(email: string, redirectTo: string): Promise<void> {
    // The result is ignored on purpose: the user sees the same message whether or not the account exists.
    await this.client.auth.resetPasswordForEmail(email, { redirectTo });
  }

  async completePasswordReset(link: { token: string } | { code: string }, newPassword: string): Promise<ResetResult> {
    if (!('code' in link)) return { ok: false, reason: 'invalid' };
    const exchanged = await this.client.auth.exchangeCodeForSession(link.code);
    if (exchanged.error) return { ok: false, reason: exchanged.error.code === 'otp_expired' ? 'expired' : 'invalid' };
    const { error } = await this.client.auth.updateUser({ password: newPassword });
    if (error) return { ok: false, reason: error.code === 'weak_password' || error.code === 'same_password' ? 'weak' : 'unavailable' };
    // Sign in again from the start (password + two-step verification) after a reset.
    await this.client.auth.signOut({ scope: 'global' });
    return { ok: true };
  }

  async changePassword(newPassword: string): Promise<ChangePasswordResult> {
    // The user's own session (publishable key). Supabase refuses it at aal1 when the user has a verified factor
    // (insufficient_aal); the portal asks for the code first in that case (accessDecision).
    const { error } = await this.client.auth.updateUser({ password: newPassword });
    if (!error) {
      await this.client.auth.signOut({ scope: 'others' });
      return { ok: true };
    }
    if (error.code === 'same_password') return { ok: false, reason: 'same' };
    if (error.code === 'weak_password') return { ok: false, reason: 'weak' };
    if (error.code === 'insufficient_aal' || error.code === 'reauthentication_needed') return { ok: false, reason: 'two_step' };
    return { ok: false, reason: 'unavailable' };
  }
}
