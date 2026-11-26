import { describe, expect, it } from 'vitest';
import { looksLikeSecretKey, parsePublicEnv, parseServerEnv } from '../src/env';

const b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
const fakeJwt = (role: string) => `${b64({ alg: 'HS256' })}.${b64({ role, iss: 'test' })}.signature-not-checked`;
const url = 'http://127.0.0.1:54321';

describe('public env', () => {
  it('accepts a publishable key', () => {
    const env = parsePublicEnv({ NEXT_PUBLIC_SUPABASE_URL: url, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_test_0000000000' });
    expect(env.NEXT_PUBLIC_SUPABASE_URL).toBe(url);
  });
  it('accepts a legacy anon JWT', () => {
    expect(() => parsePublicEnv({ NEXT_PUBLIC_SUPABASE_URL: url, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: fakeJwt('anon') })).not.toThrow();
  });
  it('rejects a secret key in the public variable', () => {
    expect(() => parsePublicEnv({ NEXT_PUBLIC_SUPABASE_URL: url, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_test_0000000000000' })).toThrow(/secret key/);
    expect(() => parsePublicEnv({ NEXT_PUBLIC_SUPABASE_URL: url, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: fakeJwt('service_role') })).toThrow(/secret key/);
  });
  it('rejects a missing or invalid URL', () => {
    expect(() => parsePublicEnv({ NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_test_0000000000' })).toThrow();
    expect(() => parsePublicEnv({ NEXT_PUBLIC_SUPABASE_URL: 'not a url', NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_test_0000000000' })).toThrow();
  });
});

describe('server env', () => {
  it('requires a real secret key', () => {
    const base = { NEXT_PUBLIC_SUPABASE_URL: url, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_test_0000000000' };
    expect(() => parseServerEnv({ ...base, SUPABASE_SECRET_KEY: 'sb_secret_test_00000000000000' })).not.toThrow();
    expect(() => parseServerEnv({ ...base, SUPABASE_SECRET_KEY: 'sb_publishable_test_0000000000' })).toThrow();
    expect(() => parseServerEnv(base)).toThrow();
  });
  it('detects secret keys', () => {
    expect(looksLikeSecretKey('sb_secret_x')).toBe(true);
    expect(looksLikeSecretKey(fakeJwt('service_role'))).toBe(true);
    expect(looksLikeSecretKey(fakeJwt('anon'))).toBe(false);
    expect(looksLikeSecretKey('sb_publishable_x')).toBe(false);
    expect(looksLikeSecretKey('garbage.not.jwt')).toBe(false);
  });
});
