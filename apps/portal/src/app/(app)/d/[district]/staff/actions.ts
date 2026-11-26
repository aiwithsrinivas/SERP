'use server';

import { revalidatePath } from 'next/cache';
import {
  classifyDbError, districtCodeSchema, firstIssueKey, generateInviteToken, hashInviteToken, invitationLink,
  inviteFormSchema, uuidSchema,
} from '@serp/auth';
import { RpcError } from '@serp/db';
import { z } from 'zod';
import { portalOrigin } from '@/server/config';
import { createInvitation, inviteRoles, revokeInvitation } from '@/server/data';
import { requireDistrict } from '@/server/session';

export interface InviteState {
  error?: string;
  field?: 'email' | 'roleId' | 'scopeGeoUnitId';
  sent?: { email: string; expiresAt: string; channel: string; delivered: boolean };
}

/**
 * Creates an invitation: the database decides (RLS: iam.user.invite over the scope + delegated user.manage +
 * grantable role). The link token is random; only its SHA-256 hash is stored. Delivery goes through the
 * invitation service (local outbox here; production provider: OPEN_DECISIONS #39).
 */
export async function createInviteAction(_prev: InviteState, formData: FormData): Promise<InviteState> {
  const parsed = inviteFormSchema.safeParse({
    district: formData.get('district'), email: formData.get('email'), fullName: formData.get('fullName') ?? undefined,
    roleId: formData.get('roleId'), scopeGeoUnitId: formData.get('scopeGeoUnitId') ?? undefined,
  });
  if (!parsed.success) {
    const path = parsed.error.issues[0]?.path[0];
    const field = path === 'email' || path === 'roleId' || path === 'scopeGeoUnitId' ? path : undefined;
    return { error: field === 'email' ? `auth.errors.${firstIssueKey(parsed.error)}` : 'invite.errors.invalid', field };
  }
  const input = parsed.data;
  const s = await requireDistrict(input.district);
  const token = generateInviteToken();
  let created: { id: string; expires_at: string };
  try {
    created = await createInvitation(s.be, { ...input, tokenHash: await hashInviteToken(token) });
  } catch (error) {
    const kind = error instanceof RpcError ? classifyDbError(error.code, error.message) : 'unavailable';
    return { error: `invite.errors.${kind}` };
  }

  const role = (await inviteRoles(s.be, input.district)).find((r) => r.id === input.roleId);
  const svc = await s.be.invitations();
  const delivery = await svc.deliver({
    to: input.email,
    link: invitationLink(portalOrigin(), token),
    districtName: s.district.name_en,
    roleName: role?.name_en ?? '',
    expiresAt: created.expires_at,
  });
  revalidatePath(`/d/${input.district}/staff`);
  return { sent: { email: input.email, expiresAt: created.expires_at, channel: delivery.channel, delivered: delivery.delivered } };
}

const revokeSchema = z.object({ district: districtCodeSchema, id: uuidSchema });

export async function revokeInviteAction(formData: FormData): Promise<void> {
  const parsed = revokeSchema.safeParse({ district: formData.get('district'), id: formData.get('id') });
  if (!parsed.success) return;
  const s = await requireDistrict(parsed.data.district);
  try {
    await revokeInvitation(s.be, parsed.data.id);
  } catch {
    // RLS refused or nothing to revoke: the list below shows the real state
  }
  revalidatePath(`/d/${parsed.data.district}/staff`);
}
