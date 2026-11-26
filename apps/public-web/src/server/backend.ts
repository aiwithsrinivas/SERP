import 'server-only';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import {
  assertPublicSiteRpcArgs, PUBLIC_SITE_SCHEMA, readPublicSiteEnv, RpcError, type PublicSiteRpcArgs, type PublicSiteRpcName,
} from '@serp/db';
import { getLocalStack } from '@serp/local-stack';

/**
 * The public site's only data transport (ADR-24). Both modes call the same `public_site.*` SQL functions as role anon:
 *   supabase (default)    supabase-js with the PUBLISHABLE key, no session (persistSession false): production.
 *   local                 the local stand-in (PGlite, role anon): `pnpm dev:public:local` and e2e only. Production
 *                         builds alias @serp/local-stack to a stub that throws (next.config.ts; checked by bundle-scan).
 * This app never holds a secret key (ESLint import ban + bundle-scan).
 */
export class BackendNotConfigured extends Error {
  constructor() {
    super('public site: NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY are not configured');
    this.name = 'BackendNotConfigured';
  }
}

let client: SupabaseClient | null = null;

export function isBackendConfigured(): boolean {
  const env = readPublicSiteEnv();
  return env.mode === 'local' || env.supabase !== null;
}

/** Origin of public Storage objects (published media), or null when there is none (local stand-in). */
export function storageOrigin(): string | null {
  const env = readPublicSiteEnv();
  return env.mode === 'supabase' ? (env.supabase?.NEXT_PUBLIC_SUPABASE_URL ?? null) : null;
}

export async function callPublicSite<N extends PublicSiteRpcName>(name: N, args: PublicSiteRpcArgs<N>): Promise<unknown> {
  assertPublicSiteRpcArgs(name, args as Record<string, unknown>);
  const env = readPublicSiteEnv();
  if (env.mode === 'local') {
    const stack = await getLocalStack();
    return stack.publicRpc(name, args);
  }
  if (!env.supabase) throw new BackendNotConfigured();
  client ??= createClient(env.supabase.NEXT_PUBLIC_SUPABASE_URL, env.supabase.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  const { data, error } = await client.schema(PUBLIC_SITE_SCHEMA).rpc(name, args);
  if (error) throw new RpcError(error.code ?? 'XX000', error.message);
  return data;
}
