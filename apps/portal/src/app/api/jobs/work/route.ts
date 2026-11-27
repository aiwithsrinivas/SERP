import { NextResponse, type NextRequest } from 'next/server';
import { RpcError } from '@serp/db';
import { bearerMatches, jobsSecret, runWorkJob } from '@/server/jobs';

/**
 * POST /api/jobs/work: runs the task job (work.run_due: template tasks, milestone tasks, reminders, escalations) for today
 * (IST). For a scheduler only (Vercel cron or another trusted caller) with `Authorization: Bearer <SERP_JOBS_SECRET>`; no
 * user session is involved and nothing is read from the body. Without a configured secret the route answers 503 (switched
 * off), a wrong secret 401. The job is idempotent per day, so a retried or doubled call writes nothing new. No hosted
 * schedule is set up (OPEN_DECISIONS #225).
 */
export const dynamic = 'force-dynamic';

export async function POST(request: NextRequest) {
  const headers = { 'Cache-Control': 'no-store' };
  const secret = jobsSecret();
  if (!secret) return NextResponse.json({ error: 'disabled' }, { status: 503, headers });
  if (!bearerMatches(request.headers.get('authorization'), secret)) {
    return NextResponse.json({ error: 'unauthorized' }, { status: 401, headers });
  }
  try {
    return NextResponse.json({ ok: true, result: await runWorkJob(new Date()) }, { headers });
  } catch (error) {
    // Never the SQL text (GOVERNMENT_COMPLIANCE §3); the code is enough for the operator.
    return NextResponse.json({ ok: false, code: error instanceof RpcError ? error.code : 'unavailable' }, { status: 500, headers });
  }
}

export function GET() {
  return NextResponse.json({ error: 'method' }, { status: 405, headers: { Allow: 'POST', 'Cache-Control': 'no-store' } });
}
