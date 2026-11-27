import type { Metadata } from 'next';
import { redirect } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { accessDecision } from '@serp/auth';
import { signOutAction } from '@/app/actions/session';
import { getPortalSession } from '@/server/session';
import { ChangePasswordForm } from './change-password-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('users.change'))('title') };
}

/**
 * Forced password change (SECURITY_DESIGN §3): an account on a temporary password from an administrator comes here
 * after sign-in, before anything else. Everything else redirects away: no session = sign-in; no access = end; a
 * verified factor not yet answered = /mfa first; no forced change = the usual landing (via the page guard).
 */
// helpKey: auth.temporary-password
export default async function ChangePasswordPage() {
  const s = await getPortalSession();
  if (!s) redirect('/login');
  const decision = accessDecision(s.ctx, s.assurance);
  if (decision.kind === 'no_access') redirect('/session/end?reason=no_access');
  if (decision.kind === 'two_step') redirect('/mfa');
  if (decision.kind === 'ok') redirect(decision.landing);
  const t = await getTranslations('users.change');
  return (
    <section className="card grid gap-5 p-6" aria-labelledby="change-title" data-help-key="auth.temporary-password">
      <h1 id="change-title" className="text-2xl font-semibold">{t('title')}</h1>
      <p className="text-sm text-muted">{t('intro')}</p>
      <ChangePasswordForm />
      <form action={signOutAction} className="text-sm text-muted">
        {t('signedInAs', { email: s.session.email ?? '' })}{' '}
        <button type="submit" className="link">{t('notYou')}</button>
      </form>
    </section>
  );
}
