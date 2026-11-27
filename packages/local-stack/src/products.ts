import type { PGlite } from '@electric-sql/pglite';
import {
  LOCAL_SAMPLE_PRODUCT_DRAFT, LOCAL_SAMPLE_PRODUCT_DRAFT_SLUG, LOCAL_SAMPLE_PRODUCT_ON_REQUEST, LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG,
  LOCAL_SAMPLE_PRODUCT_PRICED, LOCAL_SAMPLE_PRODUCT_PRICED_SLUG, LOCAL_SAMPLE_PRODUCT_PRODUCER,
} from './public-site-constants';

/**
 * LOCAL ONLY sample products (never in supabase/seed; DATABASE_DESIGN §10.3), written when the local database is first
 * built AND SERP_LOCAL_SAMPLE_PRODUCTS=1 (the public e2e run sets it). In the first site-enabled pilot by LGD order: one
 * PUBLISHED product with a price, unit, minimum order and a linked sample producer group (whose name must never reach the
 * public site), one PUBLISHED product without a price ("Price on request from the DRDA") and one DRAFT product (never
 * shown). The categories are the first two of the configured list. Written as the database owner without a session (the
 * guards treat it as a system process). Districts, units and categories come from configuration, never from a literal.
 */
export async function seedLocalProducts(db: PGlite): Promise<string | null> {
  const site = (await db.query<{ id: string; code: string }>(
    `select d.id, d.code from core.districts d where d.status = 'pilot' and authz.public_site_enabled(d.id) order by d.lgd_code limit 1`)).rows[0];
  if (!site) return null;
  const village = (await db.query<{ id: string }>(
    `select g.id from geo.geo_units g where g.district_id = $1 and g.level = 'village' and g.valid_to is null order by g.lgd_code, g.code limit 1`,
    [site.id])).rows[0];
  const cats = (await db.query<{ key: string }>(
    `select e ->> 'key' as key from jsonb_array_elements(core.setting('public_site.product_categories', $1)) e limit 2`, [site.id])).rows;
  if (!village || cats.length < 2) return null;
  const group = (await db.query<{ id: string }>(
    `insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, official_code, status, source_system)
     values ($1, $2, 'shg', $3, 'LOCAL-SAMPLE-SHG', 'active', 'local_stand_in') returning id`,
    [site.id, village.id, LOCAL_SAMPLE_PRODUCT_PRODUCER])).rows[0]!;
  const rows: [string, string, string, string, number | null, string | null, string | null, string | null, string][] = [
    [LOCAL_SAMPLE_PRODUCT_PRICED_SLUG, cats[0]!.key, LOCAL_SAMPLE_PRODUCT_PRICED, 'Local stand-in sample, for tests only.', 180, '500 g jar',
      '10 jars', group.id, 'published'],
    [LOCAL_SAMPLE_PRODUCT_ON_REQUEST_SLUG, cats[1]!.key, LOCAL_SAMPLE_PRODUCT_ON_REQUEST, 'Local stand-in sample, for tests only.', null, null,
      null, null, 'published'],
    [LOCAL_SAMPLE_PRODUCT_DRAFT_SLUG, cats[0]!.key, LOCAL_SAMPLE_PRODUCT_DRAFT, LOCAL_SAMPLE_PRODUCT_DRAFT, 50, 'kg', null, null, 'draft'],
  ];
  for (const [slug, category, name, description, price, unit, minOrder, producer, status] of rows) {
    await db.query(
      `insert into content.products (district_id, slug, category, name_en, description_en, price_inr, unit_en, min_order_en,
                                     availability_en, producer_type, producer_institution_id, producer_consent_recorded_at, status,
                                     source_system)
       values ($1, $2, $3, $4, $5, $6, $7, $8, 'All year (sample)', 'shg', $9, now(), $10, 'local_stand_in')`,
      [site.id, slug, category, name, description, price, unit, minOrder, producer, status]);
  }
  return site.code;
}
