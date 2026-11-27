import { NextResponse, type NextRequest } from 'next/server';
import { getLocale } from 'next-intl/server';
import { accessDecision, districtByCode, districtCodeSchema } from '@serp/auth';
import { localName } from '@/lib/names';
import { subjectOptions } from '@/server/field';
import { getPortalSession } from '@/server/session';

const TYPES = new Set(['ifc_cluster', 'chc_centre', 'project_unit']);

/**
 * GET /d/{district}/field/subject-options?type={ifc_cluster|chc_centre|project_unit}&q={search}: subjects a visit or report
 * may name, for the pickers (institutions use /institution-options with role field_subject). A plain GET (not a server
 * action) so a lookup never queues with a save, like /places. Reads through portal.field_subject_options (security
 * invoker, RLS): only records the caller reads. Not signed in, no access or another district = 403; nothing is cached.
 */
export async function GET(request: NextRequest, { params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const type = request.nextUrl.searchParams.get('type') ?? '';
  const q = (request.nextUrl.searchParams.get('q') ?? '').trim().slice(0, 100);
  const headers = { 'Cache-Control': 'no-store' };
  if (!districtCodeSchema.safeParse(district).success || !TYPES.has(type)) return NextResponse.json({ error: 'invalid' }, { status: 400, headers });
  const s = await getPortalSession();
  if (!s || accessDecision(s.ctx, s.assurance).kind !== 'ok' || !districtByCode(s.ctx, district)) {
    return NextResponse.json({ error: 'forbidden' }, { status: 403, headers });
  }
  const [locale, rows] = await Promise.all([getLocale(), subjectOptions(s.be, district, type, q || null)]);
  return NextResponse.json(rows.map((r) => {
    const place = r.place_name_en ? localName(locale, r.place_name_en, r.place_name_te) : null;
    return { id: r.id, label: place ? `${localName(locale, r.name_en, r.name_te)} · ${place}` : localName(locale, r.name_en, r.name_te) };
  }), { headers });
}
