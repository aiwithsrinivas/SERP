import { cookies } from 'next/headers';
import { NextResponse, type NextRequest } from 'next/server';
import { accessDecision, ACTIVITY_COOKIE, idleDecision, isSessionCookieName, verifyActivity } from '@serp/auth';
import { z } from 'zod';
import { getBackend } from '@/server/backend';
import { portalOrigin, sessionSecret } from '@/server/config';
import { loadContext } from '@/server/data';

/**
 * Forced sign-out (idle timeout, missing activity cookie, off-boarding). A GET so pages and the proxy can
 * redirect here, but it signs out only when the reason is actually true for this request, so a link to this
 * URL cannot sign out a user who is active and has access (no logout CSRF).
 */
const reasonSchema = z.enum(['idle', 'expired', 'no_access']).catch('expired');

export async function GET(request: NextRequest): Promise<NextResponse> {
  const reason = reasonSchema.parse(request.nextUrl.searchParams.get('reason'));
  const be = await getBackend();
  const session = await be.auth.getSession();
  const home = new URL('/', portalOrigin());

  if (session) {
    const claims = await verifyActivity((await cookies()).get(ACTIVITY_COOKIE)?.value, sessionSecret());
    const idle = idleDecision(claims, Date.now(), session.userId) !== 'ok';
    if (reason === 'no_access') {
      const ctx = await loadContext(be);
      if (accessDecision(ctx, await be.auth.getAssurance()).kind !== 'no_access' && !idle) return NextResponse.redirect(home);
    } else if (!idle) {
      return NextResponse.redirect(home);
    }
    await be.auth.signOut();
  }
  // Always clear the session cookies too, even when they no longer match a session (e.g. a stale cookie after the
  // session or the local database was reset). Otherwise the proxy still sees a session cookie without a valid
  // activity cookie and sends the browser back here: an endless redirect loop.
  const jar = await cookies();
  const response = NextResponse.redirect(new URL(`/login?notice=${reason}`, portalOrigin()));
  for (const name of [ACTIVITY_COOKIE, ...jar.getAll().map((c) => c.name).filter(isSessionCookieName)]) {
    jar.delete(name);
    response.cookies.delete(name);
  }
  return response;
}
