import 'server-only';
import { timingSafeEqual } from 'node:crypto';
import { PORTAL_SCHEMA, RpcError } from '@serp/db';
import { getLocalStack } from '@serp/local-stack';
import { authMode } from './config';
import { adminClient } from './supabase';

/**
 * Server-only job runner (SECURITY_DESIGN §2.4: the secret key is used by server jobs, never by request handlers acting for
 * a user). The task job (work.run_due, DATABASE_DESIGN §8.1.1) runs as the service role: on Supabase with the secret key,
 * in the local stand-in as service_role in PGlite (ADR-22). Not scheduled anywhere yet (OPEN_DECISIONS #225).
 */

/**
 * The shared secret of the job route (SERP_JOBS_SECRET, or CRON_SECRET, the name Vercel cron sends as a bearer token; 32+
 * characters); null = the route is switched off.
 */
export function jobsSecret(): string | null {
  const value = process.env.SERP_JOBS_SECRET || process.env.CRON_SECRET;
  return value && value.length >= 32 ? value : null;
}

/** Constant-time comparison of the `Authorization: Bearer <secret>` header with the configured secret. */
export function bearerMatches(header: string | null, secret: string): boolean {
  const given = /^Bearer (.+)$/.exec(header ?? '')?.[1] ?? '';
  const a = Buffer.from(given);
  const b = Buffer.from(secret);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Runs the task job for the IST day of `now` and returns its counts. */
export async function runWorkJob(now: Date): Promise<unknown> {
  const args = { p_now: now.toISOString() };
  if (authMode() === 'local') return (await getLocalStack()).serviceRpc('work_run_due', args);
  const { data, error } = await adminClient().schema(PORTAL_SCHEMA).rpc('work_run_due', args);
  if (error) throw new RpcError(error.code ?? 'XX000', error.message);
  return data;
}
