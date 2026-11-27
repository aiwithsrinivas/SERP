-- SHG product catalogue slice 1, the public read surface (DATABASE_DESIGN §10.3; ADR-19; OPEN_DECISIONS #141):
--  * anon reads published products of a site-enabled district only, through public_site.products / product;
--  * drafts, in-review, approved, withdrawn and deleted products never appear; another district's products never appear;
--  * no result holds the producer group (name, code, link), the consent record or a staff column;
--  * a price is shown only as entered (null = price on request); the photo only once its media row is published;
--  * the category list comes from configuration with published counts; a switched-off site shows nothing.
-- And the proof that what the portal publishes is what anon reads.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pu_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pu_cat(p_n integer)
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> p_n ->> 'key' $$;
create or replace function tests.pu_fixture(p_district uuid, p_slug text, p_status text, p_price numeric, p_inst uuid default null,
                                            p_media uuid default null, p_deleted boolean default false)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into content.products (district_id, slug, category, name_en, name_te, description_en, unit_en, price_inr, min_order_en,
                                availability_en, producer_type, producer_institution_id, producer_consent_recorded_at, note_en,
                                image_media_id, status, deleted_at, source_system, source_record_id)
  values (p_district, p_slug, tests.pu_cat(2), 'Product ' || p_slug, 'ఉత్పత్తి', 'One line about ' || p_slug,
          case when p_price is null then null else '500 g pack' end, p_price, case when p_price is null then null else '10 packs' end,
          'All year', 'shg', p_inst, now(), null, p_media, p_status, case when p_deleted then now() end, 'test', 'TEST-SOURCE-' || p_slug)
  returning id
$$;
create or replace function tests.pu_inst(p_district uuid, p_unit uuid, p_name text, p_code text)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, official_code, status, source_system)
  values (p_district, p_unit, 'shg', p_name, p_code, 'active', 'test') returning id
$$;
create or replace function tests.pu_media(p_district uuid, p_status text)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into content.media (district_id, kind, usage, storage_path, mime_type, width, height, alt_en, rights_confirmed_at, status)
  values (p_district, 'image', 'post_image', 'd/x/content/2026/' || gen_random_uuid() || '.jpg', 'image/jpeg', 800, 600, 'Jar of pickle',
          now(), p_status) returning id
$$;
create or replace function tests.pu_site(p_district uuid, p_on boolean)
returns void language sql volatile security definer set search_path = ''
as $$
  insert into core.settings (key, district_id, value, description) values ('public_site.enabled', p_district, to_jsonb(p_on), 'test override')
  on conflict on constraint settings_key_district_uniq do update set value = excluded.value, deleted_at = null
$$;
create or replace function tests.pu_unit_names(p_district uuid)
returns text[] language sql stable security definer set search_path = ''
as $$ select array_agg(g.name_en) from geo.geo_units g where g.district_id = p_district and g.level in ('mandal', 'village') and g.valid_to is null $$;
create or replace function tests.pu_save(p_district uuid, p_name text)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.product_save(tests.pu_dcode(p_district), null, null, null, tests.pu_cat(2), p_name, null, false,
    'Made in a group kitchen', null, null, null, null, null, null, 'All year', null, 'shg', null, current_date, null, null, 10, true)
$$;
create or replace function tests.pu_move(p_district uuid, p_id uuid, p_action text)
returns text language sql volatile set search_path = ''
as $$ select portal.product_transition(tests.pu_dcode(p_district), p_id, p_action, null) $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.remember('SHG', tests.pu_inst(tests.id('A'), tests.id('V1'), 'SECRET PRODUCER GROUP NAME', 'SECRET-CODE-1'));
select tests.remember('IMG_P', tests.pu_media(tests.id('A'), 'published'));
select tests.remember('IMG_D', tests.pu_media(tests.id('A'), 'draft'));
select tests.remember('A_PRICED', tests.pu_fixture(tests.id('A'), 'a-priced', 'published', 180, tests.id('SHG'), tests.id('IMG_P')));
select tests.remember('A_ONREQ', tests.pu_fixture(tests.id('A'), 'a-on-request', 'published', null, null, tests.id('IMG_D')));
select tests.pu_fixture(tests.id('A'), 'a-draft', 'draft', 100);
select tests.pu_fixture(tests.id('A'), 'a-review', 'in_review', 100);
select tests.pu_fixture(tests.id('A'), 'a-approved', 'approved', 100);
select tests.pu_fixture(tests.id('A'), 'a-withdrawn', 'withdrawn', 100);
select tests.pu_fixture(tests.id('A'), 'a-deleted', 'published', 100, null, null, true);
select tests.remember('B_PUB', tests.pu_fixture(tests.id('B'), 'b-published', 'published', null));

-- ===== anon ==========================================================================================
select tests.authenticate_anon();
select set_eq($$select slug from public_site.products(tests.pu_dcode(tests.id('A')))$$, array['a-priced', 'a-on-request'],
  'anon: only the two published products of A (no draft, in-review, approved, withdrawn or deleted product)');
