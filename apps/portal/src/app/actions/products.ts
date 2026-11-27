'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { districtCodeSchema } from '@serp/auth';
import { RpcError, type SavedItem } from '@serp/db';
import { productErrorKey, productFormSchema } from '@/lib/product-forms';
import { fieldErrors, formObject, websiteErrorKey } from '@/lib/website-forms';
import { productCategories, saveProduct } from '@/server/products';
import { requireWebsite } from '@/server/website';
import type { WebsiteFormState } from './website';

/**
 * Save a product (Website Manager "Products", DATABASE_DESIGN §10.3). Validates with Zod against the district's configured
 * categories, re-checks the district and the section permission on the server and calls portal.product_save; the
 * database decides (RLS + workflow guard + rule triggers) and its refusal is shown as a plain message, never the SQL text.
 * Workflow steps go through the shared transitionAction (item type `product`).
 */
export async function saveProductAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const raw = formObject(formData);
  const district = districtCodeSchema.safeParse(raw.district);
  if (!district.success) return { error: 'website.errors.invalid' };
  const s = await requireWebsite(district.data);
  const categories = await productCategories(s.be, district.data);
  const parsed = productFormSchema(categories.map((c) => c.key)).safeParse(raw);
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  let saved: SavedItem;
  try {
    saved = await saveProduct(s.be, parsed.data);
  } catch (error) {
    return {
      error: error instanceof RpcError
        ? productErrorKey(error.code, error.message) ?? websiteErrorKey(error.code, error.message)
        : 'website.errors.unavailable',
    };
  }
  revalidatePath(`/d/${district.data}/website`, 'layout');
  redirect(`/d/${district.data}/website/products/${saved.saved_id}?saved=${saved.saved_status}`);
}
