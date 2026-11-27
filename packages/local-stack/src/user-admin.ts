import { randomUUID } from 'node:crypto';
import type { PGlite } from '@electric-sql/pglite';
import {
  classifyDbError, type CreateAccountResult, type NewAccount, type SetPasswordResult, type UserAdminService,
} from '@serp/auth';
import { RpcError } from '@serp/db';
import { hashPassword } from './crypto';
import { callRpc, withClaims } from './database';

/**
 * LOCAL ONLY user administration job, the stand-in for the server-only Supabase job (auth.admin.createUser /
 * updateUserById + the same service-only portal functions). Account creation and completion share ONE transaction,
 * so a refused completion leaves no account behind. The temporary password is hashed (scrypt) and never stored or
 * logged in clear.
 */
export function createLocalUserAdminService(db: PGlite): UserAdminService {
  async function createAccount(account: NewAccount): Promise<CreateAccountResult> {
    const email = account.email.trim().toLowerCase();
    const exists = await db.query('select 1 from auth.users where lower(email) = $1', [email]);
    if (exists.rows.length > 0) return { ok: false, reason: 'account_exists' };

    const userId = randomUUID();
    const passwordHash = await hashPassword(account.temporaryPassword);
    try {
      await db.transaction(async (tx) => {
        // "Supabase Auth" part: the account (email confirmed) and its temporary password.
        await tx.query(
          `insert into auth.users (id, email, aud, role, email_confirmed_at, raw_user_meta_data)
           values ($1, $2, 'authenticated', 'authenticated', now(), jsonb_build_object('full_name', $3::text))`,
          [userId, email, account.fullName]);
        await tx.query('insert into local_auth.credentials (user_id, password_hash) values ($1, $2)', [userId, passwordHash]);
        // Then the same service-only function the Supabase job calls.
        await tx.query(`select set_config('request.jwt.claims', $1, true), set_config('role', 'service_role', true)`,
          [JSON.stringify({ role: 'service_role' })]);
        await callRpc(tx, 'add_user_complete', {
          p_request_id: account.requestId, p_user_id: userId, p_full_name: account.fullName, p_office_phone: account.officePhone,
        });
      });
    } catch (error) {
      const e = error as { code?: string; message?: string };
      const kind = error instanceof RpcError ? classifyDbError(error.code, error.message) : classifyDbError(e.code, e.message);
      if (kind === 'forbidden') return { ok: false, reason: 'not_authorised' };
      if (kind === 'expired') return { ok: false, reason: 'expired' };
      if (kind === 'invalid' || kind === 'not_found' || kind === 'conflict') return { ok: false, reason: 'invalid' };
      return { ok: false, reason: 'unavailable' };
    }
    return { ok: true, userId };
  }

  async function setTemporaryPassword(userId: string, temporaryPassword: string): Promise<SetPasswordResult> {
    const found = await db.query('select 1 from auth.users where id = $1 and deleted_at is null', [userId]);
    if (found.rows.length === 0) return { ok: false, reason: 'not_found' };
    const passwordHash = await hashPassword(temporaryPassword);
    await db.transaction(async (tx) => {
      await tx.query(
        `insert into local_auth.credentials (user_id, password_hash) values ($1, $2)
         on conflict (user_id) do update set password_hash = excluded.password_hash, updated_at = now()`, [userId, passwordHash]);
      // Existing sessions end: the user signs in again with the temporary password.
      await tx.query('update local_auth.sessions set revoked_at = now() where user_id = $1 and revoked_at is null', [userId]);
    });
    return { ok: true };
  }

  async function passwordChanged(userId: string): Promise<void> {
    await withClaims(db, { role: 'service_role' }, (tx) => callRpc(tx, 'password_changed', { p_user_id: userId }));
  }

  return { createAccount, setTemporaryPassword, passwordChanged };
}
