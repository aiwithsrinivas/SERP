import en from '../messages/en.json';
import siteEn from '../messages/site.en.json';
import siteTe from '../messages/site.te.json';
import te from '../messages/te.json';
import type { Locale } from './config';

export type Messages = typeof en;
/** The public district sites' catalogue (kept apart so the portal does not ship it, and the site ships only it). */
export type SiteMessages = typeof siteEn;

const catalogues: Record<Locale, Messages> = { en, te };
const siteCatalogues: Record<Locale, SiteMessages> = { en: siteEn, te: siteTe };

export function getMessages(locale: Locale): Messages {
  return catalogues[locale];
}

export function getSiteMessages(locale: Locale): SiteMessages {
  return siteCatalogues[locale];
}
