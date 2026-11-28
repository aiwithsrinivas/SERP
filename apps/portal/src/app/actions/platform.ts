'use server';

import { revalidatePath } from 'next/cache';
import type { ZodError } from 'zod';
import { forbidden, redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { districtCodeSchema } from '@serp/auth';
import {
  dependencyOf, districtProfileSchema, districtStatusSchema, domainSaveSchema, flagResetSchema, flagSetSchema, formFields,
  maintenanceClearSchema, maintenanceSetSchema, moduleSetSchema, onboardSchema, platformErrorKey, platformFieldErrors, profileJson,
} from '@/lib/platform-forms';
import { platformTabs, type PlatformTab } from '@/lib/platform-view';
import {
  clearMaintenance, onboardDistrict, resetFlag, saveDistrictProfile, saveDomain, setDistrictModule, setDistrictStatus, setFlag,
  setMaintenance,
} from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

/**
 * Platform Control server actions (DATABASE_DESIGN §3.5; ADR-26). Each validates with Zod, re-checks the shell district
 * (`ctx`, the /d/{ctx} the screen is under) and the tab's permission on the server, and calls one portal.* function; the
 * database decides (platform permissions, delegated module.enable, the lifecycle guards) and its refusal is shown as a plain
 * message, never the SQL text.
 */
export interface PlatformFormState {
  error?: string;
  /** Values for the error message (e.g. the module a dependency refusal names). */
  errorValues?: Record<string, string>;
  fields?: Record<string, string>;
  done?: string;
  at?: number;
}

const failure = (error: unknown): PlatformFormState => {
  if (!(error instanceof RpcError)) return { at: Date.now(), error: 'platform.errors.unavailable' };
  const dep = dependencyOf(error.message);
  return { at: Date.now(), error: platformErrorKey(error.code, error.message), ...(dep ? { errorValues: { module: dep } } : {}) };
};
const invalid = (error: ZodError): PlatformFormState =>
  ({ at: Date.now(), error: 'platform.errors.invalid', fields: platformFieldErrors(error) });

async function shell(fd: FormData, tab: PlatformTab): Promise<DistrictSession> {
  const ctx = districtCodeSchema.safeParse(fd.get('ctx'));
  if (!ctx.success) forbidden();
  const s = await requireDistrict(ctx.data);
  if (!platformTabs(s.permissions).includes(tab)) forbidden();
  return s;
}

const refresh = (ctx: string) => revalidatePath(`/d/${ctx}`, 'layout');

export async function saveDistrictProfileAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = districtProfileSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'districts');
  const f = parsed.data;
  try {
    await saveDistrictProfile(s.be, { ...f, rowVersion: f.rowVersion!, ...profileJson(f) });
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  return { done: 'platform.district.saved', at: Date.now() };
}

export async function setDistrictStatusAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = districtStatusSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'districts');
  const f = parsed.data;
  try {
    await setDistrictStatus(s.be, { ...f, rowVersion: f.rowVersion! });
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  return { done: 'platform.status.saved', at: Date.now() };
}

export async function saveDomainAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = domainSaveSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'districts');
  try {
    await saveDomain(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  return { done: 'platform.domains.saved', at: Date.now() };
}

export async function onboardDistrictAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = onboardSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'districts');
  const f = parsed.data;
  try {
    await onboardDistrict(s.be, { district: f.district, nameTe: f.nameTe, defaultLocale: f.defaultLocale, modules: f.useDefaults || f.modules.length === 0 ? null : f.modules });
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  redirect(`/d/${s.district.code}/platform/districts/${f.district}?onboarded=1`);
}

export async function setModuleAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = moduleSetSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'modules');
  try {
    await setDistrictModule(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  if (parsed.data.district !== s.district.code) revalidatePath(`/d/${parsed.data.district}`, 'layout');
  return { done: `platform.modules.done.${parsed.data.status}`, at: Date.now() };
}

export async function setFlagAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = flagSetSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'flags');
  try {
    await setFlag(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  return { done: 'platform.flags.saved', at: Date.now() };
}

export async function resetFlagAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = flagResetSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'flags');
  try {
    await resetFlag(s.be, { ...parsed.data, rowVersion: parsed.data.rowVersion! });
  } catch (error) {
    return failure(error);
  }
  refresh(s.district.code);
  return { done: 'platform.flags.resetDone', at: Date.now() };
}

export async function setMaintenanceAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = maintenanceSetSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'maintenance');
  try {
    await setMaintenance(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  revalidatePath('/d', 'layout');
  return { done: 'platform.maintenance.saved', at: Date.now() };
}

export async function clearMaintenanceAction(_prev: PlatformFormState, formData: FormData): Promise<PlatformFormState> {
  const parsed = maintenanceClearSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid(parsed.error);
  const s = await shell(formData, 'maintenance');
  try {
    await clearMaintenance(s.be, parsed.data.district);
  } catch (error) {
    return failure(error);
  }
  revalidatePath('/d', 'layout');
  return { done: 'platform.maintenance.cleared', at: Date.now() };
}
