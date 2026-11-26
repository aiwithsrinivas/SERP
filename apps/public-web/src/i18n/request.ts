import { getRequestConfig } from 'next-intl/server';
import { getMessages, isLocale } from '@serp/i18n';
import { routing } from './routing';

export default getRequestConfig(async ({ requestLocale }) => {
  const requested = await requestLocale;
  const locale = isLocale(requested) ? requested : routing.defaultLocale;
  return { locale, messages: getMessages(locale), timeZone: 'Asia/Kolkata' };
});
