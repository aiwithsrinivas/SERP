import 'server-only';
import { createServerClient } from '@supabase/ssr';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import type { CookieJar } from '@serp/auth';
import { parsePublicEnv } from '@serp/db';
import { parseServerEnv } from '@serp/db/server';

/**
 * REAL path clients (ADR-22). NOT verified against a running Supabase on this machine.
 *  - userClient: @supabase/ssr cookie session with the publishable key; every query runs as the user (RLS).
 *  - adminClient: secret key, ONLY for the server-only invitation and user-administration jobs (SECURITY_DESIGN §2.4).
 */
export function userClient(jar: CookieJar): SupabaseClient {
  const env = parsePublicEnv(process.env);
  return createServerClient(env.NEXT_PUBLIC_SUPABASE_URL, env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, {
    cookies: {
      getAll: () => jar.getAll(),
      setAll: (list) => {
        for (const c of list) jar.set(c.name, c.value, c.options as Parameters<CookieJar['set']>[2]);
      },
    },
  });
}

export function adminClient(): SupabaseClient {
  const env = parseServerEnv(process.env);
  return createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.SUPABASE_SECRET_KEY, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
}
