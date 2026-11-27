import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  aggregateRowSchema, dashboardHomeSchema, dashboardPageSchema, dashboardValueSchema, historyRowSchema, indicatorSchema, programmeSchema,
  type AggregateRow, type DashboardHome, type DashboardPage, type DashboardValue, type HistoryRow, type Indicator, type Programme,
} from '@serp/db/dashboard';
import { permissionOf } from '@/lib/nav';
import type { CorrectForm, FigureForm } from '@/lib/figure-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * PD dashboard slice 1 data access (DATABASE_DESIGN §14.1.1): typed calls of portal.dashboard_* / portal.aggregate_*.
 * Every result is validated with Zod; RLS and proj.tg_aggregate_guard in the database decide every row and every step.
 */

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const dashboardHome = cache(async (be: Backend, district: string): Promise<DashboardHome | null> => {
  const raw = await be.rpc('dashboard_home', { p_district_code: district });
  return raw === null ? null : dashboardHomeSchema.parse(raw);
});

/** A configured section page by its template (the portal knows how to draw it; the rows decide what it shows). */
export async function dashboardPage(be: Backend, district: string, template: string): Promise<DashboardPage> {
  return dashboardPageSchema.parse(await be.rpc('dashboard_page', { p_district_code: district, p_template: template }));
}

export const dashboardValues = cache(async (be: Backend, district: string): Promise<DashboardValue[]> =>
  dashboardValueSchema.array().parse(await be.rpc('dashboard_values', { p_district_code: district })));

export const indicators = cache(async (be: Backend): Promise<Indicator[]> =>
  indicatorSchema.array().parse(await be.rpc('dashboard_indicators', {})));

export const programmes = cache(async (be: Backend): Promise<Programme[]> =>
  programmeSchema.array().parse(await be.rpc('dashboard_programmes', {})));

export async function aggregateRows(be: Backend, district: string, scope: 'district' | 'state' | 'all', id: string | null = null): Promise<AggregateRow[]> {
  return aggregateRowSchema.array().parse(await be.rpc('aggregate_reports', { p_district_code: district, p_scope: scope, p_id: id }));
}

export async function createFigure(be: Backend, f: FigureForm): Promise<string> {
  return String(await be.rpc('aggregate_create', {
    p_district_code: f.district, p_indicator_code: f.indicatorCode, p_programme_code: f.programmeCode, p_sector_code: f.sectorCode,
    p_value: s(f.value), p_target_value: s(f.targetValue), p_achieved_value: s(f.achievedValue), p_as_of: f.asOf,
    p_period_label: f.periodLabel, p_source_note_en: f.sourceNoteEn, p_source_note_te: f.sourceNoteTe,
  }));
}

/** Every row of the figure's key (withdrawn ones included), newest first: who recorded, corrected, verified, withdrew. */
export async function figureHistory(be: Backend, district: string, id: string): Promise<HistoryRow[]> {
  return historyRowSchema.array().parse(await be.rpc('aggregate_history', { p_district_code: district, p_id: id }));
}

/** Correct a REPORTED figure in place (proj.aggregate.create; the guard checks the values again). */
export async function correctFigure(be: Backend, f: CorrectForm): Promise<string> {
  return String(await be.rpc('aggregate_correct', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_value: s(f.value), p_target_value: s(f.targetValue),
    p_achieved_value: s(f.achievedValue), p_as_of: f.asOf, p_period_label: f.periodLabel, p_source_note_en: f.sourceNoteEn,
    p_source_note_te: f.sourceNoteTe,
  }));
}

/** Withdraw an active figure with a reason (reported: create or verify; verified: verify). */
export async function withdrawFigure(be: Backend, district: string, id: string, rowVersion: number, reason: string): Promise<string> {
  return String(await be.rpc('aggregate_withdraw', { p_district_code: district, p_id: id, p_row_version: s(rowVersion), p_reason: reason }));
}

export async function verifyFigure(be: Backend, district: string, id: string, rowVersion: number): Promise<string> {
  return String(await be.rpc('aggregate_verify', { p_district_code: district, p_id: id, p_row_version: s(rowVersion) }));
}

export interface FiguresSession extends DistrictSession {
  home: DashboardHome;
}

/** `/d/[district]/targets|figures/…`: the district must be the user's, and the user needs the section's permission. */
export async function requireFigures(district: string, permission = permissionOf('programmes.figures')): Promise<FiguresSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const home = await dashboardHome(session.be, district);
  if (!home) forbidden();
  return { ...session, home };
}
