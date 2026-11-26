import { defineRouting } from 'next-intl/routing';
import { defaultLocale, locales } from '@serp/i18n';

// Public URLs carry the language (/te/..., /en/...); Telugu is the default (OPEN_DECISIONS #7).
export const routing = defineRouting({ locales, defaultLocale, localePrefix: 'always' });
