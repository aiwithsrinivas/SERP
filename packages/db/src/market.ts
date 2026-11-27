import { z } from 'zod';
import { districtHeadSchema, isoDate, isoDateTime, num, opt, optNum, text, uuid } from './agri-common';

/**
 * Buyer hub, slice 1 (DATABASE_DESIGN §14.6.1; ADR-19): the platform vocabulary shared by the portal screens, the
 * portal.mkt_* RPC catalogue entries and the Zod result schemas. Client-safe subpath `@serp/db/market` (zod only, never
 * the secret key). The vocabulary is the database's check-constraint lists; commodities themselves are data
 * (mkt.commodities, seeded empty). No district, mandal, scheme or commodity literal.
 */
export const LOT_KINDS = ['produce', 'product', 'service'] as const;
export const LOT_STAGES = ['expected', 'stock'] as const;
export const LOT_STATUSES = ['draft', 'published', 'withdrawn'] as const;
export const QTY_PERIODS = ['week', 'month'] as const;
export const LOT_STEPS = ['check', 'uncheck', 'publish', 'withdraw'] as const;
export const BUYER_TYPES = ['trader', 'processor', 'retailer', 'exporter', 'institution', 'other'] as const;
export const ENQUIRY_CHANNELS = ['phone', 'email', 'letter', 'visit', 'other'] as const;
export const ENQUIRY_STAGES = ['enquiry', 'matched', 'introduced', 'sample', 'order', 'delivered', 'closed'] as const;
/** Stages an introduced enquiry can be moved to by portal.mkt_set_stage (closed: any open stage, with a reason). */
export const LATER_STAGES = ['sample', 'order', 'delivered', 'closed'] as const;
export const REVEAL_LEVELS = ['district', 'state'] as const;
export const MONTHS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] as const;
/**
 * Link role of a lot's producers and an enquiry's matches (inst.institution_types.link_roles; trigger argument of
 * mkt.lot_producers / mkt.lot_matches). Which TYPES have it is configuration (DATABASE_DESIGN §4.5.1).
 */
export const MKT_PRODUCER_LINK_ROLE = 'mkt_producer';
/** Record tabs of a lot (route segments below /market/lots/{id}). */
export const LOT_TABS = ['producers', 'preview', 'history'] as const;

export type LotKind = (typeof LOT_KINDS)[number];
export type LotStage = (typeof LOT_STAGES)[number];
export type LotStatus = (typeof LOT_STATUSES)[number];
export type LotStep = (typeof LOT_STEPS)[number];
export type BuyerType = (typeof BUYER_TYPES)[number];
export type EnquiryChannel = (typeof ENQUIRY_CHANNELS)[number];
export type EnquiryStage = (typeof ENQUIRY_STAGES)[number];
export type LaterStage = (typeof LATER_STAGES)[number];
export type RevealLevel = (typeof REVEAL_LEVELS)[number];
export type LotTab = (typeof LOT_TABS)[number];

/** Next stages an enquiry may take from its current one (mirror of mkt.tg_enquiry_guard; the database decides). */
export function nextStages(stage: EnquiryStage): LaterStage[] {
  switch (stage) {
    case 'introduced': return ['sample', 'order', 'closed'];
    case 'sample': return ['order', 'closed'];
    case 'order': return ['delivered', 'closed'];
    case 'enquiry':
    case 'matched': return ['closed'];
    default: return [];
  }
}

/** Matches can be added or removed only before the introduction. */
export const canChangeMatches = (stage: EnquiryStage) => stage === 'enquiry' || stage === 'matched';

/**
 * portal.mkt_* functions (migration 20261128300100_portal_market_rpc.sql); merged into the portal catalogue.
 */
