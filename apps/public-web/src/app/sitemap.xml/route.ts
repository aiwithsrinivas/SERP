import { headers } from 'next/headers';
import { sitemapXml } from '@/server/seo';

// sitemap.xml per hostname (PUBLIC_WEBSITE_SITEMAP §5), generated from the district's pages in both languages.
export const dynamic = 'force-dynamic';

export async function GET() {
  const body = await sitemapXml((await headers()).get('host'));
  return new Response(body, { headers: { 'Content-Type': 'application/xml; charset=utf-8', 'Cache-Control': 'public, max-age=300' } });
}
