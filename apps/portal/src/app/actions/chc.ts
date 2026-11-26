'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import type { z } from 'zod';
import {
  agriErrorKey, agriFieldErrors, centreFormSchema, chcRemoveSchema, chcVerifySchema, equipmentFormSchema, formObject, hireFormSchema,
  maintenanceFormSchema, rateFormSchema, safeAgriPath,
} from '@/lib/agri-forms';
import { CHC_PERMISSIONS } from '@/lib/agri-view';
import type { Backend } from '@/server/backend';
import {
  removeChc, requireChc, saveCentre, saveEquipment, saveHire, saveMaintenance, saveRate, verifyChc,
} from '@/server/chc';

/**
 * CHC server actions. Each one validates with Zod, re-checks the district and the section permission on the server and
 * calls one portal.chc_* function; the database decides (RLS + trust guard) and its refusal is shown as a plain message,
 * never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface AgriFormState {
  error?: string;
  fields?: Record<string, string>;
}

const failure = (error: unknown): AgriFormState => ({
  error: error instanceof RpcError ? agriErrorKey(error.code, error.message) : 'chc.errors.unavailable',
});

async function run<S extends z.ZodType<{ district: string }>>(
  schema: S, formData: FormData, permission: string, save: (be: Backend, input: z.infer<S>) => Promise<string>,
  target: (input: z.infer<S>, id: string) => string,
): Promise<AgriFormState> {
  const parsed = schema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'chc.errors.check', fields: agriFieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireChc(input.district, permission);
  let id: string;
  try {
    id = await save(s.be, input);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${input.district}/chc`, 'layout');
  redirect(target(input, id));
}

const centrePath = (d: string, id: string) => `/d/${d}/chc/centres/${id}`;

export async function saveCentreAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const creating = !formData.get('id');
  return run(centreFormSchema, formData, creating ? CHC_PERMISSIONS.create : CHC_PERMISSIONS.update, saveCentre,
    (f, id) => `${centrePath(f.district, id)}?saved=1`);
}

export async function saveEquipmentAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(equipmentFormSchema, formData, CHC_PERMISSIONS.update, saveEquipment, (f) => `${centrePath(f.district, f.centreId)}/equipment?saved=1`);
}

export async function saveRateAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(rateFormSchema, formData, CHC_PERMISSIONS.update, saveRate, (f) => `${centrePath(f.district, f.centreId)}/rates?saved=1`);
}

export async function saveHireAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(hireFormSchema, formData, CHC_PERMISSIONS.update, saveHire, (f) => `${centrePath(f.district, f.centreId)}/hires?saved=1`);
}

export async function saveMaintenanceAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  return run(maintenanceFormSchema, formData, CHC_PERMISSIONS.update, saveMaintenance,
    (f) => `${centrePath(f.district, f.centreId)}/maintenance?saved=1`);
}

/** Verify one entry; the result (or the refusal) is shown by the page it returns to. */
export async function verifyChcAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const parsed = chcVerifySchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'chc.errors.check' };
  const { district, itemType, id, back } = parsed.data;
  const s = await requireChc(district, CHC_PERMISSIONS.verify);
  const target = safeAgriPath(district, 'chc', back);
  let refused: string | null = null;
  try {
    await verifyChc(s.be, district, itemType, id);
  } catch (error) {
    refused = (failure(error).error ?? 'chc.errors.unavailable').replace('chc.errors.', '');
  }
  revalidatePath(`/d/${district}/chc`, 'layout');
  redirect(refused ? `${target}?error=${refused}` : `${target}?done=verified`);
}

export async function removeChcAction(_prev: AgriFormState, formData: FormData): Promise<AgriFormState> {
  const parsed = chcRemoveSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'chc.errors.check', fields: agriFieldErrors(parsed.error) };
  const { district, itemType, id, reason, back } = parsed.data;
  const s = await requireChc(district, CHC_PERMISSIONS.update);
  try {
    await removeChc(s.be, district, itemType, id, reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${district}/chc`, 'layout');
  redirect(`${safeAgriPath(district, 'chc', back)}?done=removed`);
}
