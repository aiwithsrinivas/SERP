import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  designWidgetSchema, layoutDetailSchema, overviewRowSchema, previewSchema, widgetKindSchema,
  type DesignWidget, type LayoutDetail, type OverviewRow, type Preview, type WidgetKindDef,
} from '@serp/db/dashboard-design';
import { permissionOf } from '@/lib/nav';
import type { WidgetForm } from '@/lib/dashboard-design-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Dashboard designer data access (DATABASE_DESIGN §14.1.5): typed calls of the portal.dashboard_design_* functions,
 * validated with Zod. Whether a layout may be changed is the database's answer (authz.can_design_dashboard: the
 * permission plus the delegated dashboard.customise); this module never decides it.
 */

/** `/d/[district]/dashboards/…`: the district must be the user's, with the designer's permission (manifest). */
export async function requireDesigner(district: string): Promise<DistrictSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permissionOf('dashboard.designer'))) forbidden();
  return session;
}

export const designCatalogue = cache(async (be: Backend): Promise<WidgetKindDef[]> =>
  widgetKindSchema.array().parse(await be.rpc('dashboard_design_catalogue', {})));

export const designOverview = cache(async (be: Backend, district: string): Promise<OverviewRow[]> =>
  overviewRowSchema.array().parse(await be.rpc('dashboard_design_overview', { p_district_code: district })));

export async function designLayout(be: Backend, district: string, layoutId: string): Promise<LayoutDetail | null> {
  return layoutDetailSchema.parse(await be.rpc('dashboard_design_layout', { p_district_code: district, p_layout_id: layoutId }));
}

export async function designWidgets(be: Backend, district: string, versionId: string): Promise<DesignWidget[]> {
  return designWidgetSchema.array().parse(await be.rpc('dashboard_design_widgets', { p_district_code: district, p_version_id: versionId }));
}

export async function designPreview(be: Backend, district: string, versionId: string): Promise<Preview> {
  return previewSchema.parse(await be.rpc('dashboard_design_preview', { p_district_code: district, p_version_id: versionId }));
}

export async function createVariant(be: Backend, district: string, dashboardKey: string): Promise<string> {
  return String(await be.rpc('dashboard_design_create_variant', { p_district_code: district, p_dashboard_key: dashboardKey }));
}

export async function startDraft(be: Backend, district: string, layoutId: string): Promise<string> {
  return String(await be.rpc('dashboard_design_start_draft', { p_district_code: district, p_layout_id: layoutId }));
}

const widgetArgs = (f: WidgetForm) => ({
  p_size: f.size, p_indicator_code: f.indicatorCode, p_of_indicator_code: f.ofIndicatorCode,
  p_sub_indicator_codes: JSON.stringify(f.subIndicatorCodes), p_programme_code: f.programmeCode, p_settings: JSON.stringify(f.settings),
  p_title_en: f.titleEn, p_title_te: f.titleTe, p_body_en: f.bodyEn, p_body_te: f.bodyTe,
});

export async function addWidget(be: Backend, f: WidgetForm): Promise<string> {
  return String(await be.rpc('dashboard_design_add_widget', { p_district_code: f.district, p_version_id: f.versionId, p_kind: f.kind, ...widgetArgs(f) }));
}

export async function updateWidget(be: Backend, f: WidgetForm & { widgetId: string; rowVersion: number }): Promise<number> {
  return Number(await be.rpc('dashboard_design_update_widget', {
    p_district_code: f.district, p_widget_id: f.widgetId, p_row_version: String(f.rowVersion), ...widgetArgs(f),
  }));
}

export async function moveWidget(be: Backend, district: string, widgetId: string, direction: 'up' | 'down'): Promise<void> {
  await be.rpc('dashboard_design_move_widget', { p_district_code: district, p_widget_id: widgetId, p_direction: direction });
}

export async function removeWidget(be: Backend, district: string, widgetId: string): Promise<void> {
  await be.rpc('dashboard_design_remove_widget', { p_district_code: district, p_widget_id: widgetId });
}

export async function publishVersion(be: Backend, district: string, versionId: string, rowVersion: number, note: string | null): Promise<number> {
  return Number(await be.rpc('dashboard_design_publish', {
    p_district_code: district, p_version_id: versionId, p_row_version: String(rowVersion), p_change_note: note,
  }));
}

export async function restoreVersion(be: Backend, district: string, versionId: string): Promise<number> {
  return Number(await be.rpc('dashboard_design_restore', { p_district_code: district, p_version_id: versionId }));
}

export async function discardDraft(be: Backend, district: string, versionId: string, rowVersion: number): Promise<void> {
  await be.rpc('dashboard_design_discard', { p_district_code: district, p_version_id: versionId, p_row_version: String(rowVersion) });
}
