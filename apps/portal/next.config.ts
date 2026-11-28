import type { NextConfig } from 'next';
import createNextIntlPlugin from 'next-intl/plugin';

const withNextIntl = createNextIntlPlugin('./src/i18n/request.ts');

// Baseline security headers (SECURITY_DESIGN §1). A nonce-based CSP is a listed gap (release note).
const PORTAL_PERMISSIONS = 'camera=(), microphone=(), geolocation=(), payment=()';
const FIELD_APP_PERMISSIONS = 'camera=(), microphone=(), geolocation=(self), payment=()';
const securityHeaders = [
  { key: 'X-Frame-Options', value: 'DENY' },
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  { key: 'Permissions-Policy', value: PORTAL_PERMISSIONS },
  { key: 'Strict-Transport-Security', value: 'max-age=63072000; includeSubDomains' },
];

/**
 * Production builds (`next build`, NODE_ENV=production) can never contain the local stand-in (ADR-22): the
 * package is replaced by a stub that throws. `pnpm bundle-scan` double-checks the build output for its marker.
 * `next dev` resolves the real package so the whole flow runs locally.
 */
const isProductionBuild = process.env.NODE_ENV === 'production';

const config: NextConfig = {
  poweredByHeader: false,
  // Do not write AGENTS.md into the app (CLAUDE.md is the project's rule file).
  agentRules: false,
  devIndicators: false,
  reactStrictMode: true,
  transpilePackages: [
    '@serp/i18n', '@serp/design-tokens', '@serp/auth', '@serp/db', '@serp/module-sdk',
    '@serp/module-core', '@serp/module-geography', '@serp/module-identity', '@serp/module-content',
    '@serp/module-institutions', '@serp/module-exchange', '@serp/module-dashboard', '@serp/module-programmes',
    '@serp/module-ifc', '@serp/module-chc', '@serp/module-projects', '@serp/module-schemes', '@serp/module-market',
    '@serp/module-fieldapp', '@serp/module-field', '@serp/module-work',
    ...(isProductionBuild ? [] : ['@serp/local-stack']),
  ],
  // PGlite loads its WASM and data files at runtime; it must not be bundled.
  serverExternalPackages: ['@electric-sql/pglite'],
  turbopack: isProductionBuild
    ? { resolveAlias: { '@serp/local-stack': './src/server/local-stack-disabled.ts' } }
    : {},
  // authInterrupts: forbidden() / app/forbidden.tsx. serverActions.bodySizeLimit: the Data Exchange upload (5 MiB file +
  // form overhead); the action checks the configured limit again before parsing (DATABASE_DESIGN §9.1).
  experimental: { authInterrupts: true, serverActions: { bodySizeLimit: '6mb' } },
  async headers() {
    return [
      { source: '/:path*', headers: securityHeaders },
      // The field app may ask for the phone's location (Record a visit, only after the user ticks the consent box; owner
      // decision 28-Nov-2026, OPEN_DECISIONS #244). Same origin only, and only for the field app's pages: the staff portal
      // keeps geolocation=(). Listed after the baseline so this value wins for /f and /f/* (the last matching header wins).
      { source: '/f', headers: [{ key: 'Permissions-Policy', value: FIELD_APP_PERMISSIONS }] },
      { source: '/f/:path*', headers: [{ key: 'Permissions-Policy', value: FIELD_APP_PERMISSIONS }] },
      // The dashboard designer's live preview (DATABASE_DESIGN §14.1.5) is framed by the designer page of the portal itself:
      // same origin only, for this path only (listed after the baseline so SAMEORIGIN wins over DENY here).
      { source: '/dd-preview/:path*', headers: [{ key: 'X-Frame-Options', value: 'SAMEORIGIN' }] },
      // Field app service worker (ADR-09): never served stale, scope /f/ only, a strict CSP for the worker itself.
      {
        source: '/sw.js',
        headers: [
          { key: 'Cache-Control', value: 'no-cache, no-store, must-revalidate' },
          { key: 'Content-Type', value: 'application/javascript; charset=utf-8' },
          { key: 'Content-Security-Policy', value: "default-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self'; object-src 'none'; base-uri 'none'" },
        ],
      },
    ];
  },
};

export default withNextIntl(config);
