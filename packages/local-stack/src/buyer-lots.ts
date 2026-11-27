import type { PGlite } from '@electric-sql/pglite';
import {
  LOCAL_SAMPLE_COMMODITY, LOCAL_SAMPLE_DRAFT_VARIETY, LOCAL_SAMPLE_INTERNAL_NOTE, LOCAL_SAMPLE_PRODUCER,
} from './public-site-constants';

/**
 * LOCAL ONLY sample buyer lots (never in supabase/seed; ADR-19), written when the local database is first built AND
 * SERP_LOCAL_SAMPLE_LOTS=1 (the public e2e run sets it). In the first site-enabled pilot by LGD order: one labelled sample
 * commodity, one PUBLISHED lot in stock with a sample producer (whose name must never reach the public site) and one DRAFT
 * lot (which must never appear). The second pilot keeps no lot, so its "For buyers" page shows the designed empty state.
 * Written as the database owner without a session (the guards treat it as a system process). Districts and units come
 * from configuration, never from a literal.
 */
export async function seedLocalBuyerLots(db: PGlite): Promise<string | null> {
  const site = (await db.query<{ id: string; code: string }>(
    `select d.id, d.code from core.districts d where d.status = 'pilot' and authz.public_site_enabled(d.id) order by d.lgd_code limit 1`)).rows[0];
  if (!site) return null;
  const mandal = (await db.query<{ id: string }>(
    `select g.id from geo.geo_units g where g.district_id = $1 and g.level = 'mandal' and g.valid_to is null order by g.lgd_code, g.code limit 1`,
    [site.id])).rows[0];
  if (!mandal) return null;
  const commodity = (await db.query<{ id: string }>(
    `insert into mkt.commodities (code, kind, name_en, source_system, source_note) values ('local_sample', 'produce', $1, 'local_stand_in',
       'Local stand-in sample for tests only') returning id`, [LOCAL_SAMPLE_COMMODITY])).rows[0]!;
  const producer = (await db.query<{ id: string }>(
    `insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, official_code, source_system)
     values ($1, $2, 'fpo', $3, 'LOCAL-SAMPLE-FPO', 'local_stand_in') returning id`, [site.id, mandal.id, LOCAL_SAMPLE_PRODUCER])).rows[0]!;
  const year = Number(new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 4));
  const published = (await db.query<{ id: string; code: string }>(
    `insert into mkt.lots (district_id, geo_unit_id, kind, commodity_id, variety, stage, qty_t, months, season_year, grade, certifications,
                           packing, notes, status, verified_at, check_note, published_at, trust_level, source_system, code)
     values ($1, $2, 'produce', $3, 'Local sample variety', 'stock', 12, '{1,2,3,4,5,6,7,8,9,10,11,12}', $4, 'Local sample grade',
             '{"Local sample certificate"}', '50 kg bags', $5, 'published', now(), 'Local sample check', now(), 'published',
             'local_stand_in', 'pending')
     returning id, code`, [site.id, mandal.id, commodity.id, year, LOCAL_SAMPLE_INTERNAL_NOTE])).rows[0]!;
  await db.query(
    `insert into mkt.lot_producers (lot_id, institution_id, district_id, share_t, note, source_system)
     values ($1, $2, $3, 12, $4, 'local_stand_in')`, [published.id, producer.id, site.id, LOCAL_SAMPLE_INTERNAL_NOTE]);
  await db.query(
    `insert into mkt.lots (district_id, geo_unit_id, kind, commodity_id, variety, stage, qty_low_t, qty_high_t, months, season_year,
                           status, source_system, code)
     values ($1, $2, 'produce', $3, $4, 'expected', 40, 60, '{10,11,12}', $5, 'draft', 'local_stand_in', 'pending')`,
    [site.id, mandal.id, commodity.id, LOCAL_SAMPLE_DRAFT_VARIETY, year]);
  return published.code;
}
