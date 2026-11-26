import { NextResponse, type NextRequest } from 'next/server';
import { getLocale } from 'next-intl/server';
import { accessDecision, districtByCode, districtCodeSchema } from '@serp/auth';
import { LINK_ROLE_PATTERN, typeShort } from '@serp/db/institutions';
import { linkOptionLabel } from '@/lib/agri-view';
import { instTypes, linkOptions } from '@/server/institutions';
import { getPortalSession } from '@/server/session';

/**
 * GET /d/{district}/institution-options?role={link role}&q={search}: institutions that may be linked in a role (the CHC
 * manager, a cluster's FPO), for the record pickers. Which types qualify is configuration (inst.institution_types.link_roles).
 * A plain GET (not a server action) so a lookup never queues behind or in front of a form save, like /places. Reads through
 * portal.inst_link_options (security invoker, institutions RLS): the caller gets only records their scope reads. Not signed
 * in, no access or another district = 403; nothing is cached. At most 50 results; the search is a plain substring.
 */
export async function GET(request: NextRequest, { params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const role = request.nextUrl.searchParams.get('role') ?? '';
  const q = (request.nextUrl.searchParams.get('q') ?? '').trim().slice(0, 100);
  const headers = { 'Cache-Control': 'no-store' };
  if (!districtCodeSchema.safeParse(district).success || !LINK_ROLE_PATTERN.test(role)) {
    return NextResponse.json({ error: 'invalid' }, { status: 400, headers });
  }
  const s = await getPortalSession();
  if (!s || accessDecision(s.ctx, s.assurance).kind !== 'ok' || !districtByCode(s.ctx, district)) {
    return NextResponse.json({ error: 'forbidden' }, { status: 403, headers });
  }
  const [locale, types, rows] = await Promise.all([getLocale(), instTypes(s.be), linkOptions(s.be, district, role, q || null)]);
  const shorts = new Map(types.map((t) => [t.code, typeShort(t, locale)]));
  return NextResponse.json(
    rows.map((r) => ({ id: r.id, type: r.type_code, label: linkOptionLabel(locale, shorts.get(r.type_code) ?? r.type_code, r) })),
    { headers },
  );
}
