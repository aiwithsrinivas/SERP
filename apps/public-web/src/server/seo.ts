import 'server-only';
import { locales } from '@serp/i18n';
import { originOf, PAGE_SLUGS, parseHostHeader, sitePath, type SiteBase } from '@/lib/site-routing';
import { productPage } from '@serp/db';
import { loadPages, loadProducts, loadSite, resolveHost } from './data';

/**
 * Per-host robots.txt and sitemap.xml (PUBLIC_WEBSITE_SITEMAP §5). Only a hostname mapped to a district site
 * (core.district_domains, active, site switched on) is indexable; every other host (previews, the vercel.app URL,
 * localhost) gets "Disallow: /" and an empty sitemap, matching the noindex on its pages.
 */
export async function hostSite(hostHeader: string | null) {
  const host = parseHostHeader(hostHeader);
  if (!host) return null;
  const code = await resolveHost(host.hostname);
  if (!code) return { host, site: null };
  const site = await loadSite(code);
  return { host, site };
}

export async function robotsTxt(hostHeader: string | null): Promise<string> {
  const r = await hostSite(hostHeader);
  if (!r?.site) return 'User-agent: *\nDisallow: /\n';
  return `User-agent: *\nAllow: /\n\nSitemap: ${originOf(r.host)}/sitemap.xml\n`;
}

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

export async function sitemapXml(hostHeader: string | null): Promise<string> {
  const head = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n';
  const r = await hostSite(hostHeader);
  if (!r?.site) return `${head}</urlset>\n`;
  const origin = originOf(r.host);
  const base: SiteBase = { mode: 'host', code: r.site.code };
  const [schemes, products] = await Promise.all([loadPages(r.site.code, 'scheme'), loadProducts(r.site.code)]);
  const pages = ['home', ...PAGE_SLUGS, ...schemes.map((s) => `schemes/${s.slug}`), ...products.map((p) => productPage(p.slug))];
  const lastmod = r.site.last_updated ? r.site.last_updated.slice(0, 10) : null;
  const entries = pages.flatMap((page) => locales.map((locale) => {
    const loc = `${origin}${sitePath(base, locale, page)}`;
    const alts = locales.map((l) => `    <xhtml:link rel="alternate" hreflang="${l}" href="${esc(`${origin}${sitePath(base, l, page)}`)}"/>`).join('\n');
    return `  <url>\n    <loc>${esc(loc)}</loc>\n${lastmod ? `    <lastmod>${lastmod}</lastmod>\n` : ''}${alts}\n  </url>`;
  }));
  return `${head}${entries.join('\n')}\n</urlset>\n`;
}
