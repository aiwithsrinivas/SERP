import 'server-only';
import {
  createdInvitationSchema, geoRowSchema, geoUnitSchema, invitationRowSchema, inviteRoleSchema, myContextSchema,
  staffRowSchema, type GeoRow, type GeoUnit, type InvitationRow, type InviteRole, type MyContext, type StaffRow,
} from '@serp/db';
import type { Backend } from './backend';

/**
 * Typed reads and writes over the portal RPC functions. Every result is validated with Zod at the boundary;
 * RLS in the database decides what each call returns.
 */
export async function loadContext(be: Backend): Promise<MyContext> {
  return myContextSchema.parse(await be.rpc('my_context', {}));
}

export async function districtGeo(be: Backend, district: string, parentId: string | null): Promise<GeoRow[]> {
  return geoRowSchema.array().parse(await be.rpc('district_geo', { p_district_code: district, p_parent_id: parentId }));
}

export async function geoUnit(be: Backend, district: string, id: string): Promise<GeoUnit | null> {
  const rows = geoUnitSchema.array().parse(await be.rpc('geo_unit', { p_district_code: district, p_id: id }));
  return rows[0] ?? null;
}

export async function districtStaff(be: Backend, district: string): Promise<StaffRow[]> {
  return staffRowSchema.array().parse(await be.rpc('district_staff', { p_district_code: district }));
}

export async function districtInvitations(be: Backend, district: string): Promise<InvitationRow[]> {
  return invitationRowSchema.array().parse(await be.rpc('district_invitations', { p_district_code: district }));
}

export async function inviteRoles(be: Backend, district: string): Promise<InviteRole[]> {
  return inviteRoleSchema.array().parse(await be.rpc('invite_roles', { p_district_code: district }));
}

export async function createInvitation(
  be: Backend,
  input: { district: string; email: string; fullName: string | null; roleId: string; scopeGeoUnitId: string | null; tokenHash: string },
): Promise<{ id: string; expires_at: string }> {
  const rows = createdInvitationSchema.array().length(1).parse(await be.rpc('create_invitation', {
    p_district_code: input.district, p_email: input.email, p_full_name: input.fullName, p_role_id: input.roleId,
    p_scope_geo_unit_id: input.scopeGeoUnitId, p_token_hash: input.tokenHash,
  }));
  return rows[0]!;
}

export async function revokeInvitation(be: Backend, id: string): Promise<boolean> {
  return (await be.rpc('revoke_invitation', { p_invitation_id: id })) === true;
}

export async function setSidebarState(be: Backend, state: 'expanded' | 'rail'): Promise<void> {
  await be.rpc('set_my_preferences', { p_sidebar_state: state });
}

export async function setMyLocale(be: Backend, locale: 'te' | 'en'): Promise<void> {
  await be.rpc('set_my_locale', { p_locale: locale });
}