export const marketRpc = {
  mkt_overview: { returns: 'json', args: ['p_district_code'], service: false },
  mkt_commodities: { returns: 'rows', args: ['p_include_inactive'], service: false },
  mkt_save_commodity: {
    returns: 'rows',
    args: ['p_id', 'p_row_version', 'p_code', 'p_kind', 'p_name_en', 'p_name_te', 'p_source_note', 'p_sort_order', 'p_active'],
    service: false,
  },
  mkt_lots: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  mkt_save_lot: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_kind', 'p_commodity_id', 'p_geo_unit_id', 'p_variety', 'p_stage', 'p_qty_low_t',
      'p_qty_high_t', 'p_qty_t', 'p_qty_per', 'p_capacity_text', 'p_months', 'p_season_year', 'p_grade', 'p_certifications', 'p_packing',
      'p_link_page', 'p_notes'],
    service: false,
  },
  mkt_lot_step: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_step', 'p_note'], service: false },
  mkt_remove_lot: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_reason'], service: false },
  mkt_lot_producers: { returns: 'rows', args: ['p_district_code', 'p_lot_id'], service: false },
  mkt_add_producer: { returns: 'rows', args: ['p_district_code', 'p_lot_id', 'p_institution_id', 'p_share_t', 'p_note'], service: false },
  mkt_remove_producer: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_reason'], service: false },
  mkt_lot_preview: { returns: 'json', args: ['p_district_code', 'p_id'], service: false },
  mkt_buyers: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  mkt_save_buyer: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_name', 'p_buyer_type', 'p_place', 'p_contact_phone', 'p_contact_email', 'p_website',
      'p_notes', 'p_active'],
    service: false,
  },
  mkt_enquiries: { returns: 'rows', args: ['p_district_code', 'p_id'], service: false },
  mkt_save_enquiry: {
    returns: 'rows',
    args: ['p_district_code', 'p_id', 'p_row_version', 'p_lot_id', 'p_commodity_id', 'p_buyer_id', 'p_organisation', 'p_buyer_type',
      'p_contact_name', 'p_contact_phone', 'p_contact_email', 'p_channel', 'p_received_on', 'p_quantity_t', 'p_delivery_place',
      'p_preferred_from', 'p_preferred_to', 'p_quality_requirements', 'p_consent', 'p_notes'],
    service: false,
  },
  mkt_check_buyer: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_note'], service: false },
  mkt_matches: { returns: 'rows', args: ['p_district_code', 'p_enquiry_id'], service: false },
  mkt_add_match: { returns: 'rows', args: ['p_district_code', 'p_enquiry_id', 'p_institution_id', 'p_lot_id', 'p_qty_t', 'p_note'], service: false },
  mkt_remove_match: { returns: 'scalar', args: ['p_district_code', 'p_id', 'p_reason'], service: false },
  mkt_introduce: { returns: 'scalar', args: ['p_district_code', 'p_enquiry_id', 'p_note'], service: false },
  mkt_set_stage: { returns: 'scalar', args: ['p_district_code', 'p_enquiry_id', 'p_stage', 'p_note'], service: false },
  mkt_reveal_contact: { returns: 'json', args: ['p_district_code', 'p_kind', 'p_id'], service: false },
  mkt_history: { returns: 'rows', args: ['p_district_code', 'p_kind', 'p_id'], service: false },
} as const;

// ---------------------------------------------------------------------------------------------
// Result schemas
// ---------------------------------------------------------------------------------------------
const flag = z.boolean().nullable().optional().transform((v) => v === true);
const smallints = z.array(z.coerce.number().int()).nullable().optional().transform((v) => v ?? []);
const texts = z.array(z.string()).nullable().optional().transform((v) => v ?? []);
const trust = z.enum(['reference', 'reported', 'verified', 'approved', 'published']);

export const marketOverviewSchema = z.object({
  district: districtHeadSchema,
  reveal_level: z.enum(REVEAL_LEVELS),
  lots: z.object({ total: num, to_check: num, checked: num, published: num, withdrawn: num, produce: num, product: num, service: num }),
  enquiries: z.object({
    total: num, open: num, unchecked: num, enquiry: num, matched: num, introduced: num, sample: num, order: num, delivered: num, closed: num,
  }),
  buyers: num,
  commodities: num,
});
export type MarketOverview = z.infer<typeof marketOverviewSchema>;

export const commodityRowSchema = z.object({
  id: uuid,
  code: z.string(),
  kind: z.enum(LOT_KINDS),
  name_en: z.string(),
  name_te: text,
  source_note: text,
  sort_order: z.coerce.number().int(),
  record_status: z.enum(['active', 'inactive']),
  lots: num,
  row_version: z.coerce.number().int(),
  updated_at: isoDateTime,
});
export type CommodityRow = z.infer<typeof commodityRowSchema>;

export const lotRowSchema = z.object({
  id: uuid,
  code: z.string(),
  kind: z.enum(LOT_KINDS),
  commodity_id: uuid,
  commodity_code: text,
  commodity_name_en: text,
  commodity_name_te: text,
  variety: text,
  stage: opt(z.enum(LOT_STAGES)),
  qty_low_t: optNum,
  qty_high_t: optNum,
  qty_t: optNum,
  qty_per: opt(z.enum(QTY_PERIODS)),
  capacity_text: text,
  months: smallints,
  season_year: z.coerce.number().int(),
  grade: text,
  certifications: texts,
  packing: text,
  link_page: text,
  notes: text,
  status: z.enum(LOT_STATUSES),
  geo_unit_id: uuid,
  place_level: text,
  place_name_en: text,
  place_name_te: text,
  mandal_id: opt(uuid),
  mandal_name_en: text,
  mandal_name_te: text,
  producers: num,
  enquiries: num,
  trust_level: trust,
  verified_at: opt(isoDateTime),
  verified_by_name: text,
  check_note: text,
  checked_by_me: flag,
  published_at: opt(isoDateTime),
  published_by_name: text,
  withdrawn_at: opt(isoDateTime),
  withdrawn_by_name: text,
  withdrawn_reason: text,
  last_changed_by_me: flag,
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  updated_by_name: text,
});
export type LotRow = z.infer<typeof lotRowSchema>;

