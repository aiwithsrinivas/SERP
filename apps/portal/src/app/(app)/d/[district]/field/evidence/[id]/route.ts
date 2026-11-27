import { NextResponse, type NextRequest } from 'next/server';
import { accessDecision, districtByCode, districtCodeSchema, uuidSchema } from '@serp/auth';
import { listEvidence } from '@/server/field';
import { getPortalSession } from '@/server/session';

/**
 * GET /d/{district}/field/evidence/{id}: one evidence file (SECURITY_DESIGN §4). The row is read through
 * portal.field_evidence (RLS: the uploader or field.evidence.read over its place); the bytes come from private Storage as
 * the same user: on Supabase a 5-minute signed URL (storage policy authz.field_evidence_object), in the stand-in the
 * local file store applying the same rule. Not signed in, no access, another district or not visible = 404 (nothing
 * tells whether the file exists). Never cached; served as an attachment-safe type with nosniff.
 */
export async function GET(_request: NextRequest, { params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const headers = { 'Cache-Control': 'private, no-store' };
  if (!districtCodeSchema.safeParse(district).success || !uuidSchema.safeParse(id).success) {
    return NextResponse.json({ error: 'invalid' }, { status: 400, headers });
  }
  const s = await getPortalSession();
  if (!s || accessDecision(s.ctx, s.assurance).kind !== 'ok' || !districtByCode(s.ctx, district)) {
    return NextResponse.json({ error: 'not_found' }, { status: 404, headers });
  }
  const row = (await listEvidence(s.be, district, null, null, id))[0];
  if (!row || row.stored_at === null) return NextResponse.json({ error: 'not_found' }, { status: 404, headers });
  const file = await s.be.files.open(row.storage_bucket, row.storage_path);
  if (!file) return NextResponse.json({ error: 'not_found' }, { status: 404, headers });
  if (file.kind === 'redirect') return NextResponse.redirect(file.url, { status: 302, headers });
  return new NextResponse(Buffer.from(file.bytes), {
    status: 200,
    headers: {
      ...headers, 'Content-Type': row.mime_type, 'Content-Length': String(file.bytes.length), 'X-Content-Type-Options': 'nosniff',
      'Content-Disposition': `inline; filename="evidence-${row.id}.${row.storage_path.split('.').pop()}"`,
    },
  });
}
