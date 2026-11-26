/** Telugu name when the locale is te and one exists, else the English (LGD) name. */
export function localName(locale: string, en: string | null | undefined, te: string | null | undefined): string {
  return (locale === 'te' && te ? te : en) ?? '';
}

/** Up to two initials for avatars and the district emblem (derived from data, never hard-coded). */
export function initials(text: string | null | undefined): string {
  const words = (text ?? '').replace(/[^\p{L}\p{N}\s]/gu, ' ').split(/\s+/).filter(Boolean);
  return words.slice(0, 2).map((w) => w[0]?.toUpperCase() ?? '').join('') || '?';
}

export function formatDay(locale: string, iso: string | null): string {
  if (!iso) return '';
  return new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeZone: 'Asia/Kolkata' })
    .format(new Date(iso.length === 10 ? `${iso}T00:00:00Z` : iso));
}
