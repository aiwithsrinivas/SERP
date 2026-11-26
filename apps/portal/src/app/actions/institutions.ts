'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { uuidSchema } from '@serp/auth';
import { RpcError } from '@serp/db';
import {
  errorParam, fieldErrors, formObject, institutionErrorKey, institutionFormSchema, recordPath, registrationFormSchema, verifyFormSchema,
} from '@/lib/institutions-forms';
import { INST_PERMISSIONS } from '@/lib/institutions-view';
import { districtGeo } from '@/server/data';
import { parentOptions, requireInstitutions, saveInstitution, saveRegistration, verifyItem } from '@/server/institutions';

/**
 * Institution Registry server actions. Each one validates with Zod, re-checks the district and the section permission on
 * the server and calls one portal.inst_* function; the database decides (RLS + rule triggers) and its refusal is shown
 * as a plain message, never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface InstFormState {
  error?: string;
  fields?: Record<string, string>;
  done?: string;
}

const failure = (error: unknown): InstFormState => ({
  error: error instanceof RpcError ? institutionErrorKey(error.code, error.message) : 'institutions.errors.unavailable',
});

export async function saveInstitutionAction(_prev: InstFormState, formData: FormData): Promise<InstFormState> {
  const parsed = institutionFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'institutions.errors.invalid', fields: fieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireInstitutions(input.district, input.id ? INST_PERMISSIONS.update : INST_PERMISSIONS.create);
  let id: string;
  try {
    id = (await saveInstitution(s.be, input)).saved_id;
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${input.district}/institutions`, 'layout');
  redirect(`${recordPath(input.district, id)}?saved=1`);
}

export async function saveRegistrationAction(_prev: InstFormState, formData: FormData): Promise<InstFormState> {
  const parsed = registrationFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'institutions.errors.invalid', fields: fieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireInstitutions(input.district, INST_PERMISSIONS.update);
  try {
    await saveRegistration(s.be, input);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${input.district}/institutions`, 'layout');
  redirect(`/d/${input.district}/institutions/${input.institutionId}?tab=registrations&done=${input.remove ? 'removed' : 'saved'}`);
}

export async function verifyAction(_prev: InstFormState, formData: FormData): Promise<InstFormState> {
  const parsed = verifyFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'institutions.errors.invalid' };
  const { district, item, id, institutionId, action } = parsed.data;
  const s = await requireInstitutions(district, INST_PERMISSIONS.verify);
  let refused: string | null = null;
  try {
    await verifyItem(s.be, district, item, id, action);
  } catch (error) {
    refused = (failure(error).error ?? 'institutions.errors.unavailable').replace('institutions.errors.', '');
  }
  revalidatePath(`/d/${district}/institutions`, 'layout');
  const tab = item === 'registration' ? 'registrations' : 'overview';
  const base = recordPath(district, institutionId, tab);
  const sep = base.includes('?') ? '&' : '?';
  redirect(refused && errorParam(refused) ? `${base}${sep}error=${refused}` : `${base}${sep}done=${action}`);
}

export interface Option {
  id: string;
  label: string;
  hint?: string;
  type?: string;
  first?: boolean;
}

/** Villages of a mandal the user can reach (cascading geography dropdown). */
export async function villageOptionsAction(district: string, mandalId: string): Promise<Option[]> {
  if (!uuidSchema.safeParse(mandalId).success) return [];
  const s = await requireInstitutions(district);
  const rows = await districtGeo(s.be, district, mandalId);
  return rows.filter((r) => r.level === 'village').map((r) => ({ id: r.id, label: r.name_en, hint: r.name_te ?? undefined }));
}

/** Valid parents for a type in this district, those containing the chosen place first. */
export async function parentOptionsAction(district: string, type: string, geoUnitId: string | null): Promise<Option[]> {
  if (!/^[a-z][a-z0-9_]*$/.test(type)) return [];
  const s = await requireInstitutions(district);
  const rows = await parentOptions(s.be, district, type, geoUnitId && uuidSchema.safeParse(geoUnitId).success ? geoUnitId : null);
  return rows.map((r) => ({
    id: r.id,
    label: `${r.name_en}${r.official_code ? ` (${r.official_code})` : ''}`,
    hint: r.place_en ?? undefined,
    type: r.type_code,
    first: r.contains_place,
  }));
}
