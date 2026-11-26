/**
 * The local stand-in must be impossible to use outside local development (ADR-22). It refuses to start when
 * any sign of a hosted or production environment is present. Kept free of other imports so it can be tested
 * and called first.
 */

/** Unique marker: `pnpm bundle-scan` fails if it appears anywhere in the portal's production build output. */
export const LOCAL_STAND_IN_MARKER = 'SERP_LOCAL_STAND_IN_7f3a9c';

export class LocalStandInRefused extends Error {
  constructor(public readonly reasons: string[]) {
    super(`The SERP local stand-in refuses to start: ${reasons.join('; ')}. It is for local development only (ADR-22).`);
    this.name = 'LocalStandInRefused';
  }
}

const HOSTED_ENVIRONMENTS = new Set(['staging', 'stage', 'production', 'prod', 'preview']);

export function localStandInRefusals(env: Readonly<Record<string, string | undefined>>): string[] {
  const reasons: string[] = [];
  if (env.VERCEL) reasons.push('VERCEL is set');
  if (env.VERCEL_ENV) reasons.push(`VERCEL_ENV is set (${env.VERCEL_ENV})`);
  const serpEnv = (env.SERP_ENV ?? '').trim().toLowerCase();
  if (HOSTED_ENVIRONMENTS.has(serpEnv)) reasons.push(`SERP_ENV is ${serpEnv}`);
  if (env.NODE_ENV === 'production') reasons.push('NODE_ENV is production');
  if (env.SERP_AUTH_MODE !== 'local') reasons.push('SERP_AUTH_MODE is not "local" (explicit opt-in required)');
  return reasons;
}

export function assertLocalStandInAllowed(env: Readonly<Record<string, string | undefined>> = process.env): void {
  const reasons = localStandInRefusals(env);
  if (reasons.length > 0) throw new LocalStandInRefused(reasons);
}

export function banner(dataDir: string): string {
  const line = '='.repeat(78);
  return [
    line,
    ' SERP LOCAL STAND-IN: DEVELOPMENT ONLY (ADR-22)',
    ' Database : PGlite in this process (same migrations + seeds), files in:',
    `            ${dataDir}`,
    ' Auth     : local stand-in for Supabase Auth (NOT Supabase). Demo users and passwords:',
    `            ${dataDir}${dataDir.includes('\\') ? '\\' : '/'}demo-credentials.json`,
    ' Refuses to start on Vercel, staging or production. Never point it at real data.',
    ` (${LOCAL_STAND_IN_MARKER})`,
    line,
  ].join('\n');
}
