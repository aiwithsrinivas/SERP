/**
 * District resolution for the public sites (ADR-24). Pure functions, unit-tested; no I/O.
 *
 * Public URLs:
 *   host mode  https://<mapped host>/{locale}/{page...}        host -> district via core.district_domains
 *   path mode  https://<unmapped host>/{locale}/{district}/... hosts without a mapping (e.g. the vercel.app URL)
 *   directory  https://<unmapped host>/{locale}                lists the districts whose public site is switched on
 *
 * The proxy cannot reach the database, so it only rewrites the URL to an internal "site token" segment:
 *   /{locale}/h~{host}/{page...}           a host-mode candidate (first segment is empty or a known page)
 *   /{locale}/p~{host}~{code}/{page...}    a path-mode candidate (first segment is anything else)
 * The [site] layout then resolves the token against the database: a mapped host serves only its own district and
 * never path-mode URLs; an unknown district is a 404. Ports are kept as `_<port>` (hostnames never contain `_`).
 */
import { isLocale, type Locale } from '@serp/i18n';

/** First URL segments that are pages of a district site (they can never be district codes). */
export const PAGE_SLUGS = [
  'about', 'schemes', 'start-a-business', 'livelihoods', 'projects', 'updates', 'contact', 'for-buyers',
  'accessibility', 'privacy', 'terms', 'hyperlink-policy', 'copyright', 'help', 'sitemap', 'screen-reader-access',
  'products',
] as const;
export type PageSlug = (typeof PAGE_SLUGS)[number];
export type SitePage = 'home' | PageSlug;

const PAGE_SET: ReadonlySet<string> = new Set(PAGE_SLUGS);
export const isPageSlug = (s: string): s is PageSlug => PAGE_SET.has(s);

const HOSTNAME = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*$/;
const DISTRICT_CODE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export interface HostPort {
  hostname: string;
  port: string | null;
}

/** Parses a Host header value ("Example.org:3000") into a lower-case hostname and an optional port; null if invalid. */
export function parseHostHeader(value: string | null | undefined): HostPort | null {
  if (!value) return null;
  const m = /^([^:]+)(?::(\d{1,5}))?$/.exec(value.trim().toLowerCase());
  if (!m || m[1] === undefined) return null;
  const hostname = m[1].replace(/\.$/, '');
  if (hostname.length > 253 || !HOSTNAME.test(hostname)) return null;
  return { hostname, port: m[2] ?? null };
}

const hostKey = (h: HostPort) => (h.port ? `${h.hostname}_${h.port}` : h.hostname);

function parseHostKey(key: string): HostPort | null {
  const m = /^([a-z0-9.-]+)(?:_(\d{1,5}))?$/.exec(key);
  if (!m || m[1] === undefined || !HOSTNAME.test(m[1])) return null;
  return { hostname: m[1], port: m[2] ?? null };
}

export type SiteToken =
  | { kind: 'host'; host: HostPort }
  | { kind: 'path'; host: HostPort; code: string };

export function encodeSiteToken(token: SiteToken): string {
  return token.kind === 'host' ? `h~${hostKey(token.host)}` : `p~${hostKey(token.host)}~${token.code}`;
}

export function parseSiteToken(raw: string): SiteToken | null {
  const value = decodeURIComponent(raw);
  const parts = value.split('~');
  if (parts[0] === 'h' && parts.length === 2 && parts[1]) {
    const host = parseHostKey(parts[1]);
    return host ? { kind: 'host', host } : null;
  }
  if (parts[0] === 'p' && parts.length === 3 && parts[1] && parts[2]) {
    const host = parseHostKey(parts[1]);
    if (!host || !DISTRICT_CODE.test(parts[2]) || isPageSlug(parts[2])) return null;
    return { kind: 'path', host, code: parts[2] };
  }
  return null;
}

/**
 * The internal path the proxy rewrites a public path to, or null when the path is not a localised site path
 * (e.g. "/" or "/robots.txt"), in which case the proxy leaves it to the locale middleware.
 */
export function rewriteTarget(pathname: string, host: HostPort): string | null {
  const segs = pathname.split('/').filter(Boolean);
  const [locale, first, ...rest] = segs;
  if (!locale || !isLocale(locale)) return null;
  if (first !== undefined && (first.includes('~') || first.startsWith('_'))) return `/${locale}/_invalid`;
  if (first === undefined || isPageSlug(first)) {
    const tail = [first, ...rest].filter((s): s is string => s !== undefined);
    return `/${[locale, encodeSiteToken({ kind: 'host', host }), ...tail].join('/')}`;
  }
  if (!DISTRICT_CODE.test(first)) return `/${locale}/_invalid`;
  return `/${[locale, encodeSiteToken({ kind: 'path', host, code: first }), ...rest].join('/')}`;
}

const LOCAL_HOST = /(^|\.)localhost$|^127\.0\.0\.1$/;

export function originOf(host: HostPort): string {
  const scheme = LOCAL_HOST.test(host.hostname) ? 'http' : 'https';
  return `${scheme}://${host.hostname}${host.port ? `:${host.port}` : ''}`;
}

/** How links are written for a resolved site: host mode has no district segment. */
export interface SiteBase {
  mode: 'host' | 'path';
  code: string;
}

/** Public path of a page of a site, e.g. ("path", "<code>") + "about" -> "/te/<code>/about". */
export function sitePath(base: SiteBase, locale: Locale, page: SitePage | string, hash?: string): string {
  const prefix = base.mode === 'host' ? `/${locale}` : `/${locale}/${base.code}`;
  const path = page === 'home' || page === '' ? prefix : `${prefix}/${page}`;
  return hash ? `${path}#${hash}` : path;
}

/**
 * The home link of a 404 page, from the public pathname only (no data is available there): the locale root, which is
 * the district home on a mapped host and the list of district sites elsewhere.
 */
export function homeFromPathname(pathname: string): string {
  const [locale] = pathname.split('/').filter(Boolean);
  return locale && isLocale(locale) ? `/${locale}` : '/';
}
