import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  formCheckSchema, formDetailSchema, formListRowSchema, formOptionsSchema, formPublishSchema,
  type FormCheck, type FormDetail, type FormListRow, type FormOptions,
} from '@serp/db/form-builder';
import type { FormDefinition } from '@serp/db/forms';
import { permissionOf } from '@/lib/nav';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * The Forms screens (form builder; DATABASE_DESIGN §7.4.1): typed calls of the portal.form_* functions. Results are
 * validated with Zod; the database decides who may read and change which form (RLS + authz.can_manage_forms) and checks
 * every definition again (config.form_definition_problem).
 */

/** `/d/[district]/forms/…`: the district must be the user's and the user needs the Forms permission (manifest nav item). */
export async function requireForms(district: string): Promise<DistrictSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permissionOf('field.forms'))) forbidden();
  return session;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const formList = cache(async (be: Backend, district: string): Promise<FormListRow[]> =>
  formListRowSchema.array().parse(await be.rpc('form_list', { p_district_code: district })));

/** Uncached (server actions re-read the form before they act); pages use the cached formDetail. */
export async function loadForm(be: Backend, district: string, key: string): Promise<FormDetail | null> {
  const raw = await be.rpc('form_get', { p_district_code: district, p_key: key });
  return raw === null ? null : formDetailSchema.parse(raw);
}
export const formDetail = cache(loadForm);

export const formOptions = cache(async (be: Backend, district: string): Promise<FormOptions> =>
  formOptionsSchema.parse(await be.rpc('form_options', { p_district_code: district })));

export interface NewFormInput {
  district: string; scope: 'district' | 'state'; name: string; purpose: string; titleEn: string; titleTe: string | null;
  descriptionEn: string | null; descriptionTe: string | null; readPermission: string; submitPermission: string; definition: FormDefinition;
}

export async function createForm(be: Backend, f: NewFormInput): Promise<string> {
  return String(await be.rpc('form_save', {
    p_district_code: f.district, p_key: null, p_row_version: null, p_scope: f.scope, p_name: f.name, p_purpose: f.purpose,
    p_title_en: f.titleEn, p_title_te: f.titleTe, p_description_en: f.descriptionEn, p_description_te: f.descriptionTe,
    p_read_permission: f.readPermission, p_submit_permission: f.submitPermission, p_definition: JSON.stringify(f.definition),
  }));
}

export async function saveFormHeader(be: Backend, district: string, key: string, rowVersion: number,
  h: { titleEn: string; titleTe: string | null; descriptionEn: string | null; descriptionTe: string | null }): Promise<void> {
  await be.rpc('form_save', {
    p_district_code: district, p_key: key, p_row_version: s(rowVersion), p_scope: null, p_name: null, p_purpose: null,
    p_title_en: h.titleEn, p_title_te: h.titleTe, p_description_en: h.descriptionEn, p_description_te: h.descriptionTe,
    p_read_permission: null, p_submit_permission: null, p_definition: null,
  });
}

export async function newVersion(be: Backend, district: string, key: string, changeNote: string | null): Promise<string> {
  return String(await be.rpc('form_new_version', { p_district_code: district, p_key: key, p_change_note: changeNote }));
}

export async function saveDraft(be: Backend, district: string, versionId: string, rowVersion: number, definition: FormDefinition,
  changeNote: string | null): Promise<number> {
  return Number(await be.rpc('form_save_draft', {
    p_district_code: district, p_version_id: versionId, p_row_version: s(rowVersion), p_definition: JSON.stringify(definition),
    p_change_note: changeNote,
  }));
}

export async function checkForm(be: Backend, district: string, definition: unknown, answers: unknown, complete: boolean): Promise<FormCheck> {
  return formCheckSchema.parse(await be.rpc('form_check', {
    p_district_code: district, p_definition: JSON.stringify(definition), p_answers: JSON.stringify(answers), p_complete: s(complete),
  }));
}

export async function publishVersion(be: Backend, district: string, versionId: string, rowVersion: number, confirmRemoved: boolean): Promise<{ version: number; removed: string[] }> {
  return formPublishSchema.parse(await be.rpc('form_publish', {
    p_district_code: district, p_version_id: versionId, p_row_version: s(rowVersion), p_confirm_removed: s(confirmRemoved),
  }));
}

export async function retireVersion(be: Backend, district: string, versionId: string, rowVersion: number): Promise<void> {
  await be.rpc('form_retire', { p_district_code: district, p_version_id: versionId, p_row_version: s(rowVersion) });
}

export async function discardDraft(be: Backend, district: string, versionId: string, rowVersion: number): Promise<void> {
  await be.rpc('form_discard_draft', { p_district_code: district, p_version_id: versionId, p_row_version: s(rowVersion) });
}

export async function setFormActive(be: Backend, district: string, key: string, rowVersion: number, active: boolean): Promise<void> {
  await be.rpc('form_set_active', { p_district_code: district, p_key: key, p_row_version: s(rowVersion), p_active: s(active) });
}
