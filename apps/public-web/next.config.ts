import type { NextConfig } from 'next';
import createNextIntlPlugin from 'next-intl/plugin';

const withNextIntl = createNextIntlPlugin('./src/i18n/request.ts');

// Baseline security headers (SECURITY_DESIGN §1). Public sites load no third-party scripts, trackers or frames.
const securityHeaders = [
  { key: 'X-Frame-Options', value: 'DENY' },
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  { key: 'Permissions-Policy', value: 'camera=(), microphone=(), geolocation=(), payment=(), interest-cohort=()' },
  { key: 'Strict-Transport-Security', value: 'max-age=63072000; includeSubDomains' },
];

/**
 * Production builds (`next build`, NODE_ENV=production) can never contain the local stand-in (ADR-22, ADR-24): the
 * package is replaced by a stub that throws. `pnpm bundle-scan` double-checks the build output for its marker.
 * `next dev` resolves the real package so `pnpm dev:public:local` and the e2e tests run against PGlite as role anon.
 */
// eslint-disable-next-line no-restricted-properties -- build-time switch (NODE_ENV) only; no runtime configuration or secret is read here
const isProductionBuild = process.env.NODE_ENV === 'production';

const config: NextConfig = {
  poweredByHeader: false,
  agentRules: false,
  devIndicators: false,
  reactStrictMode: true,
  transpilePackages: ['@serp/i18n', '@serp/design-tokens', '@serp/db', ...(isProductionBuild ? [] : ['@serp/local-stack'])],
  // PGlite loads its WASM and data files at runtime; it must not be bundled.
  serverExternalPackages: ['@electric-sql/pglite'],
  turbopack: isProductionBuild
    ? { resolveAlias: { '@serp/local-stack': './src/server/local-stack-disabled.ts' } }
    : {},
  async headers() {
    return [
      { source: '/:path*', headers: securityHeaders },
      { source: '/art/:file*', headers: [{ key: 'Cache-Control', value: 'public, max-age=604800, stale-while-revalidate=86400' }] },
    ];
  },
};

export default withNextIntl(config);
