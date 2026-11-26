import 'server-only';
import { cookies } from 'next/headers';
import type { CookieJar, CookieOptions } from '@serp/auth';

/**
 * next/headers cookies as a CookieJar. Server Components cannot set cookies (Next.js throws); those writes are
 * ignored there and happen in the proxy, server actions and route handlers instead (the @supabase/ssr pattern).
 */
export async function cookieJar(): Promise<CookieJar> {
  const store = await cookies();
  return {
    get: (name) => store.get(name)?.value,
    getAll: () => store.getAll().map((c) => ({ name: c.name, value: c.value })),
    set: (name: string, value: string, options?: CookieOptions) => {
      try {
        store.set(name, value, options);
      } catch {
        // read-only during Server Component rendering
      }
    },
    delete: (name) => {
      try {
        store.delete(name);
      } catch {
        // read-only during Server Component rendering
      }
    },
  };
}
