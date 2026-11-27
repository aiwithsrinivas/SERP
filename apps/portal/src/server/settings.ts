import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  delegationOptionSchema, delegationRowSchema, designationRowSchema, roleOptionSchema, settingHistorySchema, settingRowSchema,
  type DelegationOption, type DelegationRow, type DesignationRow, type RoleOption, type SettingHistoryRow, type SettingRow,
  type SettingScope, type SettingValue,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { DelegationSaveForm } from '@/lib/settings-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Settings, designations and delegation data access (DATABASE_DESIGN §7.1-§7.3): typed calls of the portal.settings_*,
 * designation_* and delegation_* functions. Results are validated with Zod; the database decides who may write what.
 */

/** `/d/[district]/settings/…`: the district must be the user's and the user needs the Settings permission (manifest). */
export async function requireSettings(district: string, item = 'core.settings'): Promise<DistrictSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permissionOf(item))) forbidden();
  return session;
}

/** Whether the Delegation tab opens for this user (its manifest permission). */
export function canSeeDelegation(s: DistrictSession): boolean {
  return s.permissions.has(permissionOf('core.delegation'));
}

/** Uncached (server actions read the definitions before the page re-renders); pages use the cached settingsList. */
export async function loadSettings(be: Backend, district: string): Promise<SettingRow[]> {
  return settingRowSchema.array().parse(await be.rpc('settings_list', { p_district_code: district }));
}
export const settingsList = cache(loadSettings);

export async function settingsHistory(be: Backend, district: string, key: string): Promise<SettingHistoryRow[]> {
  return settingHistorySchema.array().parse(await be.rpc('settings_history', { p_district_code: district, p_key: key }));
}

export async function saveSetting(be: Backend, district: string, key: string, scope: SettingScope, value: SettingValue, rowVersion: number | null): Promise<number> {
  return Number(await be.rpc('settings_save', {
    p_district_code: district, p_key: key, p_scope: scope, p_value: JSON.stringify(value), p_row_version: rowVersion === null ? null : String(rowVersion),
  }));
}

export async function resetSetting(be: Backend, district: string, key: string, rowVersion: number): Promise<void> {
  await be.rpc('settings_reset', { p_district_code: district, p_key: key, p_row_version: String(rowVersion) });
}

export const designationsList = cache(async (be: Backend): Promise<DesignationRow[]> =>
  designationRowSchema.array().parse(await be.rpc('designations_list', {})));

export async function designationRoleOptions(be: Backend): Promise<RoleOption[]> {
  return roleOptionSchema.array().parse(await be.rpc('designation_role_options', {}));
}

export async function confirmDesignation(be: Backend, code: string, roleKey: string | null, rowVersion: number): Promise<void> {
  await be.rpc('designation_confirm', { p_code: code, p_role_key: roleKey, p_row_version: String(rowVersion) });
}

export const delegationOverview = cache(async (be: Backend, district: string): Promise<DelegationRow[]> =>
  delegationRowSchema.array().parse(await be.rpc('delegation_overview', { p_district_code: district })));

export async function delegationOptions(be: Backend): Promise<DelegationOption[]> {
  return delegationOptionSchema.array().parse(await be.rpc('delegation_options', {}));
}

export async function saveDelegation(be: Backend, f: DelegationSaveForm): Promise<string> {
  return String(await be.rpc('delegation_save', {
    p_district_code: f.district, p_id: f.id, p_row_version: f.rowVersion === null ? null : String(f.rowVersion),
    p_capability: f.capability, p_role_id: f.roleId, p_scope: f.scope, p_effect: f.effect, p_reason: f.reason,
  }));
}

export async function removeDelegation(be: Backend, district: string, id: string, rowVersion: number, reason: string): Promise<void> {
  await be.rpc('delegation_remove', { p_district_code: district, p_id: id, p_row_version: String(rowVersion), p_reason: reason });
}
