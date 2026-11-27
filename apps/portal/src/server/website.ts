import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  figureItemSchema, historyRowSchema, officeItemSchema, pageItemSchema, personItemSchema, postItemSchema, queueRowSchema,
  savedItemSchema, websiteOverviewSchema,
  type FigureItem, type HistoryRow, type OfficeItem, type PageItem, type PersonItem, type PostItem, type QueueRow, type SavedItem,
  type WebsiteItemType, type WebsiteOverview, type WorkflowAction,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { FigureForm, OfficeForm, PageForm, PersonForm, PostForm } from '@/lib/website-forms';
import type { Backend } from './backend';
import { productCounts, productHistory, productQueue, productTransition } from './products';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Website Manager data access (DATABASE_DESIGN §10.2): typed calls of the portal.website_* functions. Every result is
 * validated with Zod; RLS and the workflow guard in the database decide every row and every transition.
 */

export interface WebsiteSession extends DistrictSession {
  overview: WebsiteOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const websiteOverview = cache(async (be: Backend, district: string): Promise<WebsiteOverview | null> => {
  const raw = await be.rpc('website_overview', { p_district_code: district });
  if (raw === null) return null;
  const overview = websiteOverviewSchema.parse(raw);
  // Products (DATABASE_DESIGN §10.3) are counted by their own function and merged here.
  return { ...overview, counts: [...overview.counts, ...(await productCounts(be, district))] };
});

/** `/d/[district]/website/…`: the district must be the user's, and the user needs the section's permission. */
export async function requireWebsite(district: string, permission = permissionOf('content.website')): Promise<WebsiteSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await websiteOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export async function listOffices(be: Backend, district: string, id: string | null = null): Promise<OfficeItem[]> {
  return officeItemSchema.array().parse(await be.rpc('website_offices', { p_district_code: district, p_id: id }));
}
export async function listPeople(be: Backend, district: string, id: string | null = null): Promise<PersonItem[]> {
  return personItemSchema.array().parse(await be.rpc('website_people', { p_district_code: district, p_id: id }));
}
export async function listPosts(be: Backend, district: string, id: string | null = null): Promise<PostItem[]> {
  return postItemSchema.array().parse(await be.rpc('website_posts', { p_district_code: district, p_id: id }));
}
export async function listPages(be: Backend, district: string, id: string | null = null): Promise<PageItem[]> {
  return pageItemSchema.array().parse(await be.rpc('website_pages', { p_district_code: district, p_id: id }));
}
export async function websiteQueue(be: Backend, district: string): Promise<QueueRow[]> {
  const [rows, products] = await Promise.all([
    be.rpc('website_queue', { p_district_code: district }).then((r) => queueRowSchema.array().parse(r)), productQueue(be, district),
  ]);
  return [...rows, ...products].sort((a, b) => Number(a.status === 'approved') - Number(b.status === 'approved') || a.updated_at.localeCompare(b.updated_at));
}
export async function websiteHistory(be: Backend, district: string, type: WebsiteItemType | null, id: string | null): Promise<HistoryRow[]> {
  if (type === 'product') return id ? productHistory(be, district, id) : [];
  return historyRowSchema.array().parse(await be.rpc('website_history', { p_district_code: district, p_item_type: type, p_id: id }));
}
export async function websiteFigures(be: Backend, district: string): Promise<FigureItem[]> {
  return figureItemSchema.array().parse(await be.rpc('website_figures', { p_district_code: district }));
}

const one = (rows: unknown): SavedItem => savedItemSchema.array().length(1).parse(rows)[0]!;

export async function saveOffice(be: Backend, f: OfficeForm): Promise<SavedItem> {
  return one(await be.rpc('website_save_office', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_kind: f.kind, p_geo_unit_id: f.geoUnitId,
    p_name_en: f.nameEn, p_name_te: f.nameTe, p_address_en: f.addressEn, p_address_te: f.addressTe, p_phone: f.phone,
    p_email: f.email, p_hours_en: f.hoursEn, p_hours_te: f.hoursTe, p_services_en: f.servicesEn, p_services_te: f.servicesTe,
    p_sort_order: s(f.sortOrder), p_submit: s(f.intent),
  }));
}

export async function savePerson(be: Backend, f: PersonForm): Promise<SavedItem> {
  return one(await be.rpc('website_save_person', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_kind: f.kind, p_designation_en: f.designationEn,
    p_designation_te: f.designationTe, p_name_en: f.nameEn, p_name_te: f.nameTe, p_organisation_en: f.organisationEn,
    p_organisation_te: f.organisationTe, p_office_phone: f.officePhone, p_sort_order: s(f.sortOrder), p_submit: s(f.intent),
  }));
}

export async function savePost(be: Backend, f: PostForm): Promise<SavedItem> {
  return one(await be.rpc('website_save_post', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_kind: f.kind, p_geo_unit_id: f.geoUnitId,
    p_title_en: f.titleEn, p_title_te: f.titleTe, p_summary_en: f.summaryEn, p_summary_te: f.summaryTe, p_body_en: f.bodyEn,
    p_body_te: f.bodyTe, p_issued_on: f.issuedOn, p_last_date: f.lastDate, p_event_starts_at: f.eventStartsAt,
    p_event_ends_at: f.eventEndsAt, p_place_en: f.placeEn, p_place_te: f.placeTe, p_reference_no: f.referenceNo,
    p_consent_recorded_on: f.consentOn, p_submit: s(f.intent),
  }));
}

export async function savePage(be: Backend, f: PageForm): Promise<SavedItem> {
  return one(await be.rpc('website_save_page', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_kind: f.kind, p_slug: f.slug, p_category: f.category,
    p_sort_order: s(f.sortOrder), p_title_en: f.titleEn, p_summary_en: f.summaryEn, p_body_en: f.bodyEn, p_title_te: f.titleTe,
    p_summary_te: f.summaryTe, p_body_te: f.bodyTe, p_submit: s(f.intent),
  }));
}

export async function transition(be: Backend, district: string, type: WebsiteItemType, id: string, action: WorkflowAction, note: string | null): Promise<string> {
  if (type === 'product') return productTransition(be, district, id, action, note);
  const status = await be.rpc('website_transition', { p_district_code: district, p_item_type: type, p_id: id, p_action: action, p_note: note });
  return String(status);
}

export async function publishFigure(be: Backend, f: FigureForm): Promise<string> {
  return String(await be.rpc('website_publish_figure', {
    p_district_code: f.district, p_indicator_code: f.indicatorCode, p_value: s(f.value), p_unit: f.unit, p_as_of: f.asOf,
    p_period_label: f.periodLabel, p_source_note_en: f.sourceNoteEn, p_source_note_te: f.sourceNoteTe,
  }));
}

export async function withdrawFigure(be: Backend, district: string, id: string, reason: string): Promise<void> {
  await be.rpc('website_withdraw_figure', { p_district_code: district, p_id: id, p_reason: reason });
}

export async function saveSiteName(be: Backend, district: string, nameTe: string | null): Promise<void> {
  await be.rpc('website_save_site_name', { p_district_code: district, p_name_te: nameTe });
}

export async function saveSetting(be: Backend, district: string, key: string, value: string | null): Promise<void> {
  await be.rpc('website_save_setting', { p_district_code: district, p_key: key, p_value: value });
}
