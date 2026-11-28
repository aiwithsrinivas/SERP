import 'server-only';
import { cookies } from 'next/headers';
import { forbidden, redirect } from 'next/navigation';
import { cache } from 'react';
import {
  accessDecision, ACTIVITY_COOKIE, districtByCode, signActivity, verifyActivity,
  type Assurance, type AuthSession, type District,
} from '@serp/auth';
import type { MyContext } from '@serp/db';
import { getBackend, type Backend } from './backend';
import { secureCookies, sessionSecret } from './config';
import { loadContext } from './data';
import { platformBlock } from './platform';

export interface PortalSession {
  be: Backend;
  session: AuthSession;
  ctx: MyContext;
  assurance: Assurance;
}

/** Session + my_context for this request (cached per request). Null when not signed in. */
export const getPortalSession = cache(async (): Promise<PortalSession | null> => {
  const be = await getBackend();
  const session = await be.auth.getSession();
  if (!session) return null;
  const [ctx, assurance] = await Promise.all([loadContext(be), be.auth.getAssurance()]);
  return { be, session, ctx, assurance };
});

/**
 * Guard for every protected page: signed in, the idle cookie belongs to this user, an active assignment
 * (off-boarding: none = signed out with "no access"), a replaced temporary password, and two-step verification when
 * required.
 */
export async function requirePortalSession(): Promise<PortalSession> {
  const s = await getPortalSession();
  if (!s) redirect('/login');
  const activity = await verifyActivity((await cookies()).get(ACTIVITY_COOKIE)?.value, sessionSecret());
  if (!activity || activity.uid !== s.session.userId) redirect('/session/end?reason=expired');
  const decision = accessDecision(s.ctx, s.assurance);
  if (decision.kind === 'no_access') redirect('/session/end?reason=no_access');
  if (decision.kind === 'two_step') redirect('/mfa');
  // A temporary password from an administrator: the change-password screen comes before anything else.
  if (decision.kind === 'change_password') redirect('/password');
  return s;
}

export interface DistrictSession extends PortalSession {
  district: District;
  permissions: ReadonlySet<string>;
}

/**
 * `/d/[district]/…`: the district must be one of the user's districts for this session, else access denied. Platform
 * Control (ADR-26) adds two refusals: a page of a module the district has disabled, and any server action while read-only
 * maintenance applies to the user (forbidden.tsx explains which).
 */
export async function requireDistrict(code: string): Promise<DistrictSession> {
  const s = await requirePortalSession();
  const district = districtByCode(s.ctx, code);
  if (!district) forbidden();
  if (await platformBlock(s.be, district.code)) forbidden();
  return { ...s, district, permissions: new Set(district.permissions) };
}

/** Starts (or refreshes) the signed idle-activity cookie with the user's effective idle limit. */
export async function startActivity(userId: string, limitMinutes: number): Promise<void> {
  const value = await signActivity({ uid: userId, last: Date.now(), limit: limitMinutes }, sessionSecret());
  (await cookies()).set(ACTIVITY_COOKIE, value, { httpOnly: true, sameSite: 'lax', secure: secureCookies(), path: '/' });
}

export async function clearActivity(): Promise<void> {
  (await cookies()).delete(ACTIVITY_COOKIE);
}
