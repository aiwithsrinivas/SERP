import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';
import { ACTIVITY_COOKIE, hasSessionCookie, idleDecision, signActivity, verifyActivity } from '@serp/auth';
import { PATH_HEADER } from '@/lib/platform-view';

/**
 * Runs before every portal request (Node.js runtime):
 *  1. REAL path: refreshes the Supabase Auth session cookies (@supabase/ssr pattern). Not verified here.
 *  2. Idle timeout (SECURITY_DESIGN §3): a signed-in request must carry a valid, fresh activity cookie;
 *     otherwise the session is ended (/session/end). A valid one is refreshed with the current time.
 *  3. Forwards the requested path to the page guard (PATH_HEADER) so a disabled module's pages can be refused (ADR-26).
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
  // The page guard reads the requested path (module route notice, ADR-26). Always overwritten here, never taken from the client.
  request.headers.set(PATH_HEADER, request.nextUrl.pathname);
  let response = NextResponse.next({ request });
  if (process.env.SERP_AUTH_MODE !== 'local') response = await refreshSupabaseSession(request, response);

  const { pathname } = request.nextUrl;
  if (pathname.startsWith('/session/end')) return response;
  // Field app pages without data (the offline page and the manifest are cached by the service worker; ADR-09).
  if (pathname === '/f/offline' || pathname === '/f/manifest.webmanifest') return response;
  if (!hasSessionCookie(request.cookies.getAll().map((c) => c.name))) return response;

  const secret = process.env.SERP_SESSION_SECRET;
  if (!secret || secret.length < 32) return response; // misconfiguration: the page guard fails closed

  const claims = await verifyActivity(request.cookies.get(ACTIVITY_COOKIE)?.value, secret);
  const now = Date.now();
  const decision = idleDecision(claims, now);
  if (decision !== 'ok' || !claims) {
    // Field app API: answer JSON so the phone keeps its outbox and asks the user to sign in (no redirect to HTML).
    if (pathname.startsWith('/f/api/')) return NextResponse.json({ error: 'signed_out' }, { status: 401, headers: { 'Cache-Control': 'no-store' } });
    const target = new URL('/session/end', request.url);
    target.searchParams.set('reason', decision === 'idle' ? 'idle' : 'expired');
    return NextResponse.redirect(target);
  }
  // Automatic field app retries and page warm-ups (header x-fa-background: 1) do not count as user activity, so a phone
  // left open never keeps an idle session alive (SECURITY_DESIGN §3).
  if (request.headers.get('x-fa-background') === '1') return response;
  response.cookies.set(ACTIVITY_COOKIE, await signActivity({ ...claims, last: now }, secret), {
    httpOnly: true,
    sameSite: 'lax',
    secure: request.nextUrl.protocol === 'https:',
    path: '/',
  });
  return response;
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico|sw\\.js$|.*\\.(?:svg|png|jpg|jpeg|ico|webp|woff2?)$).*)'],
};
