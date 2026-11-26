import { describe, expect, it } from 'vitest';
import { assertLocalStandInAllowed, banner, LOCAL_STAND_IN_MARKER, LocalStandInRefused, localStandInRefusals } from '../src/guard';

const ok = { SERP_AUTH_MODE: 'local', NODE_ENV: 'development' };

describe('the local stand-in refuses to run outside local development (ADR-22)', () => {
  it('starts only with the explicit opt-in on a developer machine', () => {
    expect(localStandInRefusals(ok)).toEqual([]);
    expect(() => assertLocalStandInAllowed(ok)).not.toThrow();
  });
  it.each([
    [{ ...ok, VERCEL: '1' }, /VERCEL is set/],
    [{ ...ok, VERCEL_ENV: 'preview' }, /VERCEL_ENV/],
    [{ ...ok, VERCEL_ENV: 'production' }, /VERCEL_ENV/],
    [{ ...ok, SERP_ENV: 'staging' }, /SERP_ENV is staging/],
    [{ ...ok, SERP_ENV: 'Production' }, /SERP_ENV is production/],
    [{ ...ok, SERP_ENV: 'prod' }, /SERP_ENV is prod/],
    [{ ...ok, NODE_ENV: 'production' }, /NODE_ENV is production/],
    [{ NODE_ENV: 'development' }, /explicit opt-in/],
    [{ ...ok, SERP_AUTH_MODE: 'supabase' }, /explicit opt-in/],
  ])('refuses %o', (env, reason) => {
    expect(() => assertLocalStandInAllowed(env)).toThrow(LocalStandInRefused);
    expect(() => assertLocalStandInAllowed(env)).toThrow(reason);
  });
  it('lists every reason at once', () => {
    expect(localStandInRefusals({ VERCEL: '1', VERCEL_ENV: 'production', SERP_ENV: 'production', NODE_ENV: 'production' })).toHaveLength(5);
  });
  it('prints a clear banner with the marker the bundle scan looks for', () => {
    const text = banner('/tmp/x');
    expect(text).toContain('DEVELOPMENT ONLY');
    expect(text).toContain('NOT Supabase');
    expect(text).toContain(LOCAL_STAND_IN_MARKER);
  });
});
