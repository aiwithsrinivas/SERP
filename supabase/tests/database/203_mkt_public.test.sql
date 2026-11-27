-- Buyer hub slice 1, the public read surface (ADR-19; DATABASE_DESIGN §14.6.1; OPEN_DECISIONS #140, #141):
--  * anon reads published lots of a site-enabled district only, through public_site.buyer_lots / buyer_lot;
--  * drafts, checked drafts, withdrawn and removed lots never appear; another district's lots never appear;
--  * no result holds a producer name, institution, mandal or village (checked against the actual names);
--  * the location follows core.settings mkt.buyer.reveal_level (district default, state = no district name);
--  * a district whose public site is switched off shows nothing; anon still cannot touch schema mkt.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('dpm_b'); select tests.assign('dpm_b', 'dpm', tests.id('B'));
select tests.create_user('apm_b'); select tests.assign('apm_b', 'apm', tests.id('B'), tests.id('MB1'));

create or replace function tests.mp_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.mp_unit_names(p_district uuid)
returns text[] language sql stable security definer set search_path = ''
as $$ select array_agg(g.name_en) from geo.geo_units g where g.district_id = p_district and g.level in ('mandal', 'village') and g.valid_to is null $$;
create or replace function tests.mp_set_level(p_district uuid, p_level text)
returns void language sql volatile security definer set search_path = ''
as $$
  insert into core.settings (key, district_id, value, description) values ('mkt.buyer.reveal_level', p_district, to_jsonb(p_level), 'test override')
  on conflict on constraint settings_key_district_uniq do update set value = excluded.value, deleted_at = null
$$;
create or replace function tests.mp_site(p_district uuid, p_on boolean)
returns void language sql volatile security definer set search_path = ''
as $$
  insert into core.settings (key, district_id, value, description) values ('public_site.enabled', p_district, to_jsonb(p_on), 'test override')
  on conflict on constraint settings_key_district_uniq do update set value = excluded.value, deleted_at = null
$$;
-- Security invoker wrappers.
create or replace function tests.mp_lot(p_district uuid, p_unit uuid, p_commodity uuid, p_qty numeric)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_lot(tests.mp_dcode(p_district), null, null, 'produce', p_commodity, p_unit, 'Bold grain', 'stock',
        null, null, p_qty, null, null, '[3, 4]'::jsonb, 2026, 'FAQ', '[]'::jsonb, '50 kg bags', null, 'INTERNAL NOTE never public') $$;
create or replace function tests.mp_step(p_district uuid, p_id uuid, p_step text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.mkt_lot_step(tests.mp_dcode(p_district), p_id, p_step, p_note) $$;
create or replace function tests.mp_code(p_district uuid, p_id uuid)
returns text language sql stable security definer set search_path = ''
as $$ select code from mkt.lots where id = p_id and district_id = p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Fixtures: one commodity; in A a published lot with two producers, a checked draft, an unchecked draft, a withdrawn lot
-- and a removed one; in B a published lot.
select tests.authenticate_as('state');
select tests.remember('CR', (select saved_id from portal.mkt_save_commodity(null, null, 'test_maize', 'produce', 'Test maize', 'మొక్కజొన్న', null, 10, true)));
select tests.authenticate_as('dpm_a');
select tests.remember('FPO1', (select saved_id from portal.inst_save(tests.mp_dcode(tests.id('A')), null, null, 'fpo', tests.id('M1'), 'MP-FPO-1',
  'Hidden Producer Company One', null, null, 'active', null, null)));
select tests.remember('SHG1', (select saved_id from portal.inst_save(tests.mp_dcode(tests.id('A')), null, null, 'shg', tests.id('V1'), 'MP-SHG-1',
  'Hidden Women Group Two', null, null, 'active', null, null)));
select tests.remember('PUB', tests.mp_lot(tests.id('A'), tests.id('V1'), tests.id('CR'), 12));
select tests.remember('CHK', tests.mp_lot(tests.id('A'), tests.id('M1'), tests.id('CR'), 3));
select tests.remember('DRF', tests.mp_lot(tests.id('A'), tests.id('M2'), tests.id('CR'), 4));
select tests.remember('WDN', tests.mp_lot(tests.id('A'), tests.id('M1'), tests.id('CR'), 5));
select tests.remember('DEL', tests.mp_lot(tests.id('A'), tests.id('M1'), tests.id('CR'), 6));
select ok((select saved_id from portal.mkt_add_producer(tests.mp_dcode(tests.id('A')), tests.id('PUB'), tests.id('FPO1'), 8, 'Hidden note')) is not null, 'producer one');
select ok((select saved_id from portal.mkt_add_producer(tests.mp_dcode(tests.id('A')), tests.id('PUB'), tests.id('SHG1'), 4, null)) is not null, 'producer two');
select ok(portal.mkt_remove_lot(tests.mp_dcode(tests.id('A')), tests.id('DEL'), 'Entered by mistake'), 'a draft removed');
select tests.authenticate_as('apm_a');
select is(tests.mp_step(tests.id('A'), tests.id('PUB'), 'check', 'Weighment slip'), 'draft', 'APM checks the lot to publish');
select is(tests.mp_step(tests.id('A'), tests.id('CHK'), 'check'), 'draft', 'APM checks a lot that stays a draft');
select is(tests.mp_step(tests.id('A'), tests.id('WDN'), 'check'), 'draft', 'APM checks the lot to withdraw');
select tests.authenticate_as('pd_a');
select is(tests.mp_step(tests.id('A'), tests.id('PUB'), 'publish'), 'published', 'PD publishes');
select is(tests.mp_step(tests.id('A'), tests.id('WDN'), 'publish'), 'published', 'PD publishes the second lot');
select is(tests.mp_step(tests.id('A'), tests.id('WDN'), 'withdraw', 'Sold'), 'withdrawn', 'and withdraws it');
select tests.authenticate_as('dpm_b');
select tests.remember('PUBB', tests.mp_lot(tests.id('B'), tests.id('MB1'), tests.id('CR'), 9));
select tests.authenticate_as('apm_b');
select is(tests.mp_step(tests.id('B'), tests.id('PUBB'), 'check'), 'draft', 'APM B checks');
select tests.authenticate_as('pd_b');
select is(tests.mp_step(tests.id('B'), tests.id('PUBB'), 'publish'), 'published', 'PD B publishes');

-- ===== anon ==========================================================================================
select tests.authenticate_anon();
select is((select array_agg(code) from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), array[tests.mp_code(tests.id('A'), tests.id('PUB'))],
  'anon: only the published lot of A is listed (no draft, checked draft, withdrawn or removed lot)');
select is((select array_agg(code) from public_site.buyer_lots(tests.mp_dcode(tests.id('B')))), array[tests.mp_code(tests.id('B'), tests.id('PUBB'))],
  'anon: B lists its own published lot only');
select is((select count(*) from public_site.buyer_lot(tests.mp_dcode(tests.id('A')), tests.mp_code(tests.id('A'), tests.id('PUB')))), 1::bigint,
  'anon: the lot page of a published lot');
select is((select count(*) from public_site.buyer_lot(tests.mp_dcode(tests.id('A')), tests.mp_code(tests.id('A'), tests.id('CHK')))), 0::bigint,
  'anon: a checked draft has no lot page');
select is((select count(*) from public_site.buyer_lot(tests.mp_dcode(tests.id('A')), tests.mp_code(tests.id('A'), tests.id('WDN')))), 0::bigint,
  'anon: a withdrawn lot has no lot page');
select is((select count(*) from public_site.buyer_lot(tests.mp_dcode(tests.id('A')), tests.mp_code(tests.id('B'), tests.id('PUBB')))), 0::bigint,
  'anon: another district''s lot is not served under this district');
select is((select count(*) from public_site.buyer_lot(tests.mp_dcode(tests.id('A')), null)), 0::bigint, 'anon: no lot code, no lot');
select is((select count(*) from public_site.buyer_lots('no-such-district')), 0::bigint, 'anon: an unknown district has no lots');

select is((select qty_t from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 12.00::numeric, 'in stock: the exact tonnes');
select is((select stage from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 'stock', 'the stage');
select is((select commodity_name_te from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 'మొక్కజొన్న', 'the Telugu commodity name');
select is((select months from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), array[3, 4]::smallint[], 'the months');
select is((select location_level || ':' || location_name_en from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))),
  'district:' || (select name_en from core.districts where id = tests.id('A')), 'location: the district by default');
select ok((select checked_on is not null from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 'the date the DRDA checked it');

-- No producer, institution, mandal, village or note anywhere in the public result.
select ok(position('Hidden Producer Company One' in (select string_agg(to_jsonb(l)::text, ' ') from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l)) = 0,
  'no producer name (FPO) in any public result');
select ok(position('Hidden Women Group Two' in (select string_agg(to_jsonb(l)::text, ' ') from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l)) = 0,
  'no producer name (SHG) in any public result');
select ok(position('INTERNAL NOTE' in (select string_agg(to_jsonb(l)::text, ' ') from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l)) = 0,
  'no internal note in any public result');
select ok(position('Weighment' in (select string_agg(to_jsonb(l)::text, ' ') from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l)) = 0,
  'no check note in any public result');
select is((select count(*) from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l, unnest(tests.mp_unit_names(tests.id('A'))) n(name)
            where position(n.name in (to_jsonb(l) - 'location_name_en' - 'location_name_te')::text) > 0), 0::bigint,
  'no LGD mandal or village name of the district in any public result (beside the district name itself)');
select ok(not ((select to_jsonb(l) from public_site.buyer_lots(tests.mp_dcode(tests.id('A'))) l) ?| array['producers', 'institution_id', 'geo_unit_id',
  'geo_path', 'mandal_id', 'mandal_name_en', 'village', 'notes', 'check_note', 'verified_by', 'published_by', 'id', 'district_id']),
  'no producer, place, note, staff or id key in the public record');

select throws_ok($$select count(*) from mkt.lots$$, '42501', null, 'anon still cannot read mkt.lots');
select throws_ok($$select * from mkt.public_lot_projection(tests.id('A'), null, false)$$, '42501', null, 'anon cannot call the projection (drafts) directly');
select is((select count(*) from authz.public_buyer_lots(tests.id('A'), null)), 1::bigint, 'the helper itself returns published lots only');

-- ===== reveal level: state ===========================================================================
select tests.clear_authentication();
select tests.mp_set_level(tests.id('A'), 'state');
select tests.authenticate_anon();
select is((select location_level from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 'state', 'reveal level state');
select is((select location_name_en from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), null, 'state level: no district name');
select is((select location_level from public_site.buyer_lots(tests.mp_dcode(tests.id('B')))), 'district', 'B keeps the platform default');
select tests.clear_authentication();
-- Since the settings registry (20261130500000) the validation trigger refuses a finer level for every writer; the
-- defensive read is still tested on a row written with the trigger off (as a legacy row would be).
select throws_ok($$select tests.mp_set_level(tests.id('A'), 'mandal')$$, '22023', null, 'a finer level is refused when written');
alter table core.settings disable trigger settings_20_validate;
select tests.mp_set_level(tests.id('A'), 'mandal');
alter table core.settings enable trigger settings_20_validate;
select tests.authenticate_anon();
select is((select location_level from public_site.buyer_lots(tests.mp_dcode(tests.id('A')))), 'district',
  'an unknown or finer level reads as district (finer needs a new ADR)');

-- ===== site switched off ==============================================================================
select tests.clear_authentication();
select tests.mp_site(tests.id('B'), false);
select tests.authenticate_anon();
select is((select count(*) from public_site.buyer_lots(tests.mp_dcode(tests.id('B')))), 0::bigint, 'a district whose site is off shows no lot');
select is((select count(*) from authz.public_buyer_lots(tests.id('B'), null)), 0::bigint, 'not even through the helper');

-- ===== staff preview matches the public projection ====================================================
select tests.authenticate_as('pd_a');
select is((portal.mkt_lot_preview(tests.mp_dcode(tests.id('A')), tests.id('CHK')) ->> 'code'), tests.mp_code(tests.id('A'), tests.id('CHK')),
  'staff preview a checked draft as the public would see it');
select is((select array_agg(k order by k) from jsonb_object_keys(portal.mkt_lot_preview(tests.mp_dcode(tests.id('A')), tests.id('CHK'))) k),
  (select array_agg(a.name::text order by a.name) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     cross join lateral unnest(p.proargnames, p.proargmodes::text[]) a(name, mode)
    where n.nspname = 'public_site' and p.proname = 'buyer_lots' and a.mode = 't'), 'the preview has exactly the public columns');

select tests.clear_authentication();
select * from finish();
rollback;
