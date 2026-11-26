'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { quarterStart } from '@serp/db/ifc';
import type { z } from 'zod';
import {
  achievementFormSchema, agriErrorKey, agriFieldErrors, areaFormSchema, clusterFormSchema, formObject, ifcRemoveSchema, ifcVerifySchema,
  lscFormSchema, lscServiceFormSchema, planLineFormSchema, safeAgriPath, type FormFields,
} from '@/lib/agri-forms';
import { IFC_PERMISSIONS } from '@/lib/agri-view';
import type { Backend } from '@/server/backend';
import {
  addArea, removeIfc, requireIfc, saveAchievement, saveCluster, saveLsc, saveLscService, savePlanLine, verifyIfc,
} from '@/server/ifc';
import type { AgriFormState } from './chc';

/**
 * IFC server actions: Zod first, then the district and permission again on the server, then one portal.ifc_* function.
 * The database decides; its refusal is shown as a plain message key.
 */
const failure = (error: unknown): AgriFormState => ({
  error: error instanceof RpcError ? agriErrorKey(error.code, error.message) : 'chc.errors.unavailable',
});

async function run<S extends z.ZodType<{ district: string }>>(
  schema: S, fields: FormFields, permission: string, save: (be: Backend, input: z.infer<S>) => Promise<string | void>,
  target: (input: z.infer<S>, id: string | void) => string,
): Promise<AgriFormState> {
  const parsed = schema.safeParse(fields);
  if (!parsed.success) return { error: 'chc.errors.check', fields: agriFieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireIfc(input.district, permission);
  let id: string | void;
  try {
    id = await save(s.be, input);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${input.district}/ifc`, 'layout');
  redirect(target(input, id));
}

const clusterPath = (d: string, id: string) => `/d/${d}/ifc/clusters/${id}`;

export async function saveClusterAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const creating = !formData.get('id');
  return run(clusterFormSchema, formObject(formData), creating ? IFC_PERMISSIONS.create : IFC_PERMISSIONS.update, saveCluster,
    (f, id) => `${clusterPath(f.district, String(id))}?saved=1`);
}

export async function addAreaAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(areaFormSchema, formObject(formData), IFC_PERMISSIONS.update, addArea, (f) => `${clusterPath(f.district, f.clusterId)}?saved=1`);
}

export async function savePlanLineAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(planLineFormSchema, formObject(formData), IFC_PERMISSIONS.update, savePlanLine,
    (f) => `${clusterPath(f.district, f.clusterId)}/plan?saved=1&q=${quarterStart(f.periodMonth)}`);
}

export async function saveAchievementAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const fields = formObject(formData);
  const cluster = typeof formData.get('clusterId') === 'string' ? String(formData.get('clusterId')) : '';
  return run(achievementFormSchema, fields, IFC_PERMISSIONS.update, saveAchievement,
    (f) => `${clusterPath(f.district, cluster)}/achievements?saved=1`);
}

export async function saveLscAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  // Checkboxes repeat the name: join them before validation.
  const fields = { ...formObject(formData), services: formData.getAll('services').filter((v) => typeof v === 'string').join(',') };
  return run(lscFormSchema, fields, IFC_PERMISSIONS.update, saveLsc, (f) => `${clusterPath(f.district, f.clusterId)}/lsc?saved=1`);
}

export async function saveLscServiceAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const cluster = typeof formData.get('clusterId') === 'string' ? String(formData.get('clusterId')) : '';
  return run(lscServiceFormSchema, formObject(formData), IFC_PERMISSIONS.update, saveLscService,
    (f) => `${clusterPath(f.district, cluster)}/lsc?saved=1`);
}

export async function verifyIfcAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const parsed = ifcVerifySchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'chc.errors.check' };
  const { district, itemType, id, back } = parsed.data;
  const s = await requireIfc(district, IFC_PERMISSIONS.verify);
  const target = safeAgriPath(district, 'ifc', back);
  let refused: string | null = null;
  try {
    await verifyIfc(s.be, district, itemType, id);
  } catch (error) {
    refused = (failure(error).error ?? 'chc.errors.unavailable').replace('chc.errors.', '');
  }
  revalidatePath(`/d/${district}/ifc`, 'layout');
  redirect(refused ? `${target}?error=${refused}` : `${target}?done=verified`);
}

export async function removeIfcAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const parsed = ifcRemoveSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'chc.errors.check', fields: agriFieldErrors(parsed.error) };
  const { district, itemType, id, reason, back } = parsed.data;
  const s = await requireIfc(district, IFC_PERMISSIONS.update);
  try {
    await removeIfc(s.be, district, itemType, id, reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${district}/ifc`, 'layout');
  redirect(`${safeAgriPath(district, 'ifc', back)}?done=removed`);
}
