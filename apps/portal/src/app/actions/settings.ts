'use server';

import { revalidatePath } from 'next/cache';
import { RpcError } from '@serp/db';
import {
  delegationRemoveSchema, delegationSaveSchema, designationConfirmSchema, formFields, parseSettingInput, settingResetSchema,
  settingSaveSchema, settingsErrorKey, settingsFieldErrors,
} from '@/lib/settings-forms';
import {
  confirmDesignation, removeDelegation, requireSettings, resetSetting, loadSettings, saveDelegation, saveSetting,
} from '@/server/settings';

/**
 * Settings server actions. Each validates with Zod (the typed editor rules come from the setting's definition), re-checks
 * the district and the section permission on the server, and calls one portal.* function; the database decides
 * (authz.can_write_setting, designation and delegation RLS) and its refusal is shown as a plain message, never the SQL text.
 */
export interface SettingsFormState {
  error?: string;
  fields?: Record<string, string>;
  done?: string;
  /** Changes on every successful save so client forms can reset their inputs to the new value. */
  at?: number;
}

const failure = (error: unknown): SettingsFormState => ({
  at: Date.now(),
  error: error instanceof RpcError ? settingsErrorKey(error.code, error.message) : 'settings.errors.unavailable',
});

export async function saveSettingAction(_prev: SettingsFormState, formData: FormData): Promise<SettingsFormState> {
  const parsed = settingSaveSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'settings.errors.invalid', fields: settingsFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireSettings(f.district);
  let def;
  try {
    def = (await loadSettings(s.be, f.district)).find((r) => r.key === f.key);
  } catch (error) {
    return failure(error);
  }
  if (!def || !def.defined) return { at: Date.now(), error: 'settings.errors.invalid' };
  const input = parseSettingInput(def, f.value);
  if (!input.ok) return { at: Date.now(), error: 'settings.errors.invalid', fields: { value: `settings.validation.${input.error}` } };
  try {
    await saveSetting(s.be, f.district, f.key, f.scope, input.value, f.rowVersion);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  return { done: 'settings.saved', at: Date.now() };
}

export async function resetSettingAction(_prev: SettingsFormState, formData: FormData): Promise<SettingsFormState> {
  const parsed = settingResetSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'settings.errors.invalid' };
  const f = parsed.data;
  const s = await requireSettings(f.district);
  try {
    await resetSetting(s.be, f.district, f.key, f.rowVersion!);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  return { done: 'settings.resetDone', at: Date.now() };
}

export async function confirmDesignationAction(_prev: SettingsFormState, formData: FormData): Promise<SettingsFormState> {
  const parsed = designationConfirmSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'settings.errors.invalid' };
  const f = parsed.data;
  const s = await requireSettings(f.district);
  try {
    await confirmDesignation(s.be, f.code, f.roleKey, f.rowVersion!);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}/settings/designations`);
  return { done: 'settings.designations.confirmed', at: Date.now() };
}

export async function saveDelegationAction(_prev: SettingsFormState, formData: FormData): Promise<SettingsFormState> {
  const parsed = delegationSaveSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'settings.errors.invalid', fields: settingsFieldErrors(parsed.error) };
  const s = await requireSettings(parsed.data.district, 'core.delegation');
  try {
    await saveDelegation(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${parsed.data.district}`, 'layout');
  return { done: parsed.data.id ? 'settings.delegation.changed' : 'settings.delegation.added', at: Date.now() };
}

export async function removeDelegationAction(_prev: SettingsFormState, formData: FormData): Promise<SettingsFormState> {
  const parsed = delegationRemoveSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'settings.errors.invalid', fields: settingsFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireSettings(f.district, 'core.delegation');
  try {
    await removeDelegation(s.be, f.district, f.id, f.rowVersion!, f.reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  return { done: 'settings.delegation.removed', at: Date.now() };
}
