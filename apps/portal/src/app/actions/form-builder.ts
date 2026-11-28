'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { RpcError } from '@serp/db';
import { formBuilderErrorKey, removedFromRefusal, starterDefinition } from '@serp/db/form-builder';
import {
  activeSchema, draftSchema, formBuilderFieldErrors, formFields, headerSchema, newFormSchema, newVersionSchema, versionActionSchema,
} from '@/lib/form-builder-forms';
import {
  createForm, discardDraft, newVersion, publishVersion, requireForms, retireVersion, saveDraft, saveFormHeader, setFormActive,
} from '@/server/form-builder';

/**
 * Forms screens server actions (form builder; DATABASE_DESIGN §7.4.1). Each validates with Zod, re-checks the district
 * and the section permission on the server and calls one portal.form_* function; the database decides (RLS,
 * authz.can_manage_forms, the version guard, config.form_definition_problem) and its refusal is shown as a plain message.
 * The database's own words for a refused definition are passed as `detail` (they name the question).
 */
export interface FormBuilderState {
  error?: string;
  detail?: string;
  fields?: Record<string, string>;
  done?: string;
  /** The draft's row_version after a save (the builder keeps saving with it). */
  rowVersion?: number;
  /** Fields with answers that a publish would drop (asks for a confirmation). */
  removed?: string[];
  at?: number;
}

const base = (district: string) => `/d/${district}/forms`;
const formPath = (district: string, key: string) => `${base(district)}/${encodeURIComponent(key)}`;

function failure(error: unknown, extra: Partial<FormBuilderState> = {}): FormBuilderState {
  if (!(error instanceof RpcError)) return { at: Date.now(), error: 'formBuilder.errors.unavailable', ...extra };
  const key = formBuilderErrorKey(error.code, error.message);
  const detail = key === 'formBuilder.errors.invalid' || key === 'formBuilder.errors.telugu_missing'
    ? error.message.replace(/^.*?forms: /, '').slice(0, 300) : undefined;
  return {
    at: Date.now(), error: key, ...(detail ? { detail } : {}),
    ...(key === 'formBuilder.errors.confirm_removed' ? { removed: removedFromRefusal(error.message) } : {}), ...extra,
  };
}

export async function createFormAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = newFormSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.check', fields: formBuilderFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireForms(f.district);
  const [en, te] = await Promise.all([
    getTranslations({ locale: 'en', namespace: 'formBuilder.starter' }), getTranslations({ locale: 'te', namespace: 'formBuilder.starter' }),
  ]);
  const definition = starterDefinition({ section: { en: en('section'), te: te('section') }, question: { en: en('question'), te: te('question') } });
  let key: string;
  try {
    key = await createForm(s.be, {
      district: f.district, scope: f.scope, name: f.name, purpose: f.purpose, titleEn: f.titleEn, titleTe: f.titleTe,
      descriptionEn: f.descriptionEn, descriptionTe: f.descriptionTe, readPermission: f.readPermission, submitPermission: f.submitPermission,
      definition,
    });
  } catch (error) {
    const out = failure(error);
    return out.error === 'formBuilder.errors.name_taken' ? { ...out, fields: { name: 'formBuilder.validation.nameTaken' } } : out;
  }
  revalidatePath(base(f.district));
  redirect(`${formPath(f.district, key)}/build`);
}

export async function saveHeaderAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = headerSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.check', fields: formBuilderFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireForms(f.district);
  try {
    await saveFormHeader(s.be, f.district, f.key, f.rowVersion, { titleEn: f.titleEn, titleTe: f.titleTe, descriptionEn: f.descriptionEn, descriptionTe: f.descriptionTe });
  } catch (error) {
    return failure(error);
  }
  revalidatePath(formPath(f.district, f.key));
  return { at: Date.now(), done: 'formBuilder.done.header' };
}

/** Saves the draft; with intent=publish it then publishes it (with the confirmation of removed answered fields). */
export async function saveDraftAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = draftSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.check', fields: formBuilderFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireForms(f.district);
  let rowVersion: number;
  try {
    rowVersion = await saveDraft(s.be, f.district, f.versionId, f.rowVersion, f.definition, f.changeNote);
  } catch (error) {
    return failure(error);
  }
  if (f.intent === 'save') {
    revalidatePath(formPath(f.district, f.key));
    return { at: Date.now(), done: 'formBuilder.done.saved', rowVersion };
  }
  let version: number;
  try {
    version = (await publishVersion(s.be, f.district, f.versionId, rowVersion, f.confirmRemoved)).version;
  } catch (error) {
    return failure(error, { rowVersion });
  }
  revalidatePath(base(f.district));
  revalidatePath(`/d/${f.district}/field`, 'layout');
  redirect(`${formPath(f.district, f.key)}?done=published&v=${version}`);
}

export async function newVersionAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = newVersionSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.invalid' };
  const f = parsed.data;
  const s = await requireForms(f.district);
  try {
    await newVersion(s.be, f.district, f.key, f.changeNote);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(formPath(f.district, f.key));
  redirect(`${formPath(f.district, f.key)}/build`);
}

export async function retireVersionAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = versionActionSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.invalid' };
  const f = parsed.data;
  const s = await requireForms(f.district);
  try {
    await retireVersion(s.be, f.district, f.versionId, f.rowVersion);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(formPath(f.district, f.key));
  revalidatePath(`/d/${f.district}/field`, 'layout');
  return { at: Date.now(), done: 'formBuilder.done.retired' };
}

export async function discardDraftAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = versionActionSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.invalid' };
  const f = parsed.data;
  const s = await requireForms(f.district);
  try {
    await discardDraft(s.be, f.district, f.versionId, f.rowVersion);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district));
  redirect(`${formPath(f.district, f.key)}?done=discarded`);
}

export async function setActiveAction(_prev: FormBuilderState, formData: FormData): Promise<FormBuilderState> {
  const parsed = activeSchema.safeParse(formFields(formData));
  if (!parsed.success) return { at: Date.now(), error: 'formBuilder.errors.invalid' };
  const f = parsed.data;
  const s = await requireForms(f.district);
  try {
    await setFormActive(s.be, f.district, f.key, f.rowVersion, f.active);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district));
  revalidatePath(formPath(f.district, f.key));
  revalidatePath(`/d/${f.district}/field`, 'layout');
  return { at: Date.now(), done: f.active ? 'formBuilder.done.on' : 'formBuilder.done.off' };
}
