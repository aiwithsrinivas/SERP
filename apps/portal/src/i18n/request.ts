import { cookies } from 'next/headers';
import { getRequestConfig } from 'next-intl/server';
import { defaultLocale, getMessages, isLocale, localeCookie } from '@serp/i18n';

// The portal keeps the district in the URL (/d/{code}, ADR-04) and the language in a cookie.
export default getRequestConfig(async () => {
  const stored = (await cookies()).get(localeCookie)?.value;
  const locale = isLocale(stored) ? stored : defaultLocale;
  return { locale, messages: getMessages(locale), timeZone: 'Asia/Kolkata' };
});
