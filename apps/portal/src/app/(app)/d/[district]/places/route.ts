import { NextResponse, type NextRequest } from 'next/server';
import { getLocale } from 'next-intl/server';
import { accessDecision, districtByCode, districtCodeSchema, uuidSchema } from '@serp/auth';
import { localName } from '@/lib/names';
import { districtGeo } from '@/server/data';
import { getPortalSession } from '@/server/session';

/**
 * GET /d/{district}/places?mandal={id}: the LGD villages of one mandal, for the CHC / IFC place pickers. A plain GET (not
 * a server action) so a slow lookup never queues behind or in front of a form save. Reads through portal.district_geo
 * (security invoker, geo RLS): the caller gets only villages their scope reaches. Not signed in, no access or another
 * district = 403; nothing is cached.
 */
export async function GET(request: NextRequest, { params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const mandal = request.nextUrl.searchParams.get('mandal') ?? '';
  const headers = { 'Cache-Control': 'no-store' };
  if (!districtCodeSchema.safeParse(district).success || !uuidSchema.safeParse(mandal).success) {
    return NextResponse.json({ error: 'invalid' }, { status: 400, headers });
  }
  const s = await getPortalSession();
  if (!s || accessDecision(s.ctx, s.assurance).kind !== 'ok' || !districtByCode(s.ctx, district)) {
    return NextResponse.json({ error: 'forbidden' }, { status: 403, headers });
  }
  const [locale, rows] = await Promise.all([getLocale(), districtGeo(s.be, district, mandal)]);
  return NextResponse.json(
    rows.filter((r) => r.level === 'village').map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te) })),
    { headers },
  );
}
