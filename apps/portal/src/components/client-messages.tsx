import type { ReactNode } from 'react';
import { NextIntlClientProvider } from 'next-intl';
import { getLocale, getMessages } from 'next-intl/server';
import { BASE_NAMESPACES, SECTION_NAMESPACES, pickMessages, type Section } from '@/lib/client-messages';

/**
 * Gives the client components of one section the messages they use, and nothing else (OPEN_DECISIONS #166). A nested
 * NextIntlClientProvider replaces the parent's messages, so the base set is included again.
 */
export async function SectionMessages({ section, children }: { section: Section; children: ReactNode }) {
  const [locale, messages] = await Promise.all([getLocale(), getMessages()]);
  return (
    <NextIntlClientProvider locale={locale} messages={pickMessages(messages as never, [...BASE_NAMESPACES, ...SECTION_NAMESPACES[section]])}>
      {children}
    </NextIntlClientProvider>
  );
}
