import { z } from 'zod';

/**
 * Environment validation (Zod). Public values may reach the browser; the secret key never does.
 * Supabase keys: publishable `sb_publishable_…` (or the legacy anon JWT) and secret `sb_secret_…`
 * (or the legacy service_role JWT). A secret-looking value in a public variable is rejected.
 */

function jwtRole(value: string): string | null {
  const parts = value.split('.');
  if (parts.length !== 3 || parts[1] === undefined) return null;
  try {
    const payload = JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/'))) as { role?: unknown };
    return typeof payload.role === 'string' ? payload.role : null;
  } catch {
    return null;
  }
}

export function looksLikeSecretKey(value: string): boolean {
  return value.startsWith('sb_secret_') || jwtRole(value) === 'service_role';
}

const publishableKey = z
  .string()
  .min(20, 'publishable key is too short')
  .refine((v) => !looksLikeSecretKey(v), 'a secret key must never be used as the publishable key');

export const publicEnvSchema = z.object({
  NEXT_PUBLIC_SUPABASE_URL: z.url(),
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: publishableKey,
});
export type PublicEnv = z.infer<typeof publicEnvSchema>;

export const serverEnvSchema = publicEnvSchema.extend({
  SUPABASE_SECRET_KEY: z
    .string()
    .min(20)
    .refine(looksLikeSecretKey, 'SUPABASE_SECRET_KEY must be a secret (sb_secret_…) or service_role key'),
});
export type ServerEnv = z.infer<typeof serverEnvSchema>;

export function parsePublicEnv(env: Record<string, string | undefined>): PublicEnv {
  return publicEnvSchema.parse({
    NEXT_PUBLIC_SUPABASE_URL: env.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  });
}

export function parseServerEnv(env: Record<string, string | undefined>): ServerEnv {
  return serverEnvSchema.parse({
    NEXT_PUBLIC_SUPABASE_URL: env.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
    SUPABASE_SECRET_KEY: env.SUPABASE_SECRET_KEY,
  });
}
