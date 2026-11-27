'use server';

import { createHash } from 'node:crypto';
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { answerErrors, cleanAnswers, parseAnswerRefusal, type FormDefinition } from '@serp/db/forms';
import { sniffEvidenceType, stripMetadata } from '@/lib/evidence-file';
import {
  evidenceFormSchema, fieldErrorKey, fieldFieldErrors, formObject, linksFormSchema, reportFormSchema, reviewFormSchema, safeFieldPath,
  todayIST, visitFormSchema,
} from '@/lib/field-forms';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import {
  addEvidence, confirmEvidence, fieldForms, reportDetail, requireField, reviewReport, saveReport, saveVisit, setLinks,
} from '@/server/field';

/**
 * Field server actions. Each one validates with Zod (answers with the definition's own rules, @serp/db/forms), re-checks
 * the district and the permission on the server and calls one portal.field_* function; the database decides (RLS + the
 * field guards) and its refusal is shown as a plain message, never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface FieldFormState {
  error?: string;
  /** Input name -> i18n key; answers use their field key. */
  fields?: Record<string, string>;
}

const failure = (error: unknown): FieldFormState => {
  if (error instanceof RpcError) {
    const refused = parseAnswerRefusal(error.message);
    if (refused) return { error: 'field.errors.answers', fields: { [refused.key]: `forms.errors.${refused.code}` } };
    return { error: fieldErrorKey(error.code, error.message) };
  }
  return { error: 'field.errors.unavailable' };
};
const refresh = (district: string) => revalidatePath(`/d/${district}/field`, 'layout');
const root = (d: string) => `/d/${d}/field`;

export async function saveVisitAction(_prev: FieldFormState, formData: FormData): Promise<FieldFormState> {
  const parsed = visitFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'field.errors.check', fields: fieldFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireField(f.district, FIELD_PERMISSIONS.visitCreate);
  let id: string;
  try {
    id = await saveVisit(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${root(f.district)}/visits/${id}?done=saved`);
}

export async function saveReportAction(_prev: FieldFormState, formData: FormData): Promise<FieldFormState> {
  const parsed = reportFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'field.errors.check', fields: fieldFieldErrors(parsed.error) };
  const f = parsed.data;
  const submit = f.intent === 'submit';
  const s = await requireField(f.district, FIELD_PERMISSIONS.reportCreate);
  let definition: FormDefinition | undefined;
  if (f.id) definition = (await reportDetail(s.be, f.district, f.id))?.definition;
  else definition = (await fieldForms(s.be, f.district)).find((x) => x.version_id === f.formVersionId)?.definition;
  if (!definition) return { error: 'field.errors.not_found' };
  const answers = cleanAnswers(definition, f.answers);
  const errors = answerErrors(definition, answers, submit, todayIST());
  if (Object.keys(errors).length > 0) {
    return { error: 'field.errors.answers', fields: Object.fromEntries(Object.entries(errors).map(([k, c]) => [k, `forms.errors.${c}`])) };
  }
  let id: string;
  try {
    id = (await saveReport(s.be, f, answers, submit)).report_id;
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${root(f.district)}/reports/${id}?done=${submit ? 'sent' : 'saved'}`);
}

export async function reviewReportAction(_prev: FieldFormState, formData: FormData): Promise<FieldFormState> {
  const parsed = reviewFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'field.errors.check', fields: fieldFieldErrors(parsed.error) };
  const { district, id, decision, note } = parsed.data;
  const s = await requireField(district, FIELD_PERMISSIONS.reportVerify);
  try {
    await reviewReport(s.be, district, id, decision, note);
  } catch (error) {
    return failure(error);
  }
  refresh(district);
  redirect(`${root(district)}/reports/${id}?done=${decision === 'accept' ? 'accepted' : 'returned'}`);
}

export async function setLinksAction(_prev: FieldFormState, formData: FormData): Promise<FieldFormState> {
  const parsed = linksFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'field.errors.check' };
  const { district, id } = parsed.data;
  const linked = formData.getAll('linked').filter((v): v is string => typeof v === 'string' && /^[0-9a-f-]{36}$/i.test(v)).slice(0, 500);
  const s = await requireField(district, FIELD_PERMISSIONS.reportCreate);
  try {
    await setLinks(s.be, district, id, [...new Set(linked)]);
  } catch (error) {
    return failure(error);
  }
  refresh(district);
  redirect(`${root(district)}/reports/${id}?done=linked`);
}

export async function addEvidenceAction(_prev: FieldFormState, formData: FormData): Promise<FieldFormState> {
  const parsed = evidenceFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'field.errors.check', fields: fieldFieldErrors(parsed.error) };
  const f = parsed.data;
  const file = formData.get('file');
  if (!(file instanceof File) || file.size === 0) return { error: 'field.errors.check', fields: { file: 'field.validation.fileRequired' } };
  const s = await requireField(f.district, FIELD_PERMISSIONS.evidenceCreate);
  // Checked before reading the whole file, then again by the database on the stored size.
  if (file.size > s.overview.max_evidence_bytes) return { error: 'field.errors.too_large', fields: { file: 'field.validation.tooLarge' } };
  const raw = new Uint8Array(await file.arrayBuffer());
  const mime = sniffEvidenceType(raw);
  if (!mime) return { error: 'field.errors.file_type', fields: { file: 'field.validation.fileType' } };
  let bytes: Uint8Array;
  try {
    bytes = stripMetadata(mime, raw);
  } catch {
    return { error: 'field.errors.file_type', fields: { file: 'field.validation.fileBroken' } };
  }
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  const back = f.reportId ? `${root(f.district)}/reports/${f.reportId}` : `${root(f.district)}/visits/${f.visitId}`;
  try {
    const added = await addEvidence(s.be, {
      district: f.district, visitId: f.visitId, reportId: f.reportId, mime, bytes: bytes.length, sha256, caption: f.caption,
      capturedAt: file.lastModified ? new Date(file.lastModified).toISOString() : null, clientUuid: f.clientUuid,
    });
    if (!added.stored) {
      // A retry (same client_uuid) may find the bytes already there: then only the confirmation is missing.
      await s.be.files.upload(added.storage_bucket, added.storage_path, bytes, mime).catch((error: unknown) => {
        if (!added.duplicate) throw error;
      });
      await confirmEvidence(s.be, f.district, added.evidence_id);
    }
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${safeFieldPath(f.district, back)}?done=file`);
}
