import { NextResponse, type NextRequest } from 'next/server';
import { accessDecision, districtByCode, districtCodeSchema } from '@serp/auth';
import { RpcError } from '@serp/db';
import { checkBodySchema } from '@/lib/form-builder-forms';
import { permissionOf } from '@/lib/nav';
import { portalOrigin } from '@/server/config';
import { checkForm } from '@/server/form-builder';
import { getPortalSession } from '@/server/session';

/**
 * POST /d/{district}/forms/check: the builder's "Check with the database". Sends the draft definition and the test
 * answers to portal.form_check, which returns the definition problem, the Telugu gaps and exactly the answer errors the
 * submission guard would raise (config.form_answer_errors). Stores nothing. A route handler, not a server action, so a
 * check never queues behind a save. Same origin only (CSRF), JSON body up to 300 KB; not signed in, no access or no
 * Forms permission in this district = 403.
 */
export const dynamic = 'force-dynamic';

const MAX_BODY = 300 * 1024;
const json = (body: unknown, status = 200) => NextResponse.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

export async function POST(request: NextRequest, { params }: { params: Promise<{ district: string }> }): Promise<NextResponse> {
  const { district } = await params;
  const origin = request.headers.get('origin');
  if (origin !== portalOrigin() && request.headers.get('sec-fetch-site') !== 'same-origin') return json({ error: 'forbidden' }, 403);
  if (!districtCodeSchema.safeParse(district).success) return json({ error: 'bad_request' }, 400);
  if (!(request.headers.get('content-type') ?? '').startsWith('application/json')) return json({ error: 'bad_request' }, 415);
  const text = await request.text();
  if (text.length > MAX_BODY) return json({ error: 'bad_request' }, 413);
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const body = checkBodySchema.safeParse(raw);
  if (!body.success) return json({ error: 'bad_request' }, 400);

  const s = await getPortalSession();
  const d = s ? districtByCode(s.ctx, district) : null;
  if (!s || accessDecision(s.ctx, s.assurance).kind !== 'ok' || !d || !d.permissions.includes(permissionOf('field.forms'))) {
    return json({ error: 'forbidden' }, 403);
  }
  try {
    return json(await checkForm(s.be, district, body.data.definition, body.data.answers, body.data.complete));
  } catch (error) {
    return json({ error: error instanceof RpcError && error.code === '42501' ? 'forbidden' : 'unavailable' }, error instanceof RpcError && error.code === '42501' ? 403 : 500);
  }
}