export const lotProducerRowSchema = z.object({
  id: uuid,
  lot_id: uuid,
  institution_id: uuid,
  type_code: text,
  name_en: text,
  name_te: text,
  official_code: text,
  status: text,
  mandal_name_en: text,
  mandal_name_te: text,
  share_t: optNum,
  note: text,
  updated_at: isoDateTime,
  updated_by_name: text,
});
export type LotProducerRow = z.infer<typeof lotProducerRowSchema>;

/**
 * The public projection of a lot (mkt.public_lot_projection): exactly what the public "For buyers" pages show. Shared by the
 * portal preview and the public site contract (public_site.buyer_lots / buyer_lot). No producer, place, note or staff field.
 */
export const publicLotSchema = z.object({
  code: z.string(),
  kind: z.enum(LOT_KINDS),
  commodity_code: z.string(),
  commodity_name_en: z.string(),
  commodity_name_te: text,
  variety: text,
  stage: opt(z.enum(LOT_STAGES)),
  qty_low_t: optNum,
  qty_high_t: optNum,
  qty_t: optNum,
  qty_per: opt(z.enum(QTY_PERIODS)),
  capacity_text: text,
  months: smallints,
  season_year: z.coerce.number().int(),
  grade: text,
  certifications: texts,
  packing: text,
  link_page: text,
  location_level: z.enum(REVEAL_LEVELS),
  location_name_en: text,
  location_name_te: text,
  checked_on: opt(isoDate),
  published_at: opt(isoDateTime),
  updated_at: isoDateTime,
});
export type PublicLot = z.infer<typeof publicLotSchema>;

export const buyerRowSchema = z.object({
  id: uuid,
  name: z.string(),
  buyer_type: z.enum(BUYER_TYPES),
  place: text,
  contact_phone_masked: text,
  contact_email_masked: text,
  website: text,
  notes: text,
  record_status: z.string(),
  enquiries: num,
  row_version: z.coerce.number().int(),
  updated_at: isoDateTime,
  updated_by_name: text,
});
export type BuyerRow = z.infer<typeof buyerRowSchema>;

export const enquiryRowSchema = z.object({
  id: uuid,
  lot_id: opt(uuid),
  lot_code: text,
  lot_status: opt(z.enum(LOT_STATUSES)),
  commodity_id: uuid,
  commodity_name_en: text,
  commodity_name_te: text,
  buyer_id: opt(uuid),
  buyer_name: text,
  organisation: z.string(),
  buyer_type: z.enum(BUYER_TYPES),
  contact_name_masked: text,
  contact_phone_masked: text,
  contact_email_masked: text,
  channel: z.enum(ENQUIRY_CHANNELS),
  received_on: isoDate,
  quantity_t: optNum,
  delivery_place: text,
  preferred_from: opt(isoDate),
  preferred_to: opt(isoDate),
  quality_requirements: text,
  consent_at: isoDateTime,
  buyer_checked_at: opt(isoDateTime),
  buyer_checked_by_name: text,
  buyer_check_note: text,
  stage: z.enum(ENQUIRY_STAGES),
  introduced_at: opt(isoDateTime),
  introduced_by_name: text,
  closed_at: opt(isoDateTime),
  closed_reason: text,
  notes: text,
  matches: num,
  matched_t: optNum,
  row_version: z.coerce.number().int(),
  created_at: isoDateTime,
  updated_at: isoDateTime,
  updated_by_name: text,
});
export type EnquiryRow = z.infer<typeof enquiryRowSchema>;

export const matchRowSchema = z.object({
  id: uuid,
  enquiry_id: uuid,
  lot_id: opt(uuid),
  lot_code: text,
  institution_id: uuid,
  type_code: text,
  name_en: text,
  name_te: text,
  official_code: text,
  mandal_name_en: text,
  mandal_name_te: text,
  qty_t: optNum,
  note: text,
  matched_at: opt(isoDateTime),
  matched_by_name: text,
});
export type MatchRow = z.infer<typeof matchRowSchema>;

export const revealedContactSchema = z.object({ name: text, phone: text, email: text });
export type RevealedContact = z.infer<typeof revealedContactSchema>;

export const MARKET_HISTORY_EVENTS = [
  'created', 'edited', 'removed', 'checked', 'unchecked', 'published', 'withdrawn', 'buyer_checked', 'stage', 'closed',
  'producer_added', 'producer_removed', 'match_added', 'match_removed', 'contact_viewed',
] as const;
export const marketHistorySchema = z.object({
  item_type: z.string(),
  item_id: uuid,
  at: isoDateTime,
  event: z.enum(MARKET_HISTORY_EVENTS),
  fields: z.array(z.string()).nullable().transform((v) => v ?? []),
  note: text,
  actor_name: text,
});
export type MarketHistoryEvent = z.infer<typeof marketHistorySchema>;
