import 'server-only';
import { getTranslations } from 'next-intl/server';
import type { Locale } from '@serp/i18n';

type Values = Record<string, string | number | Date>;

/**
 * Translations of one namespace in the page language (`t`) plus the Telugu second line of the approved design (`te`):
 * in the English view major headings carry their Telugu text underneath; in the Telugu view `te` returns undefined
 * and nothing is repeated (DESIGN_DIRECTION §4.5 "Type").
 */
export async function texts(locale: Locale, namespace: string) {
  const t = await getTranslations({ locale, namespace });
  const teT = locale === 'en' ? await getTranslations({ locale: 'te', namespace }) : null;
  return {
    t: (key: string, values?: Values) => t(key, values),
    te: (key: string, values?: Values): string | undefined => (teT ? teT(key, values) : undefined),
    has: (key: string) => t.has(key),
  };
}

export type Texts = Awaited<ReturnType<typeof texts>>;
