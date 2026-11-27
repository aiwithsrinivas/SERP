import 'server-only';
import type { SupabaseClient } from '@supabase/supabase-js';
import { PORTAL_SCHEMA } from '@serp/db';
import { classifyDbError } from '../errors';
import type { CreateAccountResult, NewAccount, SetPasswordResult, UserAdminService } from '../provider';

/**
 * Server-only user administration job on the REAL path (SECURITY_DESIGN §2.4 "Service jobs"; ADR-22). `admin` is a
 * supabase-js client created with SUPABASE_SECRET_KEY (parseServerEnv from @serp/db/server); this module must never be
 * part of a browser bundle (`server-only`, bundle-scan) and is never imported by apps/public-web.
 *
 * Every method runs only after the administrator's own session passed a portal.* function (RLS decided the request):
 *  * createAccount: auth.admin.createUser (email confirmed, temporary password) -> portal.add_user_complete (activates the
 *    profile with the forced password change, creates the assignment, re-checks the administrator, audits) -> on failure
 *    the new Auth user is deleted again (no half-created account), like the invitation job;
 *  * setTemporaryPassword: auth.admin.updateUserById after portal.reset_user_password flagged the account;
 *  * passwordChanged: portal.password_changed after the user set their own password with their own session.
 * The temporary password is passed to Supabase Auth and nowhere else: not to our database, not to a log.
 * NOT verified against a running Supabase: type-checked and unit-tested with mocks only.
 */
export function createSupabaseUserAdminService(admin: SupabaseClient): UserAdminService {
  async function createAccount(account: NewAccount): Promise<CreateAccountResult> {
    const created = await admin.auth.admin.createUser({
      email: account.email,
      password: account.temporaryPassword,
      email_confirm: true,
      user_metadata: { full_name: account.fullName },
    });
    if (created.error || !created.data.user) {
      const code = created.error?.code;
      if (code === 'email_exists' || code === 'user_already_exists') return { ok: false, reason: 'account_exists' };
      if (code === 'weak_password') return { ok: false, reason: 'weak_password' };
      return { ok: false, reason: 'unavailable' };
    }

    const userId = created.data.user.id;
    const { error } = await admin.schema(PORTAL_SCHEMA).rpc('add_user_complete', {
      p_request_id: account.requestId,
      p_user_id: userId,
      p_full_name: account.fullName,
      p_office_phone: account.officePhone,
    });
    if (error) {
      await admin.auth.admin.deleteUser(userId); // compensate: no half-created account
      const kind = classifyDbError(error.code, error.message);
      if (kind === 'forbidden') return { ok: false, reason: 'not_authorised' };
      if (kind === 'expired') return { ok: false, reason: 'expired' };
      if (kind === 'invalid' || kind === 'not_found' || kind === 'conflict') return { ok: false, reason: 'invalid' };
      return { ok: false, reason: 'unavailable' };
    }
    return { ok: true, userId };
  }

  async function setTemporaryPassword(userId: string, temporaryPassword: string): Promise<SetPasswordResult> {
    const { error } = await admin.auth.admin.updateUserById(userId, { password: temporaryPassword });
    if (!error) return { ok: true };
    if (error.code === 'user_not_found' || error.status === 404) return { ok: false, reason: 'not_found' };
    if (error.code === 'weak_password') return { ok: false, reason: 'weak_password' };
    return { ok: false, reason: 'unavailable' };
  }

  async function passwordChanged(userId: string): Promise<void> {
    const { error } = await admin.schema(PORTAL_SCHEMA).rpc('password_changed', { p_user_id: userId });
    if (error) throw new Error('the password change could not be recorded');
  }

  return { createAccount, setTemporaryPassword, passwordChanged };
}