select set_eq($$select slug from public_site.products(tests.pu_dcode(tests.id('B')))$$, array['b-published'], 'anon: B lists its own only');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'a-priced')), 1::bigint, 'anon: the product page of a published product');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'a-draft')), 0::bigint, 'anon: a draft has no page');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'a-approved')), 0::bigint, 'anon: an approved, unpublished product has no page');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'a-withdrawn')), 0::bigint, 'anon: a withdrawn product has no page');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'a-deleted')), 0::bigint, 'anon: a deleted product has no page');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'b-published')), 0::bigint, 'anon: B''s product is not served under A');
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), null)), 0::bigint, 'anon: no slug, no product');
select is((select price_inr from public_site.product(tests.pu_dcode(tests.id('A')), 'a-priced')), 180.00::numeric, 'the price as entered');
select is((select price_inr from public_site.product(tests.pu_dcode(tests.id('A')), 'a-on-request')), null::numeric, 'no price = price on request');
select is((select producer_type from public_site.product(tests.pu_dcode(tests.id('A')), 'a-priced')), 'shg', 'the producer type is public');
select is((select image_path from public_site.product(tests.pu_dcode(tests.id('A')), 'a-priced')) is not null, true, 'a published photo is returned');
select is((select image_path from public_site.product(tests.pu_dcode(tests.id('A')), 'a-on-request')), null, 'an unpublished photo is not returned');
select ok(not exists (select 1 from public_site.products(tests.pu_dcode(tests.id('A'))) x
                       where row_to_json(x)::text ~ '(SECRET PRODUCER GROUP NAME|SECRET-CODE-1|TEST-SOURCE-)'),
  'no result holds the producer group, its code or the source record');
select ok(not exists (select 1 from public_site.products(tests.pu_dcode(tests.id('A'))) x
                       where row_to_json(x)::jsonb ?| array['producer_institution_id', 'producer_consent_recorded_at', 'created_by',
                                                            'updated_by', 'approved_by', 'published_by', 'source_system', 'te_working_translation']),
  'no producer link, consent, staff or source column in the result');
select ok(not exists (select 1 from public_site.products(tests.pu_dcode(tests.id('A'))) x, unnest(tests.pu_unit_names(tests.id('A'))) u
                       where length(u) > 3 and row_to_json(x)::text ilike '%' || u || '%'),
  'no mandal or village name of the district in any product result');
select is((select n from public_site.product_categories(tests.pu_dcode(tests.id('A'))) where key = tests.pu_cat(2)), 2::bigint,
  'categories: the published count per category');
select is((select count(*) from public_site.product_categories(tests.pu_dcode(tests.id('A')))), 16::bigint, 'categories: the configured list');
select is((select count(*) from public_site.products('no-such-district')), 0::bigint, 'an unknown district has no products');
select throws_ok($$select * from portal.products(tests.pu_dcode(tests.id('A')), null)$$, '42501', null, 'anon cannot call the staff list');
select throws_ok($$select * from content.product_history(tests.id('A'), tests.id('A_PRICED'))$$, '42501', null, 'anon cannot read the history');
select tests.clear_authentication();

-- A district whose site is switched off shows nothing (B).
select tests.pu_site(tests.id('B'), false);
select tests.authenticate_anon();
select is((select count(*) from public_site.products(tests.pu_dcode(tests.id('B')))), 0::bigint, 'B switched off: no products');
select is((select count(*) from public_site.product_categories(tests.pu_dcode(tests.id('B')))), 0::bigint, 'B switched off: no categories');
select tests.clear_authentication();
select tests.pu_site(tests.id('B'), true);

-- Signed-in staff do not use the public functions.
select tests.authenticate_as('dpm_a');
select throws_ok($$select * from public_site.products(tests.pu_dcode(tests.id('A')))$$, '42501', null, 'staff do not call public_site.products');

-- ===== what the portal publishes is what anon reads =====================================================
select tests.remember('FLOW', tests.pu_save(tests.id('A'), 'Portal published product'));
select tests.authenticate_as('pd_a');
select is(tests.pu_move(tests.id('A'), tests.id('FLOW'), 'approve'), 'approved', 'PD approves');
select tests.authenticate_anon();
select is((select count(*) from public_site.products(tests.pu_dcode(tests.id('A'))) where name_en = 'Portal published product'), 0::bigint,
  'approved but not published: not on the public site');
select tests.authenticate_as('da_a');
select is(tests.pu_move(tests.id('A'), tests.id('FLOW'), 'publish'), 'published', 'DA publishes');
select tests.authenticate_anon();
select is((select slug from public_site.products(tests.pu_dcode(tests.id('A'))) where name_en = 'Portal published product'), 'portal-published-product',
  'published through the portal: anon reads it by its slug');
select tests.authenticate_as('da_a');
select is(portal.product_transition(tests.pu_dcode(tests.id('A')), tests.id('FLOW'), 'withdraw', 'Test over'), 'withdrawn', 'DA withdraws');
select tests.authenticate_anon();
select is((select count(*) from public_site.product(tests.pu_dcode(tests.id('A')), 'portal-published-product')), 0::bigint, 'withdrawn: gone from the public site');
select tests.clear_authentication();

select * from finish();
rollback;
