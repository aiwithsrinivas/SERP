'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { canAdd, widgetProblem } from '@serp/db/dashboard-design';
import {
  designErrorKey, discardSchema, draftOf, draftSchema, moveSchema, parseWidgetForm, problemField, publishSchema, removeSchema,
  restoreSchema, sizeSchema, variantSchema,
} from '@/lib/dashboard-design-forms';
import { formFields } from '@/lib/settings-forms';
import { indicators, programmes } from '@/server/dashboard';
import {
  addWidget, createVariant, designCatalogue, designWidgets, discardDraft, moveWidget, publishVersion, removeWidget, requireDesigner,
  restoreVersion, startDraft, updateWidget,
} from '@/server/dashboard-design';

/**
 * Dashboard designer server actions (DATABASE_DESIGN §14.1.5). Each validates with Zod (widgets also against the catalogue
 * and the registries), re-checks the district and the designer permission on the server and calls one
 * portal.dashboard_design_* function; the database decides (authz.can_design_dashboard, the guards) and a refusal is shown
 * as a plain message, never the SQL text. Successful steps redirect to the designer, so the page and its live preview are
 * drawn again from the database.
 */
export interface DesignFormState {
  error?: string;
  fields?: Record<string, string>;
  at?: number;
}

const failure = (error: unknown): DesignFormState => ({
  at: Date.now(),
  error: error instanceof RpcError ? designErrorKey(error.code, error.message) : 'dashboardDesigner.errors.unavailable',
});
const invalid = (fields?: Record<string, string>): DesignFormState => ({ at: Date.now(), error: 'dashboardDesigner.errors.invalid', ...(fields ? { fields } : {}) });
const base = (district: string) => `/d/${district}/dashboards`;
const designer = (district: string, layoutId: string, done?: string) => `${base(district)}/${layoutId}${done ? `?done=${done}` : ''}`;

export async function createVariantAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = variantSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  let layoutId: string;
  try {
    layoutId = await createVariant(s.be, f.district, f.dashboardKey);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(designer(f.district, layoutId, 'variant'));
}

export async function startDraftAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = draftSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await startDraft(s.be, f.district, f.layoutId);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(designer(f.district, f.layoutId, 'draft'));
}

/** Add a widget (no widgetId) or save the settings of one (widgetId + rowVersion). */
export async function saveWidgetAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const district = formFields(formData).district ?? '';
  const s = await requireDesigner(district);
  const edit = typeof formData.get('widgetId') === 'string' && formData.get('widgetId') !== '';
  let catalogue, registry, progs;
  try {
    [catalogue, registry, progs] = await Promise.all([designCatalogue(s.be), indicators(s.be), programmes(s.be)]);
  } catch (error) {
    return failure(error);
  }
  const kind = catalogue.find((k) => k.code === formData.get('kind'));
  const parsed = parseWidgetForm(formData, kind, edit);
  if (!parsed.ok) return invalid(parsed.fields);
  const f = parsed.form;
  const problem = widgetProblem(draftOf(f, kind), kind, {
    indicators: new Map(registry.map((i) => [i.code, i])), programmes: progs,
  });
  if (problem) return { at: Date.now(), error: 'dashboardDesigner.errors.invalid', fields: { [problemField(problem)]: `dashboardDesigner.problems.${problem}` } };
  let widgetId: string;
  try {
    if (parsed.edit) {
      await updateWidget(s.be, { ...f, ...parsed.edit });
      widgetId = parsed.edit.widgetId;
    } else {
      const limit = kind ? canAdd(kind, await designWidgets(s.be, f.district, f.versionId)) : 'kind';
      if (limit) return { at: Date.now(), error: `dashboardDesigner.problems.${limit}` };
      widgetId = await addWidget(s.be, f);
    }
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(`${designer(f.district, f.layoutId)}?done=${parsed.edit ? 'saved' : 'added'}&w=${widgetId}#dd-widget-${widgetId}`);
}

export async function moveWidgetAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = moveSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await moveWidget(s.be, f.district, f.widgetId, f.direction);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(`${designer(f.district, f.layoutId)}?done=moved#dd-widget-${f.widgetId}`);
}

export async function resizeWidgetAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = sizeSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    const all = await designWidgets(s.be, f.district, f.versionId);
    const w = all.find((x) => x.id === f.widgetId);
    if (!w) return { at: Date.now(), error: 'dashboardDesigner.errors.not_found' };
    await updateWidget(s.be, {
      district: f.district, layoutId: f.layoutId, versionId: f.versionId, kind: w.kind, size: f.size,
      indicatorCode: w.indicator_code, ofIndicatorCode: w.of_indicator_code, subIndicatorCodes: w.sub_indicator_codes,
      programmeCode: w.programme_code, settings: w.settings, titleEn: w.title_en, titleTe: w.title_te, bodyEn: w.body_en, bodyTe: w.body_te,
      widgetId: w.id, rowVersion: w.row_version,
    });
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(`${designer(f.district, f.layoutId)}?done=resized#dd-widget-${f.widgetId}`);
}

export async function removeWidgetAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = removeSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await removeWidget(s.be, f.district, f.widgetId);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(designer(f.district, f.layoutId, 'removed'));
}

export async function publishAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = publishSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid({ note: 'dashboardDesigner.validation.note' });
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await publishVersion(s.be, f.district, f.versionId, f.rowVersion, f.note);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  redirect(designer(f.district, f.layoutId, 'published'));
}

export async function restoreAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = restoreSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await restoreVersion(s.be, f.district, f.versionId);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${f.district}`, 'layout');
  redirect(designer(f.district, f.layoutId, 'restored'));
}

export async function discardAction(_prev: DesignFormState, formData: FormData): Promise<DesignFormState> {
  const parsed = discardSchema.safeParse(formFields(formData));
  if (!parsed.success) return invalid();
  const f = parsed.data;
  const s = await requireDesigner(f.district);
  try {
    await discardDraft(s.be, f.district, f.versionId, f.rowVersion);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(base(f.district), 'layout');
  redirect(designer(f.district, f.layoutId, 'discarded'));
}
