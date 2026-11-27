import type { MyContext } from '@serp/db';
import type { Assurance } from './provider';

/**
 * Decisions over portal.my_context(). Permissions are codes from the database for THIS session (the aal2 rule
 * is already applied there); nothing here looks at a role key or name.
 */

export type District = MyContext['districts'][number];

export function districtByCode(ctx: MyContext, code: string): District | null {
  return ctx.districts.find((d) => d.code === code) ?? null;
}

export function permissionsIn(ctx: MyContext, code: string): ReadonlySet<string> {
  return new Set(districtByCode(ctx, code)?.permissions ?? []);
}

/** Two-step verification is needed when a role requires it, or the user has a verified factor, and the session is aal1. */
export function needsTwoStep(ctx: MyContext, assurance: Assurance): boolean {
  if (assurance.current === 'aal2') return false;
  return ctx.mfa_required || assurance.verifiedFactors > 0 || assurance.next === 'aal2';
}

export type AccessDecision =
  | { kind: 'no_access' }
  | { kind: 'two_step' }
  | { kind: 'change_password' }
  | { kind: 'ok'; landing: string };

/**
 * After sign-in and on every protected request: no active assignment = no access (off-boarding, SECURITY_DESIGN
 * §3); a temporary password = /password (after the code when a factor exists); MFA pending = /mfa; otherwise the landing page (a single district goes straight to its workspace).
 */
export function accessDecision(ctx: MyContext, assurance: Assurance): AccessDecision {
  if (!ctx.user || ctx.user.status === 'suspended' || !ctx.has_active_assignment) return { kind: 'no_access' };
  if (ctx.user.must_change_password) {
    // A temporary password from an administrator: replace it before anything else. An account that already has a
    // verified factor (password reset) answers the code first, so the administrator's password alone never sets a new one.
    return assurance.current !== 'aal2' && assurance.verifiedFactors > 0 ? { kind: 'two_step' } : { kind: 'change_password' };
  }
  if (needsTwoStep(ctx, assurance)) return { kind: 'two_step' };
  return { kind: 'ok', landing: landingPath(ctx) };
}

export function landingPath(ctx: MyContext): string {
  const only = ctx.districts.length === 1 ? ctx.districts[0] : undefined;
  return only ? `/d/${only.code}` : '/';
}

/** Active assignments that apply in a district (its own and state-level ones), highest level first. */
export function assignmentsIn(ctx: MyContext, districtId: string): MyContext['assignments'] {
  return ctx.assignments
    .filter((a) => a.state === 'active' && (a.district_id === districtId || a.district_id === null))
    .sort((a, b) => b.role_level - a.role_level);
}

export type TwoStepStatus = 'on' | 'off' | 'required';

/** Status pill on /me (DESIGN_DIRECTION §5.4): Required (non-dismissible) when a role requires it. */
export function twoStepStatus(ctx: MyContext, assurance: Assurance): TwoStepStatus {
  if (ctx.mfa_required) return 'required';
  return assurance.verifiedFactors > 0 ? 'on' : 'off';
}
