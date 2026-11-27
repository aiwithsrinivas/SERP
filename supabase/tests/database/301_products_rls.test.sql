-- SHG product catalogue slice 1 (DATABASE_DESIGN §10.3): the RLS matrix role x district x action on content.products
-- itself (select / insert / update, no delete), as staff would hit it with the table grants. The functions add nothing to
-- these rights (security invoker). No district, mandal or role literal: pilots and units come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pr_category()
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> 0 ->> 'key' $$;
-- Fixtures as the table owner (no session: the guard treats it as a system load).
create or replace function tests.pr_fixture(p_district uuid, p_slug text, p_status text)
returns uuid language sql volatile security definer set search_path = ''
as $$
  insert into content.products (district_id, slug, category, name_en, producer_type, producer_consent_recorded_at, status, source_system)
  values (p_district, p_slug, tests.pr_category(), 'Fixture ' || p_slug, 'shg', now(), p_status, 'test') returning id
$$;
create or replace function tests.pr_count(p_district uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from content.products where district_id = p_district $$;
create or replace function tests.pr_insert(p_district uuid, p_slug text)
returns void language sql volatile set search_path = ''
as $$ insert into content.products (district_id, slug, category, name_en) values (p_district, p_slug, tests.pr_category(), 'Direct ' || p_slug) $$;
create or replace function tests.pr_rename(p_id uuid, p_name text)
returns bigint language sql volatile set search_path = ''
as $$ with u as (update content.products set name_en = p_name where id = p_id returning 1) select count(*) from u $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.remember('PA_D', tests.pr_fixture(tests.id('A'), 'fixture-a-draft', 'draft'));
select tests.remember('PA_P', tests.pr_fixture(tests.id('A'), 'fixture-a-published', 'published'));
select tests.remember('PB_D', tests.pr_fixture(tests.id('B'), 'fixture-b-draft', 'draft'));
select tests.remember('PB_P', tests.pr_fixture(tests.id('B'), 'fixture-b-published', 'published'));

-- ===== select ======================================================================================
select tests.authenticate_as('dpm_a');
select is(tests.pr_count(tests.id('A')), 2::bigint, 'DPM A reads both products of A (drafts included)');
select is(tests.pr_count(tests.id('B')), 0::bigint, 'DPM A reads nothing of B');
select tests.authenticate_as('pd_a');
select is(tests.pr_count(tests.id('A')), 2::bigint, 'PD A reads A');
select is(tests.pr_count(tests.id('B')), 0::bigint, 'PD A reads nothing of B');
select tests.authenticate_as('da_a');
select is(tests.pr_count(tests.id('A')), 2::bigint, 'DA A reads A');
select tests.authenticate_as('da_b');
select is(tests.pr_count(tests.id('B')), 2::bigint, 'DA B reads B');
select is(tests.pr_count(tests.id('A')), 0::bigint, 'DA B reads nothing of A');
select tests.authenticate_as('apm_a');
select is(tests.pr_count(tests.id('A')), 0::bigint, 'APM A (mandal scope) does not reach district-level products');
select tests.authenticate_as('partner_a');
select is(tests.pr_count(tests.id('A')), 0::bigint, 'partner: no content permission, no product');
select tests.authenticate_as('ce_a');
select is(tests.pr_count(tests.id('A')), 2::bigint, 'content editor A reads A');
select tests.authenticate_as('state');
select is(tests.pr_count(tests.id('A')) + tests.pr_count(tests.id('B')), 4::bigint, 'State Admin reads every district');
select tests.authenticate_as('ended_a');
select is(tests.pr_count(tests.id('A')), 0::bigint, 'an ended assignment reads nothing');
select tests.authenticate_anon();
select is((select count(*) from content.products where district_id = tests.id('A')), 1::bigint, 'anon (direct, column grants): the published product of A only');
select throws_ok($$select producer_institution_id from content.products$$, '42501', null, 'anon cannot select the producer link column');
select throws_ok($$select producer_consent_recorded_at from content.products$$, '42501', null, 'anon cannot select the consent column');
select tests.clear_authentication();

-- ===== insert ======================================================================================
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.pr_insert(tests.id('A'), 'dpm-direct')$$, 'DPM A may insert into A');
select throws_ok($$select tests.pr_insert(tests.id('B'), 'dpm-direct-b')$$, '42501', null, 'DPM A may not insert into B');
select tests.authenticate_as('ce_a');
select lives_ok($$select tests.pr_insert(tests.id('A'), 'ce-direct')$$, 'content editor A may insert into A');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pr_insert(tests.id('A'), 'pd-direct')$$, '42501', null, 'PD A may not insert (no content.page.create)');
select tests.authenticate_as('partner_a');
select throws_ok($$select tests.pr_insert(tests.id('A'), 'partner-direct')$$, '42501', null, 'partner may not insert');
select tests.authenticate_as('dpm_a');
select throws_ok($$insert into content.products (district_id, slug, category, name_en, status) values (tests.id('A'), 'born-published', tests.pr_category(), 'X', 'published')$$,
  '42501', null, 'a user cannot insert a published product (guard)');
select throws_ok($$insert into content.products (district_id, slug, category, name_en) values (tests.id('A'), 'dpm-direct', tests.pr_category(), 'Duplicate')$$,
  '23505', null, 'the slug is unique per district');
select tests.authenticate_as('da_b');
select lives_ok($$insert into content.products (district_id, slug, category, name_en) values (tests.id('B'), 'dpm-direct', tests.pr_category(), 'Same slug in B')$$,
  'the same slug may be used in another district');
select tests.authenticate_anon();
select throws_ok($$select tests.pr_insert(tests.id('A'), 'anon-direct')$$, '42501', null, 'anon may not insert');
select tests.clear_authentication();

-- ===== update ======================================================================================
select tests.authenticate_as('dpm_a');
select is(tests.pr_rename(tests.id('PA_D'), 'Renamed by DPM'), 1::bigint, 'DPM A may change a draft of A');
select is(tests.pr_rename(tests.id('PB_D'), 'Renamed by DPM'), 0::bigint, 'DPM A cannot change a product of B (not visible)');
select throws_ok($$select tests.pr_rename(tests.id('PA_P'), 'Live change by DPM')$$, '42501', null, 'DPM A cannot change a published product (content.publish)');
select tests.authenticate_as('da_a');
select is(tests.pr_rename(tests.id('PA_P'), 'Live change by DA'), 1::bigint, 'DA A may change a published product in place (content.publish)');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pr_rename(tests.id('PA_D'), 'Renamed by PD')$$, '42501', null, 'PD A cannot edit text (no content.page.update)');
select tests.authenticate_as('partner_a');
select is(tests.pr_rename(tests.id('PA_D'), 'x'), 0::bigint, 'partner cannot change anything');
select tests.authenticate_anon();
select throws_ok($$update content.products set name_en = 'x'$$, '42501', null, 'anon cannot update');
select tests.clear_authentication();

-- ===== delete ======================================================================================
select tests.authenticate_as('da_a');
select throws_ok($$delete from content.products where id = tests.id('PA_D')$$, '42501', null, 'no hard delete for staff (soft delete only)');
select tests.clear_authentication();

select * from finish();
rollback;
