import { defineRouting } from 'next-intl/routing';
import { defaultLocale, locales } from '@serp/i18n';

// Public URLs carry the language (/te/..., /en/...); Telugu is the default (OPEN_DECISIONS #7).
// No locale cookie and no alternate-links header: the public site sets no cookies (CLAUDE.md principle 10) and
// writes hreflang itself in the page metadata.
export const routing = defineRouting({ locales, defaultLocale, localePrefix: 'always', localeCookie: false, alternateLinks: false });
