import createMiddleware from 'next-intl/middleware';
import { NextResponse, type NextRequest } from 'next/server';
import { routing } from './i18n/routing';
import { parseHostHeader, rewriteTarget } from './lib/site-routing';

/**
 * Public-site proxy (ADR-24). No database access here: it only
 *  1. rejects requests without a valid Host header (404, never a default district);
 *  2. lets next-intl redirect paths without a locale (e.g. "/" -> "/te"); no locale cookie is set;
 *  3. rewrites /{locale}/... to the internal site token (/{locale}/h~{host}/... or /{locale}/p~{host}~{code}/...),
 *     which the [site] layout resolves against core.district_domains and the district registry.
 */
const intl = createMiddleware(routing);

export default function proxy(request: NextRequest) {
  // The Host header only (never X-Forwarded-Host, which a client could set): the edge allow-list decides which hosts
  // reach the app, and the database decides which district a host serves.
  const host = parseHostHeader(request.headers.get('host'));
  if (!host) return new NextResponse('Not found', { status: 404 });
  const target = rewriteTarget(request.nextUrl.pathname, host);
  if (target === null) return intl(request);
  const url = request.nextUrl.clone();
  url.pathname = target;
  return NextResponse.rewrite(url);
}

export const config = {
  matcher: ['/((?!_next|_vercel|art/|.*\\..*).*)'],
};
