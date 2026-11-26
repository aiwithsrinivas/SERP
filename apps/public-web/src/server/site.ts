import 'server-only';
import { notFound } from 'next/navigation';
import { cache } from 'react';
import type { Site, SiteListRow } from '@serp/db';
import { isLocale, type Locale } from '@serp/i18n';
import { originOf, parseSiteToken, sitePath, type SiteBase, type SitePage } from '@/lib/site-routing';
import { loadSite, loadSites, resolveHost } from './data';

/**
 * Resolves the internal [site] token (written by src/proxy.ts) to a district site or the directory (ADR-24):
 *  - host token, hostname mapped (core.district_domains, active, site switched on) -> that district, host-mode links;
 *  - host token, no mapping                                                       -> the directory of sites;
 *  - path token on a host WITHOUT a mapping, district site switched on            -> that district, path-mode links;
 *  - anything else (path URL on a mapped host, unknown or switched-off district)  -> 404, never a default district.
 */
export interface SiteContext {
  kind: 'site';
  locale: Locale;
  token: string;
  base: SiteBase;
  site: Site;
  /** Origin the request came in on. */
  origin: string;
  /** Where canonical URLs point: the district's primary hostname when it has one, else this origin. */
  canonical: { origin: string; base: SiteBase };
  /** Only mapped district hosts are indexed; unmapped hosts (previews, the vercel.app URL) are not. */
  indexable: boolean;
}

export interface DirectoryContext {
  kind: 'directory';
  locale: Locale;
  token: string;
  origin: string;
  sites: SiteListRow[];
}

export const getContext = cache(async (localeParam: string, token: string): Promise<SiteContext | DirectoryContext> => {
  if (!isLocale(localeParam)) notFound();
  const locale = localeParam;
  const parsed = parseSiteToken(token);
  if (!parsed) notFound();
  const origin = originOf(parsed.host);
  const mapped = await resolveHost(parsed.host.hostname);

  if (parsed.kind === 'host') {
    if (!mapped) return { kind: 'directory', locale, token, origin, sites: await loadSites() };
    const site = await loadSite(mapped);
    if (!site) notFound();
    const base: SiteBase = { mode: 'host', code: site.code };
    return { kind: 'site', locale, token, base, site, origin, canonical: { origin, base }, indexable: true };
  }

  if (mapped) notFound(); // a mapped host serves only its own district (SECURITY_DESIGN §7 host-header threat)
  const site = await loadSite(parsed.code);
  if (!site) notFound();
  const base: SiteBase = { mode: 'path', code: site.code };
  const canonical = site.primary_hostname
    ? { origin: originOf({ hostname: site.primary_hostname, port: null }), base: { mode: 'host', code: site.code } as SiteBase }
    : { origin, base };
  return { kind: 'site', locale, token, base, site, origin, canonical, indexable: false };
});

export async function getSiteContext(locale: string, token: string): Promise<SiteContext> {
  const ctx = await getContext(locale, token);
  if (ctx.kind !== 'site') notFound();
  return ctx;
}

export function href(ctx: SiteContext, page: SitePage, hash?: string, locale: Locale = ctx.locale): string {
  return sitePath(ctx.base, locale, page, hash);
}

export function canonicalUrl(ctx: SiteContext, page: SitePage | string, locale: Locale = ctx.locale): string {
  return `${ctx.canonical.origin}${sitePath(ctx.canonical.base, locale, page)}`;
}
