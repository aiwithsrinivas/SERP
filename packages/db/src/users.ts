import { z } from 'zod';
import { isoDateTime, opt, text, uuid } from './agri-common';

/**
 * Admin "Add user", password reset and deactivation (migration 20261129300100_portal_users_rpc.sql; DATABASE_DESIGN §3.4).
 * Catalogue entries for the portal.* functions and their Zod result schemas. Client-safe (zod only). No password value
 * ever crosses this contract: temporary passwords go only to Supabase Auth (server-only job) and, once, to the screen.
 */
export const usersRpc = {
  add_user_begin: {
    returns: 'scalar', args: ['p_district_code', 'p_email', 'p_full_name', 'p_role_id', 'p_scope_geo_unit_id'], service: false,
  },
  reset_user_password: { returns: 'scalar', args: ['p_district_code', 'p_user_id'], service: false },
  set_user_status: { returns: 'scalar', args: ['p_district_code', 'p_user_id', 'p_status'], service: false },
  district_user: { returns: 'rows', args: ['p_district_code', 'p_user_id'], service: false },
  district_user_controls: { returns: 'rows', args: ['p_district_code'], service: false },
  add_user_complete: { returns: 'scalar', args: ['p_request_id', 'p_user_id', 'p_full_name', 'p_office_phone'], service: true },
  password_changed: { returns: 'scalar', args: ['p_user_id'], service: true },
} as const;

/** Statuses an administrator may set (iam.profiles.status; `invited` is set only by the system). */
export const USER_STATUSES = ['active', 'suspended'] as const;
export type UserStatus = (typeof USER_STATUSES)[number];

export const districtUserSchema = z.object({
  user_id: uuid,
  full_name: text,
  email: text,
  office_phone: text,
  status: z.enum(['invited', 'active', 'suspended']),
  must_change_password: z.boolean(),
  temporary_password_at: opt(isoDateTime),
  can_manage: z.boolean().nullable().transform((v) => v === true),
});
export type DistrictUser = z.infer<typeof districtUserSchema>;

export const userControlSchema = z.object({
  user_id: uuid,
  can_manage: z.boolean().nullable().transform((v) => v === true),
  must_change_password: z.boolean().nullable().transform((v) => v === true),
});
export type UserControl = z.infer<typeof userControlSchema>;
