'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import {
  assignmentFormSchema, delayFormSchema, detailsFromForm, endLinkSchema, eventFormSchema, formObject, linkFormSchema, projErrorKey,
  projFieldErrors, projectFormSchema, reviewFormSchema, safeProjPath, unitFormSchema, unitTemplateErrors,
} from '@/lib/projects-forms';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import {
  addLink, endLink, oneProject, projTypes, recordEvent, requireProjects, reviewEvent, saveAssignment, saveProject, saveUnit, setDelayReason,
} from '@/server/projects';

/**
 * Project-spine server actions. Each one validates with Zod, re-checks the district and the permission on the server and
 * calls one portal.proj_* function; the database decides (RLS + the spine's guards) and its refusal is shown as a plain
 * message, never the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface ProjFormState {
  error?: string;
  fields?: Record<string, string>;
}

const failure = (error: unknown): ProjFormState => ({
  error: error instanceof RpcError ? projErrorKey(error.code, error.message) : 'projects.errors.unavailable',
});
const refresh = (district: string) => {
  revalidatePath(`/d/${district}/projects`, 'layout');
  revalidatePath(`/d/${district}/entrepreneurs`, 'layout');
};
const projectPath = (d: string, id: string) => `/d/${d}/projects/${id}`;

export async function saveProjectAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const raw = formObject(formData);
  const parsed = projectFormSchema.safeParse(raw);
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireProjects(f.district, f.id ? PROJ_PERMISSIONS.update : PROJ_PERMISSIONS.create);
  // District fields are checked against the template the project pins (new: the chosen type; edit: the project's).
  const template = f.id
    ? (await oneProject(s.be, f.district, f.id))?.template
    : (await projTypes(s.be, f.district)).find((t) => t.id === f.projectTypeId)?.template;
  if (!template) return { error: 'projects.errors.not_found' };
  const { details, errors } = detailsFromForm(template, raw);
  if (Object.keys(errors).length > 0) return { error: 'projects.errors.check', fields: errors };
  let id: string;
  try {
    id = await saveProject(s.be, f, details);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${projectPath(f.district, id)}?saved=1`);
}

export async function saveUnitAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = unitFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireProjects(f.district, f.id ? PROJ_PERMISSIONS.unitUpdate : PROJ_PERMISSIONS.unitCreate);
  const project = await oneProject(s.be, f.district, f.projectId);
  if (!project) return { error: 'projects.errors.not_found' };
  const errors = unitTemplateErrors(project.template, f);
  if (Object.keys(errors).length > 0) return { error: 'projects.errors.check', fields: errors };
  let id: string;
  try {
    id = await saveUnit(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(f.returnTo === 'entrepreneurs'
    ? `/d/${f.district}/entrepreneurs/${id}?saved=1`
    : `${projectPath(f.district, f.projectId)}/units/${id}?saved=1`);
}

export async function recordEventAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = eventFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireProjects(f.district, PROJ_PERMISSIONS.eventCreate);
  let state: string;
  try {
    state = (await recordEvent(s.be, f)).review_state;
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  const done = state === 'pending' ? 'pending' : 'recorded';
  if (f.returnTo === 'entrepreneur' && f.unitId) redirect(`/d/${f.district}/entrepreneurs/${f.unitId}?done=${done}`);
  if (f.returnTo === 'unit' && f.unitId) redirect(`${projectPath(f.district, f.projectId)}/units/${f.unitId}?done=${done}`);
  redirect(`${projectPath(f.district, f.projectId)}/timeline?done=${done}`);
}

export async function reviewEventAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = reviewFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const { district, id, decision, note, back } = parsed.data;
  const s = await requireProjects(district, PROJ_PERMISSIONS.eventReview);
  try {
    await reviewEvent(s.be, district, id, decision, note);
  } catch (error) {
    return failure(error);
  }
  refresh(district);
  redirect(`${safeProjPath(district, back)}?done=${decision === 'accept' ? 'accepted' : 'returned'}`);
}

export async function setDelayReasonAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = delayFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const { district, milestoneId, reasonCode, note, back } = parsed.data;
  const s = await requireProjects(district);
  try {
    await setDelayReason(s.be, district, milestoneId, reasonCode, note);
  } catch (error) {
    return failure(error);
  }
  refresh(district);
  redirect(`${safeProjPath(district, back)}?saved=1`);
}

export async function saveAssignmentAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = assignmentFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireProjects(f.district, PROJ_PERMISSIONS.update);
  try {
    await saveAssignment(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(`${projectPath(f.district, f.projectId)}/team?saved=1`);
}

export async function addLinkAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = linkFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check', fields: projFieldErrors(parsed.error) };
  const f = parsed.data;
  const s = await requireProjects(f.district, f.unitId ? PROJ_PERMISSIONS.unitUpdate : PROJ_PERMISSIONS.update);
  try {
    await addLink(s.be, f);
  } catch (error) {
    return failure(error);
  }
  refresh(f.district);
  redirect(f.unitId ? `${projectPath(f.district, f.projectId)}/units/${f.unitId}?saved=1` : `${projectPath(f.district, f.projectId)}/links?saved=1`);
}

export async function endLinkAction(_prev: ProjFormState, formData: FormData): Promise<ProjFormState> {
  const parsed = endLinkSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'projects.errors.check' };
  const { district, id, back } = parsed.data;
  const s = await requireProjects(district);
  try {
    await endLink(s.be, district, id);
  } catch (error) {
    return failure(error);
  }
  refresh(district);
  redirect(`${safeProjPath(district, back)}?done=ended`);
}
