import type { Metadata } from 'next';
import { redirect } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { accessDecision, safeNextPath } from '@serp/auth';
import { z } from 'zod';
import { LanguageSwitch } from '@/components/language-switch';
import { Notice } from '@/components/notice';
import { getPortalSession } from '@/server/session';
import { LoginForm } from './login-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('auth.login'))('title') };
}

const noticeSchema = z.enum(['idle', 'expired', 'no_access', 'signed_out', 'reset_done', 'invite_accepted']);

// helpKey: auth.sign-in (docs/kb/auth-sign-in.en.md / .te.md)
export default async function LoginPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const params = await searchParams;
  const s = await getPortalSession();
  if (s) {
    const d = accessDecision(s.ctx, s.assurance);
    if (d.kind === 'ok') redirect(d.landing);
    if (d.kind === 'two_step') redirect('/mfa');
  }
  const t = await getTranslations('auth');
  const notice = noticeSchema.safeParse(params.notice);
  const next = safeNextPath(params.next);
  return (
    <section className="card grid gap-5 p-6" aria-labelledby="login-title" data-help-key="auth.sign-in">
      <div className="flex items-start justify-between gap-3">
        <h1 id="login-title" className="text-2xl font-semibold">{t('login.title')}</h1>
        <LanguageSwitch back="/login" />
      </div>
      {notice.success ? <Notice tone={notice.data === 'no_access' ? 'warn' : 'info'}>{t(`notices.${notice.data}`)}</Notice> : null}
      <LoginForm next={next} />
    </section>
  );
}
