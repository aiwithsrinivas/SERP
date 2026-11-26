import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';
import { ACTIVITY_COOKIE, hasSessionCookie, idleDecision, signActivity, verifyActivity } from '@serp/auth';

/**
 * Runs before every portal request (Node.js runtime):
 *  1. REAL path: refreshes the Supabase Auth session cookies (@supabase/ssr pattern). Not verified here.
 *  2. Idle timeout (SECURITY_DESIGN §3): a signed-in request must carry a valid, fresh activity cookie;
 *     otherwise the session is ended (/session/end). A valid one is refreshed with the current time.
 * Authorisation is NOT decided here: pages check the district and permissions on the server, and RLS decides
 * every row.
 */

async function refreshSupabaseSession(request: NextRequest, response: NextResponse): Promise<NextResponse> {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) return response;
  let out = response;
  const supabase = createServerClient(url, key, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll: (list) => {
        for (const c of list) request.cookies.set(c.name, c.value);
        out = NextResponse.next({ request });
        for (const c of list) out.cookies.set(c.name, c.value, c.options);
      },
    },
  });
  await supabase.auth.getUser();
  return out;
}

export async function proxy(request: NextRequest): Promise<NextResponse> {
  let response = NextResponse.next({ request });
  if (process.env.SERP_AUTH_MODE !== 'local') response = await refreshSupabaseSession(request, response);

  const { pathname } = request.nextUrl;
  if (pathname.startsWith('/session/end')) return response;
  if (!hasSessionCookie(request.cookies.getAll().map((c) => c.name))) return response;

  const secret = process.env.SERP_SESSION_SECRET;
  if (!secret || secret.length < 32) return response; // misconfiguration: the page guard fails closed

  const claims = await verifyActivity(request.cookies.get(ACTIVITY_COOKIE)?.value, secret);
  const now = Date.now();
  const decision = idleDecision(claims, now);
  if (decision !== 'ok' || !claims) {
    const target = new URL('/session/end', request.url);
    target.searchParams.set('reason', decision === 'idle' ? 'idle' : 'expired');
    return NextResponse.redirect(target);
  }
  response.cookies.set(ACTIVITY_COOKIE, await signActivity({ ...claims, last: now }, secret), {
    httpOnly: true,
    sameSite: 'lax',
    secure: request.nextUrl.protocol === 'https:',
    path: '/',
  });
  return response;
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|ico|webp|woff2?)$).*)'],
};
