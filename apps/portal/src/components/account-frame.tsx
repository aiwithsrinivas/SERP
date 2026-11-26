import Link from 'next/link';
import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { signOutAction } from '@/app/actions/session';
import { Icon } from '@/components/icon';
import { LanguageSwitch } from '@/components/language-switch';

/** Frame for pages outside a district workspace: the district chooser (/) and My account (/me). */
export async function AccountFrame({ back, children }: { back: string; children: ReactNode }) {
  const t = await getTranslations();
  return (
    <>
      <header className="topbar">
        <Link href="/" className="flex items-center gap-2.5">
          <span className="brand-mark" aria-hidden="true">{t('portal.brandMark')}</span>
          <span className="font-bold">{t('portal.brand')}</span>
        </Link>
        <span className="flex-1" />
        <LanguageSwitch back={back} />
        <Link href="/me" className="icon-btn" aria-label={t('shell.account')} title={t('shell.account')}>
          <Icon name="settings" />
        </Link>
        <form action={signOutAction}>
          <button type="submit" className="icon-btn" aria-label={t('common.signOut')} title={t('common.signOut')}>
            <Icon name="logout" />
          </button>
        </form>
      </header>
      <main id="main" className="mx-auto w-full max-w-4xl px-4 py-8">{children}</main>
    </>
  );
}
