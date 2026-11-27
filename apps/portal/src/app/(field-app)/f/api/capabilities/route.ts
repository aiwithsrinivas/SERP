import { NextResponse, type NextRequest } from 'next/server';
import { fieldApiSession, fieldCapabilities } from '@/server/fieldapp';

/**
 * GET /f/api/capabilities?district=<code>: what the field app may offer right now (feature detection, never guessed on the
 * phone): whose outbox may be sent (user id), which outbox kinds are wired and permitted, optional modules present (tasks)
 * and the district's stale-sync threshold. 401 when signed out (the phone keeps its outbox and asks to sign in).
 */
export const dynamic = 'force-dynamic';

export async function GET(request: NextRequest): Promise<NextResponse> {
  const district = request.nextUrl.searchParams.get('district');
  const auth = await fieldApiSession(district && /^[a-z0-9][a-z0-9-]{0,39}$/.test(district) ? district : null);
  if (!auth.ok) return NextResponse.json({ error: auth.error }, { status: auth.status, headers: { 'Cache-Control': 'no-store' } });
  const caps = await fieldCapabilities(auth.s.be, auth.s.district.code, auth.s.permissions);
  return NextResponse.json({ ...caps, serverTime: new Date().toISOString() }, { headers: { 'Cache-Control': 'no-store' } });
}
