import type { Metadata } from 'next';
import { redirect } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { landingPath, safeNextPath } from '@serp/auth';
import { signOutAction } from '@/app/actions/session';
import { getPortalSession } from '@/server/session';
import { MfaForm } from './mfa-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('auth.mfa'))('title') };
}

// helpKey: auth.two-step (docs/kb/auth-sign-in.en.md §2)
export default async function MfaPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const s = await getPortalSession();
  if (!s) redirect('/login');
  if (!s.ctx.has_active_assignment) redirect('/session/end?reason=no_access');
  if (s.assurance.current === 'aal2') redirect(landingPath(s.ctx));
  const t = await getTranslations('auth.mfa');
  const mode = s.assurance.verifiedFactors > 0 ? 'challenge' : 'enrol';
  const next = safeNextPath((await searchParams).next);
  return (
    <section className="card grid gap-5 p-6" aria-labelledby="mfa-title" data-help-key="auth.two-step">
      <h1 id="mfa-title" className="text-2xl font-semibold">{mode === 'enrol' ? t('enrolTitle') : t('title')}</h1>
      <p className="text-sm text-muted">{mode === 'enrol' ? t('enrolIntro') : t('challengeIntro')}</p>
      <MfaForm mode={mode} next={next} />
      <form action={signOutAction} className="text-sm text-muted">
        {t('signedInAs', { email: s.session.email ?? '' })}{' '}
        <button type="submit" className="link">{t('notYou')}</button>
      </form>
    </section>
  );
}
