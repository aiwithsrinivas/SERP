import { randomUUID } from 'node:crypto';
import type { PGlite } from '@electric-sql/pglite';
import {
  classifyDbError, hashInviteToken, inviteTokenSchema,
  type AcceptResult, type InvitationMessage, type InvitationService,
} from '@serp/auth';
import { invitationPreviewSchema, RpcError, type InvitationPreview } from '@serp/db';
import { hashPassword } from './crypto';
import { callRpc, withClaims } from './database';
import { sendLocalMail } from './mail';

/**
 * LOCAL ONLY invitation job, the stand-in for the server-only Supabase job (auth.admin.createUser + the same
 * portal.accept_invitation RPC as service_role). Here account creation and acceptance share ONE transaction,
 * so a refused acceptance leaves no account behind.
 */
export function createLocalInvitationService(db: PGlite, dataDir: string): InvitationService {
  async function preview(token: string): Promise<InvitationPreview | null> {
    if (!inviteTokenSchema.safeParse(token).success) return null;
    const hash = await hashInviteToken(token);
    const rows = await withClaims(db, { role: 'service_role' }, (tx) => callRpc(tx, 'invitation_preview', { p_token_hash: hash }));
    const list = Array.isArray(rows) ? rows : [];
    return list.length > 0 ? invitationPreviewSchema.parse(list[0]) : null;
  }

  async function accept(token: string, input: { fullName: string; password: string }): Promise<AcceptResult> {
    const inv = await preview(token);
    if (!inv) return { ok: false, reason: 'not_found' };
    if (inv.status === 'expired') return { ok: false, reason: 'expired' };
    if (inv.status !== 'pending') return { ok: false, reason: 'used' };

    const exists = await db.query('select 1 from auth.users where lower(email) = $1', [inv.email]);
    if (exists.rows.length > 0) return { ok: false, reason: 'account_exists' };

    const userId = randomUUID();
    const passwordHash = await hashPassword(input.password);
    const hash = await hashInviteToken(token);
    try {
      await db.transaction(async (tx) => {
        // "Supabase Auth" part: the account (email confirmed) and its password.
        await tx.query(
          `insert into auth.users (id, email, aud, role, email_confirmed_at, raw_user_meta_data)
           values ($1, $2, 'authenticated', 'authenticated', now(), jsonb_build_object('full_name', $3::text))`,
          [userId, inv.email, input.fullName]);
        await tx.query('insert into local_auth.credentials (user_id, password_hash) values ($1, $2)', [userId, passwordHash]);
        // Then the same service-only RPC the Supabase job calls.
        await tx.query(`select set_config('request.jwt.claims', $1, true), set_config('role', 'service_role', true)`,
          [JSON.stringify({ role: 'service_role' })]);
        await callRpc(tx, 'accept_invitation', { p_token_hash: hash, p_user_id: userId, p_full_name: input.fullName });
      });
    } catch (error) {
      const e = error as { code?: string; message?: string };
      const kind = error instanceof RpcError ? classifyDbError(error.code, error.message) : classifyDbError(e.code, e.message);
      if (kind === 'expired') return { ok: false, reason: 'expired' };
      if (kind === 'forbidden') return { ok: false, reason: 'not_authorised' };
      if (kind === 'not_found') return { ok: false, reason: 'not_found' };
      if (kind === 'invalid' || kind === 'conflict') return { ok: false, reason: 'used' };
      return { ok: false, reason: 'unavailable' };
    }
    return { ok: true, email: inv.email };
  }

  async function deliver(message: InvitationMessage): Promise<{ delivered: boolean; channel: string }> {
    sendLocalMail(dataDir, {
      to: message.to, kind: 'invitation',
      subject: `Invitation to the SERP portal: ${message.roleName}, ${message.districtName}`,
      link: message.link,
    });
    return { delivered: true, channel: 'local_outbox' };
  }

  return { preview, accept, deliver };
}
