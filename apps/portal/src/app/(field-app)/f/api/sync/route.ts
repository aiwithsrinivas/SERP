import { NextResponse, type NextRequest } from 'next/server';
import { z } from 'zod';
import { BATCH_SIZE } from '@/lib/fieldapp/outbox';
import { applyItem, fieldApiSession, fieldCapabilities, logStatus, logSync, type ItemResult } from '@/server/fieldapp';
import { portalOrigin } from '@/server/config';

/**
 * POST /f/api/sync: the field app's outbox replay (MOBILE_ARCHITECTURE §3, §6.2). Same origin, the user's own session
 * (no new auth). Each item goes, in the order the phone saved it, to the portal.* function its kind is registered with
 * (lib/fieldapp/registry.ts), which is idempotent on the item's client_uuid: a replay returns the existing row
 * ("duplicate"), never a second one. A refusal comes back with the server's message so the phone keeps the item as
 * "needs attention"; a temporary failure comes back as "retry". Every item and the run are written to field.sync_log.
 * Not a server action, so the origin is checked here (CSRF); the body must be JSON.
 */
export const dynamic = 'force-dynamic';

const MAX_BODY = 256 * 1024;

const bodySchema = z.object({
  district: z.string().regex(/^[a-z0-9][a-z0-9-]{0,39}$/),
  deviceId: z.string().uuid(),
  appVersion: z.string().regex(/^[0-9A-Za-z.+-]{1,40}$/),
  pending: z.number().int().min(0).max(1_000_000),
  attention: z.number().int().min(0).max(1_000_000),
  items: z.array(z.object({
    clientUuid: z.string().uuid(),
    kind: z.string().max(40),
    payload: z.record(z.string(), z.unknown()),
    createdAt: z.string().max(40),
    attempts: z.number().int().min(0).max(10_000),
  })).max(BATCH_SIZE),
});

const json = (body: unknown, status = 200) => NextResponse.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

export async function POST(request: NextRequest): Promise<NextResponse> {
  const origin = request.headers.get('origin');
  if (origin !== portalOrigin() && request.headers.get('sec-fetch-site') !== 'same-origin') return json({ error: 'forbidden' }, 403);
  if (!(request.headers.get('content-type') ?? '').startsWith('application/json')) return json({ error: 'bad_request' }, 415);
  const text = await request.text();
  if (text.length > MAX_BODY) return json({ error: 'bad_request' }, 413);
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const body = bodySchema.safeParse(raw);
  if (!body.success) return json({ error: 'bad_request' }, 400);
  const b = body.data;

  const auth = await fieldApiSession(b.district);
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  const s = auth.s;
  const caps = await fieldCapabilities(s.be, b.district, s.permissions);
  if (!caps.canUse) return json({ error: 'forbidden' }, 403);

  const results: ItemResult[] = [];
  for (const item of b.items) results.push(await applyItem(s, caps, item));

  const done = results.filter((r) => r.outcome === 'applied' || r.outcome === 'duplicate').length;
  const entries: Record<string, unknown>[] = results.map((r, i) => ({
    kind: b.items[i]!.kind.replace(/[^a-z0-9_]/g, '').slice(0, 40) || 'unknown', client_uuid: r.clientUuid, status: logStatus(r.outcome),
    message: r.message, result_ref: r.ref, queued_at: b.items[i]!.createdAt, attempts: b.items[i]!.attempts,
  }));
  entries.push({
    kind: 'sync_run', status: 'applied',
    details: {
      pushed: done, failed: results.length - done,
      pending: b.pending + results.filter((r) => r.outcome === 'retry').length,
      attention: b.attention + results.filter((r) => r.outcome === 'conflict' || r.outcome === 'rejected').length,
    },
  });
  try {
    await logSync(s.be, b.district, b.deviceId, b.appVersion, entries);
  } catch {
    // The items themselves were applied (or refused) already; a missing log row must not make the phone resend.
    console.error('[fieldapp] sync log write failed');
  }
  return json({ results, serverTime: new Date().toISOString() });
}
