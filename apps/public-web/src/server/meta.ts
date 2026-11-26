import 'server-only';
import type { Metadata } from 'next';
import { pick } from '@/lib/content';
import type { SitePage } from '@/lib/site-routing';
import { texts } from './i18n';
import { canonicalUrl, type SiteContext } from './site';

/**
 * Page metadata (PUBLIC_WEBSITE_SITEMAP §5): title "<Page> | DRDA <District>" (template set by the [site] layout),
 * canonical URL on the district's primary hostname when it has one, hreflang te/en + x-default, and noindex on hosts
 * without a district mapping (previews, the vercel.app URL).
 */
export async function pageMetadata(ctx: SiteContext, page: SitePage | string, title: string | null, description?: string): Promise<Metadata> {
  const m = await texts(ctx.locale, 'site.meta');
  const district = pick(ctx.locale, ctx.site.name_en, ctx.site.name_te);
  const siteName = m.t('siteName', { district });
  const url = canonicalUrl(ctx, page);
  return {
    title: title === null ? { absolute: siteName } : title,
    description: description ?? m.t('description', { district }),
    metadataBase: new URL(ctx.canonical.origin),
    alternates: {
      canonical: url,
      languages: { te: canonicalUrl(ctx, page, 'te'), en: canonicalUrl(ctx, page, 'en'), 'x-default': canonicalUrl(ctx, page, ctx.site.default_locale) },
    },
    robots: ctx.indexable ? { index: true, follow: true } : { index: false, follow: true },
    openGraph: { type: 'website', siteName, title: title ?? siteName, url, locale: ctx.locale === 'te' ? 'te_IN' : 'en_IN' },
    formatDetection: { telephone: false },
  };
}

export async function organisationLd(ctx: SiteContext): Promise<Record<string, unknown>> {
  const m = await texts(ctx.locale, 'site.meta');
  const district = pick(ctx.locale, ctx.site.name_en, ctx.site.name_te);
  return {
    '@context': 'https://schema.org',
    '@type': 'GovernmentOrganization',
    name: `DRDA ${ctx.site.name_en}`,
    alternateName: `District Rural Development Agency, ${ctx.site.name_en}`,
    description: m.t('orgDescription', { district }),
    url: canonicalUrl(ctx, 'home'),
    areaServed: { '@type': 'AdministrativeArea', name: `${ctx.site.name_en} district, Andhra Pradesh` },
    parentOrganization: { '@type': 'GovernmentOrganization', name: 'Society for Elimination of Rural Poverty (SERP), Government of Andhra Pradesh', url: 'https://serp.ap.gov.in' },
    inLanguage: ['te', 'en'],
  };
}

export function breadcrumbLd(ctx: SiteContext, items: { name: string; page: SitePage | string }[]): Record<string, unknown> {
  return {
    '@context': 'https://schema.org',
    '@type': 'BreadcrumbList',
    itemListElement: items.map((it, i) => ({ '@type': 'ListItem', position: i + 1, name: it.name, item: canonicalUrl(ctx, it.page) })),
  };
}
