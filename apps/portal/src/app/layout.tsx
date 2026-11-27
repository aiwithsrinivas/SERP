import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { NextIntlClientProvider } from 'next-intl';
import { getLocale, getMessages, getTranslations } from 'next-intl/server';
import { BASE_NAMESPACES, pickMessages } from '@/lib/client-messages';
import { anekTelugu, inter } from './fonts';
import './globals.css';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('portal');
  return { title: t('title'), description: t('platformName'), robots: { index: false, follow: false } };
}

export default async function RootLayout({ children }: { children: ReactNode }) {
  const locale = await getLocale();
  const messages = await getMessages();
  const t = await getTranslations('common');
  return (
    <html lang={locale} data-theme="dark" className={`${inter.variable} ${anekTelugu.variable}`}>
      <body className="min-h-screen font-sans antialiased">
        <a href="#main" className="sr-only focus:not-sr-only focus:absolute focus:left-4 focus:top-4 focus:rounded-[var(--radius-control)] focus:bg-surface focus:px-3 focus:py-2">
          {t('skipToContent')}
        </a>
        {/* Only the base namespaces go to the browser here; each section adds its own (OPEN_DECISIONS #166). */}
        <NextIntlClientProvider locale={locale} messages={pickMessages(messages as never, BASE_NAMESPACES)}>
          {children}
        </NextIntlClientProvider>
      </body>
    </html>
  );
}
