import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { twoStepStatus } from '@serp/auth';
import { signOutAction } from '@/app/actions/session';
import { AccountFrame } from '@/components/account-frame';
import { LanguageSwitch } from '@/components/language-switch';
import { formatDay, localName } from '@/lib/names';
import { requirePortalSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('me'))('title') };
}

/** My account (DESIGN_DIRECTION §5.4, first cards): profile, districts & roles, language, two-step status, sign out. */
// helpKey: auth.two-step (docs/kb/auth-sign-in.en.md §2)
export default async function MePage() {
  const s = await requirePortalSession();
  const t = await getTranslations();
  const locale = await getLocale();
  const status = twoStepStatus(s.ctx, s.assurance);
  const tone = status === 'off' ? undefined : 'ok';
  return (
    <AccountFrame back="/me">
      <h1 className="text-2xl font-semibold">{t('me.title')}</h1>
      <div className="mt-6 grid gap-4">
        <section className="card p-5" aria-labelledby="me-profile">
          <h2 id="me-profile" className="text-base font-semibold">{t('me.profile')}</h2>
          <dl className="mt-3 grid gap-x-6 gap-y-2 text-sm sm:grid-cols-[auto_1fr]">
            <dt className="text-muted">{t('me.name')}</dt><dd>{s.ctx.user?.full_name ?? ''}</dd>
            <dt className="text-muted">{t('me.email')}</dt><dd className="break-all">{s.ctx.user?.email ?? s.session.email}</dd>
            <dt className="text-muted">{t('me.userId')}</dt><dd className="break-all font-mono text-xs">{s.session.userId}</dd>
          </dl>
        </section>

        <section className="card p-5" aria-labelledby="me-assignments">
          <h2 id="me-assignments" className="text-base font-semibold">{t('me.assignments')}</h2>
          {s.ctx.assignments.length === 0 ? <p className="mt-2 text-sm text-muted">{t('me.noAssignments')}</p> : (
            <ul className="mt-3 grid gap-2">
              {s.ctx.assignments.map((a) => (
                <li key={a.id} className="flex flex-wrap items-center gap-2 rounded-[var(--radius-control)] border border-border-subtle px-3 py-2 text-sm">
                  <span className="role-badge">{localName(locale, a.role_name_en, a.role_name_te)}</span>
                  <span>{a.district_id ? localName(locale, a.district_name_en, a.district_name_te) : t('shell.allDistricts')}</span>
                  {a.scope_name_en ? <span className="text-muted">· {localName(locale, a.scope_name_en, a.scope_name_te)}</span> : null}
                  <span className="text-muted">
                    · {a.valid_to ? t('staff.fromTo', { from: formatDay(locale, a.valid_from), to: formatDay(locale, a.valid_to) }) : t('staff.from', { from: formatDay(locale, a.valid_from) })}
                  </span>
                  <span className="pill ml-auto" data-tone={a.state === 'active' ? 'ok' : a.state === 'ended' ? 'bad' : 'warn'}>{t(`staff.state.${a.state}`)}</span>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="card p-5" aria-labelledby="me-language">
          <h2 id="me-language" className="text-base font-semibold">{t('me.language')}</h2>
          <p className="mt-1 text-sm text-muted">{t('me.languageHelp')}</p>
          <div className="mt-3"><LanguageSwitch back="/me" /></div>
        </section>

        <section className="card p-5" aria-labelledby="me-security" data-help-key="auth.two-step">
          <h2 id="me-security" className="text-base font-semibold">{t('me.security')}</h2>
          <div className="mt-3 flex flex-wrap items-center gap-3">
            <span className="text-sm font-medium">{t('me.twoStep')}</span>
            <span className="pill" data-tone={tone} data-testid="two-step-status">{t(`me.twoStepStatus.${status}`)}</span>
          </div>
          <p className="mt-1 text-sm text-muted">{t(`me.twoStepHelp.${status}`)}</p>
          {status === 'off' ? <Link href="/mfa" className="link mt-2 inline-block text-sm">{t('me.setUpTwoStep')}</Link> : null}
          <form action={signOutAction} className="mt-4 flex flex-wrap items-center gap-3">
            <button type="submit" className="btn btn-ghost">{t('common.signOut')}</button>
            <span className="text-sm text-muted">{t('me.signOutHelp')}</span>
          </form>
        </section>
      </div>
    </AccountFrame>
  );
}
