-- SHG product catalogue slice 1 (DATABASE_DESIGN §10.3): the internal producer link and the photo. A product may link the
-- producer group in the Institution Registry (types with the link role product_producer: SHG, FPO, VO; same district;
-- readable by the user); the link sets the public producer type; a mismatch, another district, an MS or a group the user
-- cannot see is refused. The photo must be an image of the same district. Staff see the producer; nothing here is public.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pp_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pp_cat()
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> 1 ->> 'key' $$;
create or replace function tests.pp_inst(p_district uuid, p_unit uuid, p_type text, p_name text, p_code text)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into inst.institutions (district_id, geo_unit_id, type_code, name_en, official_code, status, source_system)
  values (p_district, p_unit, p_type, p_name, p_code, 'active', 'test') returning id
$$;
create or replace function tests.pp_media(p_district uuid, p_kind text)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into content.media (district_id, kind, usage, storage_path, mime_type, status)
  values (p_district, p_kind, 'post_image', 'd/x/content/2026/' || gen_random_uuid() || '.jpg', 'image/jpeg', 'draft') returning id
$$;
create or replace function tests.pp_save(p_district uuid, p_id uuid, p_name text, p_type text, p_inst uuid, p_row_version integer default null)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.product_save(tests.pp_dcode(p_district), p_id, p_row_version, null, tests.pp_cat(), p_name, null, false,
    null, null, null, null, null, null, null, null, null, p_type, p_inst, current_date, null, null, 10, false)
$$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.remember('SHG_A', tests.pp_inst(tests.id('A'), tests.id('V1'), 'shg', 'Test SHG of A (internal)', 'TEST-SHG-A-1'));
select tests.remember('FPO_A', tests.pp_inst(tests.id('A'), tests.id('M1'), 'fpo', 'Test FPO of A (internal)', 'TEST-FPO-A-1'));
select tests.remember('MS_A', tests.pp_inst(tests.id('A'), tests.id('M2'), 'ms', 'Test MS of A', 'TEST-MS-A-1'));
select tests.remember('SHG_B', tests.pp_inst(tests.id('B'), tests.id('VB1'), 'shg', 'Test SHG of B', 'TEST-SHG-B-1'));
select tests.remember('IMG_A', tests.pp_media(tests.id('A'), 'image'));
select tests.remember('PDF_A', tests.pp_media(tests.id('A'), 'pdf'));
select tests.remember('IMG_B', tests.pp_media(tests.id('B'), 'image'));

select tests.authenticate_as('dpm_a');
-- The link sets the type, whatever the form sent.
select tests.remember('PS', tests.pp_save(tests.id('A'), null, 'Turmeric Powder', 'fpo', tests.id('SHG_A')));
select is((select producer_type from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PS'))), 'shg', 'the linked SHG sets the producer type');
select is((select producer_name_en from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PS'))), 'Test SHG of A (internal)', 'staff see the linked producer');
select is((select producer_official_code from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PS'))), 'TEST-SHG-A-1', 'staff see its code');
select tests.remember('PF', tests.pp_save(tests.id('A'), null, 'Ragi Flour', null, tests.id('FPO_A')));
select is((select producer_type from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PF'))), 'fpo', 'an FPO may be linked');
select throws_ok($$select tests.pp_save(tests.id('A'), null, 'MS product', null, tests.id('MS_A'))$$, '22023', null,
  'an MS is not a producer type of the catalogue (refused)');
select throws_ok($$select tests.pp_save(tests.id('A'), null, 'Other district', null, tests.id('SHG_B'))$$, '22023', null,
  'a group of another district is refused');
-- Direct writes go through the triggers.
select throws_ok($$update content.products set producer_type = 'fpo' where id = tests.id('PS')$$, '23514', null,
  'the producer type must match the linked group (rule trigger)');
select throws_ok($$update content.products set producer_institution_id = tests.id('MS_A'), producer_type = 'shg' where id = tests.id('PS')$$, '23514', null,
  'a type without the link role product_producer is refused (institution reference trigger)');
select throws_ok($$update content.products set producer_institution_id = tests.id('SHG_B') where id = tests.id('PS')$$, '23514', null,
  'another district''s group is refused (institution reference trigger)');
-- Unlinking keeps a typed producer.
select tests.remember('PS', tests.pp_save(tests.id('A'), tests.id('PS'), 'Turmeric Powder', 'shg', null, 1));
select is((select producer_institution_id from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PS'))), null::uuid, 'the link can be removed');
select is((select producer_type from portal.products(tests.pp_dcode(tests.id('A')), tests.id('PS'))), 'shg', 'the producer type stays');

-- An APM cannot link a group outside their mandal (security invoker: not visible).
select tests.authenticate_as('apm_a');
select throws_ok($$insert into content.products (district_id, slug, category, name_en, producer_type, producer_institution_id)
                   values (tests.id('A'), 'apm-link', tests.pp_cat(), 'APM', 'fpo', tests.id('FPO_A'))$$, '42501', null,
  'APM: district-level products are not theirs to add');

-- Photo rules.
select tests.authenticate_as('dpm_a');
select lives_ok($$update content.products set image_media_id = tests.id('IMG_A') where id = tests.id('PF')$$, 'an image of the same district may be the photo');
select throws_ok($$update content.products set image_media_id = tests.id('PDF_A') where id = tests.id('PS')$$, '23514', null, 'a PDF is not a photo');
select throws_ok($$update content.products set image_media_id = tests.id('IMG_B') where id = tests.id('PS')$$, '23514', null, 'another district''s image is refused');

-- Working-translation flag.
select lives_ok($$update content.products set te_working_translation = true where id = tests.id('PS')$$, 'the flag may be set');
select is((select te_working_translation from content.products where id = tests.id('PS')), false, 'the flag is cleared without a Telugu name');
select lives_ok($$update content.products set name_te = 'పసుపు', te_working_translation = true where id = tests.id('PS')$$, 'a Telugu name with the flag');
select is((select te_working_translation from content.products where id = tests.id('PS')), true, 'the flag is kept with a Telugu name');
select tests.clear_authentication();

select * from finish();
rollback;
