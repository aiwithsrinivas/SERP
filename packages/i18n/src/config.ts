/**
 * Interface languages. Telugu is the default (OPEN_DECISIONS #7); a district's own default comes from
 * core.districts.default_locale at runtime. The locale list is a platform decision (CLAUDE.md: te + en).
 */
export const locales = ['te', 'en'] as const;
export type Locale = (typeof locales)[number];
export const defaultLocale: Locale = 'te';

export function isLocale(value: unknown): value is Locale {
  return typeof value === 'string' && (locales as readonly string[]).includes(value);
}

/** BCP 47 tags used for Intl formatting (Indian grouping: 12,34,567). */
export const intlTag: Record<Locale, string> = { te: 'te-IN', en: 'en-IN' };

/** Cookie the portal uses to remember the chosen language (the public site uses the URL prefix). */
export const localeCookie = 'NEXT_LOCALE';
