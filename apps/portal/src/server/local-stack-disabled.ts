/**
 * Production builds alias `@serp/local-stack` to this stub (apps/portal/next.config.ts), so the local stand-in
 * (PGlite, local auth, demo users) can never be part of a deployable build (ADR-22).
 */
function disabled(): never {
  throw new Error('The local stand-in is not part of production builds (ADR-22). Set SERP_AUTH_MODE=supabase.');
}

export const getLocalStack = disabled;
export const readOutbox = disabled;
export const assertLocalStandInAllowed = disabled;
