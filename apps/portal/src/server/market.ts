import 'server-only';
import { forbidden } from 'next/navigation';
import { cache } from 'react';
import {
  buyerRowSchema, commodityRowSchema, enquiryRowSchema, lotProducerRowSchema, lotRowSchema, marketHistorySchema, marketOverviewSchema,
  matchRowSchema, publicLotSchema, revealedContactSchema, savedRowSchema, type BuyerRow, type CommodityRow, type EnquiryRow, type LaterStage,
  type LotProducerRow, type LotRow, type LotStep, type MarketHistoryEvent, type MarketOverview, type MatchRow, type PublicLot,
  type RevealedContact,
} from '@serp/db';
import { permissionOf } from '@/lib/nav';
import type { BuyerForm, CommodityForm, EnquiryForm, LotForm, MatchForm, ProducerForm } from '@/lib/market-forms';
import type { Backend } from './backend';
import { requireDistrict, type DistrictSession } from './session';

/**
 * Buyer-hub data access (DATABASE_DESIGN §14.6.1): typed calls of the portal.mkt_* functions. Every result is validated
 * with Zod; RLS and the guards in the database decide every row and step. The full buyer contact is read only through
 * mkt_reveal_contact (audited); lists carry masked values.
 */
export interface MarketSession extends DistrictSession {
  overview: MarketOverview;
}

const s = (v: string | number | boolean | null | undefined): string | null => (v === null || v === undefined ? null : String(v));

export const marketOverview = cache(async (be: Backend, district: string): Promise<MarketOverview | null> => {
  const raw = await be.rpc('mkt_overview', { p_district_code: district });
  return raw === null ? null : marketOverviewSchema.parse(raw);
});

/** `/d/[district]/market/…`: the district must be the user's and the user needs the permission (default: the menu entry's). */
export async function requireMarket(district: string, permission = permissionOf('market.hub')): Promise<MarketSession> {
  const session = await requireDistrict(district);
  if (!session.permissions.has(permission)) forbidden();
  const overview = await marketOverview(session.be, district);
  if (!overview) forbidden();
  return { ...session, overview };
}

export const listCommodities = cache(async (be: Backend, includeInactive = false): Promise<CommodityRow[]> =>
  commodityRowSchema.array().parse(await be.rpc('mkt_commodities', { p_include_inactive: s(includeInactive) })));

export const listLots = cache(async (be: Backend, district: string, id: string | null = null): Promise<LotRow[]> =>
  lotRowSchema.array().parse(await be.rpc('mkt_lots', { p_district_code: district, p_id: id })));

export async function oneLot(be: Backend, district: string, id: string): Promise<LotRow | null> {
  return (await listLots(be, district, id))[0] ?? null;
}

export const listProducers = cache(async (be: Backend, district: string, lotId: string): Promise<LotProducerRow[]> =>
  lotProducerRowSchema.array().parse(await be.rpc('mkt_lot_producers', { p_district_code: district, p_lot_id: lotId })));

export async function lotPreview(be: Backend, district: string, id: string): Promise<PublicLot | null> {
  const raw = await be.rpc('mkt_lot_preview', { p_district_code: district, p_id: id });
  return raw === null ? null : publicLotSchema.parse(raw);
}

export const listBuyers = cache(async (be: Backend, district: string, id: string | null = null): Promise<BuyerRow[]> =>
  buyerRowSchema.array().parse(await be.rpc('mkt_buyers', { p_district_code: district, p_id: id })));

export const listEnquiries = cache(async (be: Backend, district: string, id: string | null = null): Promise<EnquiryRow[]> =>
  enquiryRowSchema.array().parse(await be.rpc('mkt_enquiries', { p_district_code: district, p_id: id })));

export async function oneEnquiry(be: Backend, district: string, id: string): Promise<EnquiryRow | null> {
  return (await listEnquiries(be, district, id))[0] ?? null;
}

export const listMatches = cache(async (be: Backend, district: string, enquiryId: string): Promise<MatchRow[]> =>
  matchRowSchema.array().parse(await be.rpc('mkt_matches', { p_district_code: district, p_enquiry_id: enquiryId })));

export async function marketHistory(be: Backend, district: string, kind: 'lot' | 'enquiry', id: string): Promise<MarketHistoryEvent[]> {
  return marketHistorySchema.array().parse(await be.rpc('mkt_history', { p_district_code: district, p_kind: kind, p_id: id }));
}

export async function revealContact(be: Backend, district: string, kind: 'enquiry' | 'buyer', id: string): Promise<RevealedContact> {
  return revealedContactSchema.parse(await be.rpc('mkt_reveal_contact', { p_district_code: district, p_kind: kind, p_id: id }));
}

