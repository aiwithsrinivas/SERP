'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { z } from 'zod';
import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { RpcError } from '@serp/db';
import { recycleErrorKey } from '@/lib/audit-view';
import { formFields } from '@/lib/settings-forms';
import { deleteProduct, purgeRecord, requireRecycleBin, restoreRecord } from '@/server/audit';
import { requireWebsite } from '@/server/website';

/**
 * Recycle bin server actions (DATABASE_DESIGN §11.2) and the Website Manager's "Delete" of a product draft. Each validates
 * with Zod, re-checks the district and the section permission on the server and calls one portal.* function; the database
 * decides (core.recycle.restore + delegation, the registry's restore permission, the table's RLS and guards, Super Admin for
 * a permanent deletion) and its refusal is shown as a plain message, never the SQL text.
 */
export interface RecycleFormState {
  error?: string;
  done?: string;
}

const table = z.string().regex(/^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$/);
const reason = z.string().trim().max(500).optional().transform((v) => (v ? v : null));

const restoreSchema = z.object({ district: districtCodeSchema, table, id: uuidSchema, reason });
const purgeSchema = z.object({ district: districtCodeSchema, table, id: uuidSchema, confirm: z.string().trim().min(1).max(20) });
const deleteSchema = z.object({ district: districtCodeSchema, id: uuidSchema, reason: z.string().trim().min(1).max(500) });

const failure = (error: unknown): RecycleFormState => ({
  error: `recycleBin.errors.${error instanceof RpcError ? recycleErrorKey(error.code, error.message) : 'unavailable'}`,
});

export async function restoreAction(_prev: RecycleFormState, formData: FormData): Promise<RecycleFormState> {
  const parsed = restoreSchema.safeParse(formFields(formData));
  if (!parsed.success) return { error: 'recycleBin.errors.invalid' };
  const f = parsed.data;
  const s = await requireRecycleBin(f.district);
  try {
    await restoreRecord(s.be, f.district, f.table, f.id, f.reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  redirect(`/d/${f.district}/recycle-bin?restored=1`);
}

export async function purgeAction(_prev: RecycleFormState, formData: FormData): Promise<RecycleFormState> {
  const parsed = purgeSchema.safeParse(formFields(formData));
  if (!parsed.success) return { error: 'recycleBin.errors.confirm' };
  const f = parsed.data;
  const s = await requireRecycleBin(f.district);
  try {
    await purgeRecord(s.be, f.district, f.table, f.id, f.confirm);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  redirect(`/d/${f.district}/recycle-bin?purged=1`);
}

/** "Delete" on a product page: a draft or withdrawn product goes to the recycle bin (portal.product_delete). */
export async function deleteProductAction(_prev: RecycleFormState, formData: FormData): Promise<RecycleFormState> {
  const parsed = deleteSchema.safeParse(formFields(formData));
  if (!parsed.success) return { error: 'recycleBin.errors.reason' };
  const f = parsed.data;
  const s = await requireWebsite(f.district);
  try {
    await deleteProduct(s.be, f.district, f.id, f.reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}/website`, 'layout');
  redirect(`/d/${f.district}/website/products?deleted=1`);
}
