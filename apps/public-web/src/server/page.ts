import 'server-only';
import { setRequestLocale } from 'next-intl/server';
import { isLocale } from '@serp/i18n';
import { notFound } from 'next/navigation';
import { getSiteContext, type SiteContext } from './site';

export interface SiteParams {
  params: Promise<{ locale: string; site: string }>;
}

/** Every district page starts here: static locale for next-intl, then the resolved site (404 when not a site). */
export async function siteFromParams({ params }: SiteParams): Promise<SiteContext> {
  const { locale, site } = await params;
  if (!isLocale(locale)) notFound();
  setRequestLocale(locale);
  return getSiteContext(locale, site);
}