const saved = (rows: unknown): string => savedRowSchema.array().length(1).parse(rows)[0]!.saved_id;

export async function saveCommodity(be: Backend, f: CommodityForm): Promise<string> {
  return saved(await be.rpc('mkt_save_commodity', {
    p_id: f.id, p_row_version: s(f.rowVersion), p_code: f.code, p_kind: f.kind, p_name_en: f.nameEn, p_name_te: f.nameTe,
    p_source_note: f.sourceNote, p_sort_order: s(f.sortOrder), p_active: s(f.active),
  }));
}

export async function saveLot(be: Backend, f: LotForm): Promise<string> {
  return saved(await be.rpc('mkt_save_lot', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_kind: f.kind, p_commodity_id: f.commodityId,
    p_geo_unit_id: f.geoUnitId, p_variety: f.variety, p_stage: f.stage, p_qty_low_t: s(f.qtyLow), p_qty_high_t: s(f.qtyHigh),
    p_qty_t: s(f.qty), p_qty_per: f.qtyPer, p_capacity_text: f.capacityText, p_months: JSON.stringify(f.months),
    p_season_year: s(f.seasonYear), p_grade: f.grade, p_certifications: JSON.stringify(f.certifications), p_packing: f.packing,
    p_link_page: f.linkPage, p_notes: f.notes,
  }));
}

export async function lotStep(be: Backend, district: string, id: string, step: LotStep, note: string | null): Promise<void> {
  await be.rpc('mkt_lot_step', { p_district_code: district, p_id: id, p_step: step, p_note: note });
}

export async function removeLot(be: Backend, district: string, id: string, reason: string): Promise<void> {
  await be.rpc('mkt_remove_lot', { p_district_code: district, p_id: id, p_reason: reason });
}

export async function addProducer(be: Backend, f: ProducerForm): Promise<string> {
  return saved(await be.rpc('mkt_add_producer', {
    p_district_code: f.district, p_lot_id: f.lotId, p_institution_id: f.institutionId, p_share_t: s(f.shareT), p_note: f.note,
  }));
}

export async function removeProducer(be: Backend, district: string, id: string, reason: string): Promise<void> {
  await be.rpc('mkt_remove_producer', { p_district_code: district, p_id: id, p_reason: reason });
}

export async function saveBuyer(be: Backend, f: BuyerForm): Promise<string> {
  return saved(await be.rpc('mkt_save_buyer', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_name: f.name, p_buyer_type: f.buyerType, p_place: f.place,
    p_contact_phone: f.contactPhone, p_contact_email: f.contactEmail, p_website: f.website, p_notes: f.notes, p_active: s(f.active),
  }));
}

export async function saveEnquiry(be: Backend, f: EnquiryForm): Promise<string> {
  return saved(await be.rpc('mkt_save_enquiry', {
    p_district_code: f.district, p_id: f.id, p_row_version: s(f.rowVersion), p_lot_id: f.lotId, p_commodity_id: f.commodityId,
    p_buyer_id: f.buyerId, p_organisation: f.organisation, p_buyer_type: f.buyerType, p_contact_name: f.contactName,
    p_contact_phone: f.contactPhone, p_contact_email: f.contactEmail, p_channel: f.channel, p_received_on: f.receivedOn,
    p_quantity_t: s(f.quantityT), p_delivery_place: f.deliveryPlace, p_preferred_from: f.preferredFrom, p_preferred_to: f.preferredTo,
    p_quality_requirements: f.qualityRequirements, p_consent: s(f.consent), p_notes: f.notes,
  }));
}

export async function checkBuyer(be: Backend, district: string, id: string, note: string | null): Promise<void> {
  await be.rpc('mkt_check_buyer', { p_district_code: district, p_id: id, p_note: note });
}

export async function addMatch(be: Backend, f: MatchForm): Promise<string> {
  return saved(await be.rpc('mkt_add_match', {
    p_district_code: f.district, p_enquiry_id: f.enquiryId, p_institution_id: f.institutionId, p_lot_id: f.lotId, p_qty_t: s(f.qtyT),
    p_note: f.note,
  }));
}

export async function removeMatch(be: Backend, district: string, id: string, reason: string): Promise<void> {
  await be.rpc('mkt_remove_match', { p_district_code: district, p_id: id, p_reason: reason });
}

export async function introduce(be: Backend, district: string, id: string, note: string | null): Promise<void> {
  await be.rpc('mkt_introduce', { p_district_code: district, p_enquiry_id: id, p_note: note });
}

export async function setStage(be: Backend, district: string, id: string, stage: LaterStage, note: string | null): Promise<void> {
  await be.rpc('mkt_set_stage', { p_district_code: district, p_enquiry_id: id, p_stage: stage, p_note: note });
}
