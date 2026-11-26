import createMiddleware from 'next-intl/middleware';
import { routing } from './i18n/routing';

// Locale negotiation. Host -> district resolution (core.district_domains, publishable key only;
// unknown host = 404, never a default district) is added when the public data layer lands (Phase 2a).
export default createMiddleware(routing);

export const config = {
  matcher: ['/((?!_next|_vercel|.*\\..*).*)'],
};
