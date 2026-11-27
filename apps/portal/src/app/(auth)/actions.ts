'use server';

import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import {
  accessDecision, firstIssueKey, inviteTokenSchema, mfaVerifySchema, newPasswordSchema, passwordSchema, resetCompleteSchema,
  resetRequestSchema, safeNextPath, signInSchema,
} from '@serp/auth';
import { localeCookie } from '@serp/i18n';
import { z } from 'zod';
import { getBackend } from '@/server/backend';
import { portalOrigin, secureCookies } from '@/server/config';
import { loadContext } from '@/server/data';
import { clearActivity, startActivity } from '@/server/session';

/**
 * Auth server actions. Every input is validated with Zod; errors are returned as i18n keys (no internal
 * detail reaches the user). Success paths redirect (which throws, so it stays outside try/catch).
 */

export interface FormState {
  error?: string;
  seconds?: number;
  sent?: boolean;
  email?: string;
}

async function finishSignIn(userId: string, next: string | null): Promise<never> {
  const be = await getBackend();
  const [ctx, assurance] = await Promise.all([loadContext(be), be.auth.getAssurance()]);
  const decision = accessDecision(ctx, assurance);
  if (decision.kind === 'no_access' || ctx.idle_timeout_minutes === null) {
    await be.auth.signOut();
    await clearActivity();
    redirect('/login?notice=no_access');
  }
  await startActivity(userId, ctx.idle_timeout_minutes);
  if (ctx.user?.preferred_locale) {
    (await cookies()).set(localeCookie, ctx.user.preferred_locale, { path: '/', sameSite: 'lax', secure: secureCookies(), maxAge: 31_536_000 });
  }
  if (decision.kind === 'two_step') redirect(next ? `/mfa?next=${encodeURIComponent(next)}` : '/mfa');
  if (decision.kind === 'change_password') redirect('/password');
  redirect(next ?? decision.landing);
}

export async function signInAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const email = String(formData.get('email') ?? '');
  const parsed = signInSchema.safeParse({ email, password: formData.get('password'), next: formData.get('next') ?? undefined });
  if (!parsed.success) return { error: firstIssueKey(parsed.error), email };
  const be = await getBackend();
  const result = await be.auth.signInWithPassword(parsed.data.email, parsed.data.password);
  if (!result.ok) {
    if (result.reason === 'locked') {
      return result.retryAfterSeconds ? { error: 'locked', seconds: result.retryAfterSeconds, email } : { error: 'lockedLater', email };
    }
    return { error: result.reason === 'invalid' ? 'invalid' : 'unavailable', email };
  }
  return finishSignIn(result.userId, safeNextPath(parsed.data.next));
}

export async function startEnrolmentAction(): Promise<{ factorId: string; qrImageUrl: string; secret: string } | { error: string }> {
  const be = await getBackend();
  if (!(await be.auth.getSession())) redirect('/login');
  try {
    const e = await be.auth.enrollTotp();
    return { factorId: e.factorId, qrImageUrl: e.qrImageUrl, secret: e.secret };
  } catch {
    return { error: 'unavailable' };
  }
}

export async function verifyTotpAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const factorId = formData.get('factorId');
  const parsed = mfaVerifySchema.safeParse({ code: formData.get('code'), factorId: typeof factorId === 'string' && factorId ? factorId : undefined });
  if (!parsed.success) return { error: firstIssueKey(parsed.error) };
  const be = await getBackend();
  const session = await be.auth.getSession();
  if (!session) redirect('/login?notice=expired');
  const result = await be.auth.verifyTotp(parsed.data.factorId ?? null, parsed.data.code);
  if (!result.ok) return { error: result.reason === 'unavailable' ? 'unavailable' : 'code_invalid' };
  return finishSignIn(session.userId, safeNextPath(formData.get('next')));
}

export async function requestResetAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const parsed = resetRequestSchema.safeParse({ email: formData.get('email') });
  if (!parsed.success) return { error: firstIssueKey(parsed.error) };
  const be = await getBackend();
  try {
    await be.auth.requestPasswordReset(parsed.data.email, `${portalOrigin()}/reset`);
  } catch {
    // same answer either way (no account enumeration)
  }
  return { sent: true };
}

export async function completeResetAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const str = (k: string) => (typeof formData.get(k) === 'string' && formData.get(k) !== '' ? String(formData.get(k)) : undefined);
  const parsed = resetCompleteSchema.safeParse({ token: str('token'), code: str('code'), password: formData.get('password'), confirm: formData.get('confirm') });
  if (!parsed.success) return { error: firstIssueKey(parsed.error) };
  const be = await getBackend();
  const link = parsed.data.code ? { code: parsed.data.code } : { token: parsed.data.token ?? '' };
  const result = await be.auth.completePasswordReset(link, parsed.data.password);
  if (!result.ok) {
    return { error: result.reason === 'expired' ? 'reset_link_expired' : result.reason === 'weak' ? 'password_needs_mix' : result.reason === 'invalid' ? 'reset_link_invalid' : 'unavailable' };
  }
  await clearActivity();
  redirect('/login?notice=reset_done');
}

const acceptSchema = z
  .object({ token: inviteTokenSchema, fullName: z.string().trim().min(1, 'name_required').max(200), password: passwordSchema, confirm: z.string() })
  .refine((v) => v.password === v.confirm, { message: 'password_mismatch', path: ['confirm'] });

export async function acceptInviteAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const parsed = acceptSchema.safeParse({
    token: formData.get('token'), fullName: formData.get('fullName'), password: formData.get('password'), confirm: formData.get('confirm'),
  });
  if (!parsed.success) return { error: firstIssueKey(parsed.error) };
  const be = await getBackend();
  const svc = await be.invitations();
  const result = await svc.accept(parsed.data.token, { fullName: parsed.data.fullName, password: parsed.data.password });
  if (!result.ok) return { error: `invite.${result.reason}` };
  redirect('/login?notice=invite_accepted');
}

/**
 * Forced password change after a temporary password from an administrator (SECURITY_DESIGN §3). The user's own session
 * sets the new password (AuthProvider.changePassword); only then does the server-only job end the forced change
 * (portal.password_changed), which derives the user's permissions again. Then the usual decision: two-step
 * verification when required (enrolment for a role that needs it), else the landing page. No password is logged.
 */
export async function changePasswordAction(_prev: FormState, formData: FormData): Promise<FormState> {
  const be = await getBackend();
  const session = await be.auth.getSession();
  if (!session) redirect('/login?notice=expired');
  const [ctx, assurance] = await Promise.all([loadContext(be), be.auth.getAssurance()]);
  const decision = accessDecision(ctx, assurance);
  if (decision.kind !== 'change_password') return finishSignIn(session.userId, null);

  const parsed = newPasswordSchema.safeParse({ password: formData.get('password'), confirm: formData.get('confirm') });
  if (!parsed.success) return { error: firstIssueKey(parsed.error) };
  const result = await be.auth.changePassword(parsed.data.password);
  if (!result.ok) return { error: `change.${result.reason}` };
  try {
    await (await be.userAdmin()).passwordChanged(session.userId);
  } catch {
    return { error: 'change.unavailable' };
  }
  return finishSignIn(session.userId, null);
}
