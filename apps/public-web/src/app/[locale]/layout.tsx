import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import { notFound } from 'next/navigation';
import { hasLocale, NextIntlClientProvider } from 'next-intl';
import { getTranslations, setRequestLocale } from 'next-intl/server';
import { getSiteMessages } from '@serp/i18n';
import { routing } from '@/i18n/routing';
import { anekTelugu, inter } from '../fonts';
import '../globals.css';

export function generateStaticParams() {
  return routing.locales.map((locale) => ({ locale }));
}

export async function generateMetadata({ params }: { params: Promise<{ locale: string }> }): Promise<Metadata> {
  const { locale } = await params;
  const t = await getTranslations({ locale, namespace: 'site.meta' });
  return { title: t('directoryTitle'), description: t('directoryDescription') };
}

export const viewport: Viewport = { width: 'device-width', initialScale: 1, themeColor: '#0B3026' };

/**
 * Root of the public sites: one light theme (DESIGN_DIRECTION §4.5), Inter + Anek Telugu self-hosted by next/font.
 * Client components receive their text as props; only the error/404 strings travel to the browser.
 */
export default async function LocaleLayout({ children, params }: { children: ReactNode; params: Promise<{ locale: string }> }) {
  const { locale } = await params;
  if (!hasLocale(routing.locales, locale)) notFound();
  setRequestLocale(locale);
  const site = getSiteMessages(locale).site;
  return (
    <html lang={locale} data-theme="light" className={`${inter.variable} ${anekTelugu.variable}`}>
      <body className="pd-body">
        <NextIntlClientProvider locale={locale} messages={{ site: { error: site.error, notFound: site.notFound } }}>
          {children}
        </NextIntlClientProvider>
      </body>
    </html>
  );
}
