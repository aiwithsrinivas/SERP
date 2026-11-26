import 'server-only';
import type { SupabaseClient } from '@supabase/supabase-js';
import { invitationPreviewSchema, PORTAL_SCHEMA, type InvitationPreview } from '@serp/db';
import { classifyDbError } from '../errors';
import { hashInviteToken, inviteTokenSchema } from '../invite-token';
import type { AcceptResult, InvitationMessage, InvitationService } from '../provider';

/**
 * Server-only invitation job on the REAL path (SECURITY_DESIGN §2.4 "Service jobs": the secret key is used only
 * for user invitations). `admin` is a supabase-js client created with SUPABASE_SECRET_KEY (parseServerEnv from
 * @serp/db/server) and must never exist in a browser bundle (`server-only`, bundle-scan).
 *
 * Accepting = create the Auth user (email confirmed, password set) -> portal.accept_invitation (activates the
 * profile, creates the assignment, marks the invitation accepted, all in one transaction) -> on failure the
 * new Auth user is deleted again. Production deployment target: a Supabase Edge Function or a server-only job
 * (ADR-22). NOT verified against a running Supabase: type-checked and unit-tested with mocks only.
 *
 * Delivery of the invitation email needs an approved provider (OPEN_DECISIONS #39); until then `deliver`
 * reports that nothing was sent and the portal says so.
 */
export function createSupabaseInvitationService(admin: SupabaseClient): InvitationService {
  async function preview(token: string): Promise<InvitationPreview | null> {
    if (!inviteTokenSchema.safeParse(token).success) return null;
    const { data, error } = await admin.schema(PORTAL_SCHEMA).rpc('invitation_preview', { p_token_hash: await hashInviteToken(token) });
    if (error) throw new Error('invitation preview failed');
    const rows = Array.isArray(data) ? data : [];
    return rows.length > 0 ? invitationPreviewSchema.parse(rows[0]) : null;
  }

  async function accept(token: string, input: { fullName: string; password: string }): Promise<AcceptResult> {
    const inv = await preview(token);
    if (!inv) return { ok: false, reason: 'not_found' };
    if (inv.status === 'expired') return { ok: false, reason: 'expired' };
    if (inv.status !== 'pending') return { ok: false, reason: 'used' };

    const created = await admin.auth.admin.createUser({
      email: inv.email,
      password: input.password,
      email_confirm: true,
      user_metadata: { full_name: input.fullName },
    });
    if (created.error || !created.data.user) {
      const code = created.error?.code;
      if (code === 'email_exists' || code === 'user_already_exists') return { ok: false, reason: 'account_exists' };
      if (code === 'weak_password') return { ok: false, reason: 'weak_password' };
      return { ok: false, reason: 'unavailable' };
    }

    const userId = created.data.user.id;
    const { error } = await admin.schema(PORTAL_SCHEMA).rpc('accept_invitation', {
      p_token_hash: await hashInviteToken(token),
      p_user_id: userId,
      p_full_name: input.fullName,
    });
    if (error) {
      await admin.auth.admin.deleteUser(userId); // compensate: no half-created account
      const kind = classifyDbError(error.code, error.message);
      if (kind === 'expired') return { ok: false, reason: 'expired' };
      if (kind === 'forbidden') return { ok: false, reason: 'not_authorised' };
      if (kind === 'not_found') return { ok: false, reason: 'not_found' };
      if (kind === 'invalid') return { ok: false, reason: 'used' };
      return { ok: false, reason: 'unavailable' };
    }
    return { ok: true, email: inv.email };
  }

  async function deliver(_message: InvitationMessage): Promise<{ delivered: boolean; channel: string }> {
    void _message;
    return { delivered: false, channel: 'not_configured' };
  }

  return { preview, accept, deliver };
}
