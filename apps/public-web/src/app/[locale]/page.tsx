import { getTranslations, setRequestLocale } from 'next-intl/server';
import { getMessages, isLocale } from '@serp/i18n';
import { Link } from '@/i18n/navigation';
import { routing } from '@/i18n/routing';

export default async function DistrictHome({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params;
  setRequestLocale(locale);
  const t = await getTranslations('publicSite');
  const c = await getTranslations('common');
  const other = routing.locales.find((l) => l !== locale) ?? routing.defaultLocale;
  // The switch link is labelled in its own language (taken from that language's catalogue).
  const otherName = isLocale(other) ? getMessages(other).common.languageName : other;
  return (
    <main id="main" className="mx-auto flex min-h-screen max-w-3xl flex-col justify-center gap-4 px-4 py-16">
      <h1 className="text-3xl font-semibold text-fg">{t('title')}</h1>
      <p className="rounded-xl border border-border-subtle bg-surface p-4 text-base text-muted">{t('notConnected')}</p>
      <nav aria-label={c('language')}>
        <Link href="/" locale={other} lang={other} className="text-link underline underline-offset-4">
          {otherName}
        </Link>
      </nav>
    </main>
  );
}
