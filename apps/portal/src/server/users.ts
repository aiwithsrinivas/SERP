import 'server-only';
import { classifyDbError, generateTemporaryPassword, type AddUserForm, type CreateAccountResult, type SetPasswordResult } from '@serp/auth';
import { districtUserSchema, RpcError, userControlSchema, type DistrictUser, type UserControl, type UserStatus } from '@serp/db';
import { z } from 'zod';
import type { Backend } from './backend';

/**
 * Admin "Add user", password reset and deactivation (ROLE_PERMISSION_MATRIX §1.3; SECURITY_DESIGN §3). Every flow starts
 * with a portal.* function called as the administrator, so the database decides (RLS); only then does the server-only
 * user-administration job touch the identity provider. A temporary password exists only in memory here: it is handed to
 * the job and returned once to the administrator's screen. Nothing in this module logs; errors are reduced to i18n kinds.
 */

export type UserAdminBackend = Pick<Backend, 'rpc' | 'userAdmin'>;

export type AddUserError =
  | 'forbidden' | 'conflict' | 'invalid' | 'expired' | 'not_found' | 'unavailable'
  | 'account_exists' | 'not_authorised' | 'weak_password';

export type AddUserOutcome =
  | { ok: true; userId: string; email: string; fullName: string; temporaryPassword: string }
  | { ok: false; error: AddUserError };

const dbKind = (error: unknown) => (error instanceof RpcError ? classifyDbError(error.code, error.message) : 'unavailable');

/**
 * 1. portal.add_user_begin as the administrator (invitation RLS: iam.user.invite over the scope, delegated user.manage,
 *    grantable role); 2. a strong random temporary password; 3. the server-only job creates the account and completes the
 *    request (it deletes the account again if completion fails); 4. on failure the request is withdrawn.
 */
export async function addUser(be: UserAdminBackend, input: AddUserForm, generate: () => string = generateTemporaryPassword): Promise<AddUserOutcome> {
  let requestId: string;
  try {
    requestId = z.uuid().parse(await be.rpc('add_user_begin', {
      p_district_code: input.district, p_email: input.email, p_full_name: input.fullName,
      p_role_id: input.roleId, p_scope_geo_unit_id: input.scopeGeoUnitId,
    }));
  } catch (error) {
    return { ok: false, error: dbKind(error) };
  }

  const temporaryPassword = generate();
  let result: CreateAccountResult;
  try {
    const svc = await be.userAdmin();
    result = await svc.createAccount({
      requestId, email: input.email, fullName: input.fullName, officePhone: input.officePhone, temporaryPassword,
    });
  } catch {
    result = { ok: false, reason: 'unavailable' };
  }
  if (!result.ok) {
    try {
      await be.rpc('revoke_invitation', { p_invitation_id: requestId });
    } catch {
      // the request stays pending but invisible; a new request for the same email replaces it
    }
    return { ok: false, error: result.reason };
  }
  return { ok: true, userId: result.userId, email: input.email, fullName: input.fullName, temporaryPassword };
}

export type ResetOutcome = { ok: true; temporaryPassword: string } | { ok: false; error: AddUserError };

/**
 * 1. portal.reset_user_password as the administrator (authz.can_update_profile; flags the forced change, audits);
 * 2. the job sets a new temporary password. If step 2 fails the flag stays on: the person must choose a new password at
 *    the next sign-in (fail safe), and the administrator is told to try again.
 */
export async function resetUserPassword(
  be: UserAdminBackend, district: string, userId: string, generate: () => string = generateTemporaryPassword,
): Promise<ResetOutcome> {
  try {
    await be.rpc('reset_user_password', { p_district_code: district, p_user_id: userId });
  } catch (error) {
    return { ok: false, error: dbKind(error) };
  }
  const temporaryPassword = generate();
  let result: SetPasswordResult;
  try {
    result = await (await be.userAdmin()).setTemporaryPassword(userId, temporaryPassword);
  } catch {
    result = { ok: false, reason: 'unavailable' };
  }
  if (!result.ok) return { ok: false, error: result.reason };
  return { ok: true, temporaryPassword };
}

export type StatusOutcome = { ok: true; changed: boolean } | { ok: false; error: AddUserError };

export async function setUserStatus(be: UserAdminBackend, district: string, userId: string, status: UserStatus): Promise<StatusOutcome> {
  try {
    const changed = await be.rpc('set_user_status', { p_district_code: district, p_user_id: userId, p_status: status });
    return { ok: true, changed: changed === true };
  } catch (error) {
    return { ok: false, error: dbKind(error) };
  }
}

export async function districtUser(be: Pick<Backend, 'rpc'>, district: string, userId: string): Promise<DistrictUser | null> {
  const rows = districtUserSchema.array().parse(await be.rpc('district_user', { p_district_code: district, p_user_id: userId }));
  return rows[0] ?? null;
}

export async function districtUserControls(be: Pick<Backend, 'rpc'>, district: string): Promise<Map<string, UserControl>> {
  const rows = userControlSchema.array().parse(await be.rpc('district_user_controls', { p_district_code: district }));
  return new Map(rows.map((r) => [r.user_id, r]));
}
