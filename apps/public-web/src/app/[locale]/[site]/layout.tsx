import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { setRequestLocale } from 'next-intl/server';
import { isLocale } from '@serp/i18n';
import { pick } from '@/lib/content';
import { encodeSiteToken } from '@/lib/site-routing';
import { isBackendConfigured } from '@/server/backend';
import { loadSites } from '@/server/data';
import { texts } from '@/server/i18n';
import { getContext } from '@/server/site';

/**
 * Static generation per district and locale (PUBLIC_WEBSITE_SITEMAP §5): every primary hostname is prerendered at
 * build time when the data API is reachable; other sites and path-mode URLs are generated on first request and then
 * served from the ISR cache, revalidated every REVALIDATE_SECONDS or by tag when content is published.
 */
export const revalidate = 300;
export const dynamicParams = true;

export async function generateStaticParams({ params }: { params: { locale: string } }) {
  if (!isBackendConfigured()) return [];
  try {
    const sites = await loadSites();
    return sites
      .filter((s) => s.primary_hostname)
      .map((s) => ({ locale: params.locale, site: encodeSiteToken({ kind: 'host', host: { hostname: s.primary_hostname as string, port: null } }) }));
  } catch {
    return []; // the data API is not reachable at build time: pages are generated on first request instead
  }
}

export async function generateMetadata({ params }: { params: Promise<{ locale: string; site: string }> }): Promise<Metadata> {
  const { locale, site } = await params;
  const ctx = await getContext(locale, site);
  const m = await texts(ctx.locale, 'site.meta');
  if (ctx.kind === 'directory') return { title: m.t('directoryTitle'), description: m.t('directoryDescription'), robots: { index: false, follow: true } };
  const district = pick(ctx.locale, ctx.site.name_en, ctx.site.name_te);
  return { title: { template: m.t('titleTemplate', { district }), default: m.t('siteName', { district }) } };
}

export default async function SiteLayout({ children, params }: { children: ReactNode; params: Promise<{ locale: string; site: string }> }) {
  const { locale, site } = await params;
  if (isLocale(locale)) setRequestLocale(locale);
  await getContext(locale, site); // 404 for an invalid token, a path URL on a mapped host or an unknown district
  return children;
}
