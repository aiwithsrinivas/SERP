'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError, type SavedItem } from '@serp/db';
import type { z } from 'zod';
import {
  fieldErrors, figureFormSchema, formObject, officeFormSchema, pageFormSchema, personFormSchema, postFormSchema, safeWebsitePath,
  siteNameSchema, siteSettingSchema, transitionFormSchema, websiteErrorKey, withdrawFigureSchema,
} from '@/lib/website-forms';
import type { Backend } from '@/server/backend';
import {
  publishFigure, requireWebsite, saveOffice, savePage, savePerson, savePost, saveSetting, saveSiteName, transition, withdrawFigure,
} from '@/server/website';

/**
 * Website Manager server actions. Each one validates with Zod, re-checks the district and the section permission on
 * the server, and calls one portal.website_* function; the database decides (RLS + workflow guard) and its refusal is
 * shown as a plain message, never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface WebsiteFormState {
  error?: string;
  fields?: Record<string, string>;
  done?: string;
}

const failure = (error: unknown): WebsiteFormState => ({
  error: error instanceof RpcError ? websiteErrorKey(error.code, error.message) : 'website.errors.unavailable',
});

type Section = 'offices' | 'people' | 'updates' | 'pages';

async function saveItem<S extends z.ZodType<{ district: string }>>(
  schema: S, section: Section, formData: FormData, save: (be: Backend, input: z.infer<S>) => Promise<SavedItem>,
): Promise<WebsiteFormState> {
  const parsed = schema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireWebsite(input.district);
  let saved: SavedItem;
  try {
    saved = await save(s.be, input);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${input.district}/website`, 'layout');
  redirect(`/d/${input.district}/website/${section}/${saved.saved_id}?saved=${saved.saved_status}`);
}

export async function saveOfficeAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  return saveItem(officeFormSchema, 'offices', formData, saveOffice);
}

export async function savePersonAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  return saveItem(personFormSchema, 'people', formData, savePerson);
}

export async function savePostAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  return saveItem(postFormSchema, 'updates', formData, savePost);
}

export async function savePageAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  return saveItem(pageFormSchema, 'pages', formData, savePage);
}

export async function transitionAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const parsed = transitionFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const { district, itemType, id, action, note, back } = parsed.data;
  const s = await requireWebsite(district);
  const target = safeWebsitePath(district, back);
  let refused: string | null = null;
  try {
    await transition(s.be, district, itemType, id, action, note);
  } catch (error) {
    // The item may have left this list (e.g. sent back meanwhile), so the message is shown by the page, not the row.
    refused = (failure(error).error ?? 'website.errors.unavailable').replace('website.errors.', '');
  }
  revalidatePath(`/d/${district}/website`, 'layout');
  redirect(refused ? `${target}?error=${refused}` : `${target}?done=${action}`);
}

export async function publishFigureAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const parsed = figureFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const s = await requireWebsite(parsed.data.district);
  try {
    await publishFigure(s.be, parsed.data);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${parsed.data.district}/website`, 'layout');
  redirect(`/d/${parsed.data.district}/website/figures?done=published`);
}

export async function withdrawFigureAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const parsed = withdrawFigureSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const s = await requireWebsite(parsed.data.district);
  try {
    await withdrawFigure(s.be, parsed.data.district, parsed.data.id, parsed.data.reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${parsed.data.district}/website`, 'layout');
  redirect(`/d/${parsed.data.district}/website/figures?done=withdrawn`);
}

export async function saveSiteNameAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const parsed = siteNameSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const s = await requireWebsite(parsed.data.district);
  try {
    await saveSiteName(s.be, parsed.data.district, parsed.data.nameTe);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${parsed.data.district}`, 'layout');
  return { done: 'website.site.saved' };
}

export async function saveSettingAction(_prev: WebsiteFormState, formData: FormData): Promise<WebsiteFormState> {
  const parsed = siteSettingSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'website.errors.invalid', fields: fieldErrors(parsed.error) };
  const s = await requireWebsite(parsed.data.district);
  try {
    await saveSetting(s.be, parsed.data.district, parsed.data.key, parsed.data.value);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${parsed.data.district}/website`, 'layout');
  return { done: 'website.site.saved' };
}
