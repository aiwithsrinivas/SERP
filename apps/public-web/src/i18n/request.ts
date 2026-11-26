import { getRequestConfig } from 'next-intl/server';
import { getMessages, getSiteMessages, isLocale } from '@serp/i18n';
import { routing } from './routing';

// The public site uses its own catalogue (site.*) plus the shared `common` strings.
export default getRequestConfig(async ({ requestLocale }) => {
  const requested = await requestLocale;
  const locale = isLocale(requested) ? requested : routing.defaultLocale;
  return {
    locale,
    messages: { common: getMessages(locale).common, ...getSiteMessages(locale) },
    timeZone: 'Asia/Kolkata',
  };
});
