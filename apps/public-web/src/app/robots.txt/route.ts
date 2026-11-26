import { headers } from 'next/headers';
import { robotsTxt } from '@/server/seo';

// robots.txt per hostname (PUBLIC_WEBSITE_SITEMAP §5): mapped district hosts are indexed, every other host is not.
export const dynamic = 'force-dynamic';

export async function GET() {
  const body = await robotsTxt((await headers()).get('host'));
  return new Response(body, { headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'public, max-age=300' } });
}
