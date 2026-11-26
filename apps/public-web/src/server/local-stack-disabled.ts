/**
 * Production builds alias `@serp/local-stack` to this stub (apps/public-web/next.config.ts), so the local stand-in
 * (PGlite, demo data) can never be part of a deployable public site (ADR-22, ADR-24). `pnpm bundle-scan` checks it.
 */
function disabled(): never {
  throw new Error('The local stand-in is not part of production builds (ADR-22). Configure the publishable key instead.');
}

export const getLocalStack = disabled;
export const assertLocalStandInAllowed = disabled;
