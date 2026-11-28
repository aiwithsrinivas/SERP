import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { FaDevice, FaSignOut } from '@/components/fieldapp/fa-me';
import { FaInstall } from '@/components/fieldapp/fa-ui';
import { LanguageSwitch } from '@/components/language-switch';
import { requireFieldApp } from '@/server/fieldapp';
import { featureEnabled } from '@/server/platform';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('me.title') };
}

/** Me: language (kept per user), install on this phone (feature flag fieldapp.install_hint, Platform Control), this phone's id and app version, sign out with the unsent guard. */
export default async function FieldMe({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, installHint] = await Promise.all([getTranslations('fieldApp.me'), featureEnabled(s.be, 'fieldapp.install_hint', district)]);
  return (
    <>
      <h1 className="fa-h1">{t('title')}</h1>
      <section aria-labelledby="fa-lang" className="grid gap-2">
        <h2 id="fa-lang" className="fa-h2">{t('language')}</h2>
        <LanguageSwitch back={`/f/${district}/settings`} />
      </section>
      {installHint ? (
        <section aria-labelledby="fa-inst" className="grid gap-2">
          <h2 id="fa-inst" className="fa-h2">{t('install')}</h2>
          <FaInstall />
        </section>
      ) : null}
      <section aria-labelledby="fa-phone" className="grid gap-2">
        <h2 id="fa-phone" className="fa-h2">{t('phone')}</h2>
        <FaDevice />
      </section>
      <section aria-labelledby="fa-out" className="grid gap-2">
        <h2 id="fa-out" className="fa-h2">{t('signOut')}</h2>
        <FaSignOut />
      </section>
      <a className="fa-link" href={`/d/${district}`}>{t('portal')}</a>
    </>
  );
}
