import 'server-only';
import { cache } from 'react';
import { historyRowSchema, queueRowSchema, savedItemSchema, type HistoryRow, type QueueRow, type SavedItem } from '@serp/db';
import {
  productCategorySchema, productCountSchema, productItemSchema, type ProductCategory, type ProductItem,
} from '@serp/db/products';
import type { ProductForm } from '@/lib/product-forms';
import type { Backend } from './backend';

/**
 * Product catalogue data access (DATABASE_DESIGN §10.3): typed calls of the portal.product_* functions, validated with
 * Zod. RLS and the workflow guard in the database decide every row and every step.
 */
const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const productCategories = cache(async (be: Backend, district: string): Promise<ProductCategory[]> =>
  productCategorySchema.array().parse(await be.rpc('product_categories', { p_district_code: district })));

export async function productCounts(be: Backend, district: string) {
  return productCountSchema.array().parse(await be.rpc('product_counts', { p_district_code: district }));
}

export async function listProducts(be: Backend, district: string, id: string | null = null): Promise<ProductItem[]> {
  return productItemSchema.array().parse(await be.rpc('products', { p_district_code: district, p_id: id }));
}

export async function productQueue(be: Backend, district: string): Promise<QueueRow[]> {
  return queueRowSchema.array().parse(await be.rpc('product_queue', { p_district_code: district }));
}

export async function productHistory(be: Backend, district: string, id: string): Promise<HistoryRow[]> {
  return historyRowSchema.array().parse(await be.rpc('product_history', { p_district_code: district, p_id: id }));
}

export async function productTransition(be: Backend, district: string, id: string, action: string, note: string | null): Promise<string> {
  return String(await be.rpc('product_transition', { p_district_code: district, p_id: id, p_action: action, p_note: note }));
}

export async function saveProduct(be: Backend, f: ProductForm): Promise<SavedItem> {
  const rows = await be.rpc('product_save', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_slug: f.slug, p_category: f.category, p_name_en: f.nameEn,
    p_name_te: f.nameTe, p_te_working: s(f.teWorking), p_description_en: f.descriptionEn, p_description_te: f.descriptionTe,
    p_unit_en: f.unitEn, p_unit_te: f.unitTe, p_price_inr: s(f.price), p_min_order_en: f.minOrderEn, p_min_order_te: f.minOrderTe,
    p_availability_en: f.availabilityEn, p_availability_te: f.availabilityTe, p_producer_type: f.producerType,
    p_producer_institution_id: f.producerInstitutionId, p_consent_recorded_on: f.consentOn, p_note_en: f.noteEn, p_note_te: f.noteTe,
    p_sort_order: s(f.sortOrder), p_submit: s(f.intent),
  });
  return savedItemSchema.array().length(1).parse(rows)[0]!;
}
