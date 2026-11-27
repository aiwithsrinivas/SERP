'use server';

import { revalidatePath } from 'next/cache';
import { addUserFormSchema, firstIssueKey, userStatusFormSchema, userTargetSchema } from '@serp/auth';
import { requireDistrict } from '@/server/session';
import { addUser, resetUserPassword, setUserStatus } from '@/server/users';

/**
 * Add user, reset password, deactivate / reactivate (ROLE_PERMISSION_MATRIX §1.3). Inputs are validated with Zod; the
 * database decides every step (portal.add_user_begin / reset_user_password / set_user_status run as the administrator)
 * and only then does the server-only job talk to the identity provider. The temporary password is returned ONCE to this
 * administrator's screen and is never stored, logged or put in a URL. Errors are i18n keys only.
 */

export type AddUserField = 'fullName' | 'email' | 'officePhone' | 'roleId' | 'scopeGeoUnitId';

export interface AddUserState {
  error?: string;
  field?: AddUserField;
  created?: { userId: string; email: string; fullName: string; temporaryPassword: string };
}

const ADD_USER_FIELDS: readonly string[] = ['fullName', 'email', 'officePhone', 'roleId', 'scopeGeoUnitId'];

function str(formData: FormData, key: string): string | undefined {
  const v = formData.get(key);
  return typeof v === 'string' ? v : undefined;
}

export async function addUserAction(_prev: AddUserState, formData: FormData): Promise<AddUserState> {
  const parsed = addUserFormSchema.safeParse({
    district: str(formData, 'district'), fullName: str(formData, 'fullName') ?? '', email: str(formData, 'email') ?? '',
    officePhone: str(formData, 'officePhone'), roleId: str(formData, 'roleId'), scopeGeoUnitId: str(formData, 'scopeGeoUnitId'),
  });
  if (!parsed.success) {
    const path = String(parsed.error.issues[0]?.path[0] ?? '');
    const field = ADD_USER_FIELDS.includes(path) ? (path as AddUserField) : undefined;
    const key = firstIssueKey(parsed.error);
    if (field === 'email') return { error: `auth.errors.${key}`, field };
    if (field === 'officePhone') return { error: 'users.errors.phone_invalid', field };
    if (field === 'fullName') return { error: 'users.errors.name_required', field };
    return { error: 'users.errors.invalid', field };
  }
  const s = await requireDistrict(parsed.data.district);
  const outcome = await addUser(s.be, parsed.data);
  if (!outcome.ok) return { error: `users.errors.${outcome.error}` };
  revalidatePath(`/d/${parsed.data.district}/staff`);
  return { created: { userId: outcome.userId, email: outcome.email, fullName: outcome.fullName, temporaryPassword: outcome.temporaryPassword } };
}

export interface UserActionState {
  error?: string;
  done?: 'reset' | 'deactivated' | 'reactivated' | 'unchanged';
  temporaryPassword?: string;
}

export async function resetPasswordAction(_prev: UserActionState, formData: FormData): Promise<UserActionState> {
  const parsed = userTargetSchema.safeParse({ district: str(formData, 'district'), userId: str(formData, 'userId') });
  if (!parsed.success) return { error: 'users.errors.invalid' };
  const s = await requireDistrict(parsed.data.district);
  if (parsed.data.userId === s.session.userId) return { error: 'users.errors.self' };
  const outcome = await resetUserPassword(s.be, parsed.data.district, parsed.data.userId);
  if (!outcome.ok) return { error: `users.errors.${outcome.error}` };
  revalidatePath(`/d/${parsed.data.district}/staff`);
  return { done: 'reset', temporaryPassword: outcome.temporaryPassword };
}

export async function setUserStatusAction(_prev: UserActionState, formData: FormData): Promise<UserActionState> {
  const parsed = userStatusFormSchema.safeParse({
    district: str(formData, 'district'), userId: str(formData, 'userId'), status: str(formData, 'status'),
  });
  if (!parsed.success) return { error: 'users.errors.invalid' };
  const s = await requireDistrict(parsed.data.district);
  if (parsed.data.userId === s.session.userId) return { error: 'users.errors.self' };
  const outcome = await setUserStatus(s.be, parsed.data.district, parsed.data.userId, parsed.data.status);
  if (!outcome.ok) return { error: `users.errors.${outcome.error}` };
  revalidatePath(`/d/${parsed.data.district}/staff`);
  revalidatePath(`/d/${parsed.data.district}/staff/users/${parsed.data.userId}`);
  if (!outcome.changed) return { done: 'unchanged' };
  return { done: parsed.data.status === 'suspended' ? 'deactivated' : 'reactivated' };
}
