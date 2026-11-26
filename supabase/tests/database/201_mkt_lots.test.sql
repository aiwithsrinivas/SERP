-- Buyer hub slice 1 (DATABASE_DESIGN §14.6.1; ADR-19; OPEN_DECISIONS #32, #143, #146): the commodity register, buyer lots
-- and their hidden producers. RLS matrix role x own / other district x action through the portal.mkt_* functions; the
-- quantity rule; the APM check (not your own last change) and the PD publish (checked, not by the checker); withdraw with
-- a reason; edits refused while published and making a lot an unchecked draft; producers by link role and district.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('ma_a');     select tests.assign('ma_a', 'module_admin', tests.id('A'));
select tests.create_user('dc_a');     select tests.assign('dc_a', 'district_coordinator', tests.id('A'), tests.id('M1'));
select tests.create_user('anchor_a'); select tests.assign('anchor_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('apm2_a');   select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));
select tests.create_user('dpm_b');    select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.mk_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.mk_year()
returns integer language sql stable set search_path = ''
as $$ select extract(year from (now() at time zone 'Asia/Kolkata'))::integer $$;
create or replace function tests.mk_rv(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select row_version from mkt.lots where id = p_id $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.mk_commodity(p_code text, p_kind text, p_name text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_commodity(null, null, p_code, p_kind, p_name, null, null, 10, true) $$;
create or replace function tests.mk_lot(p_district uuid, p_id uuid, p_unit uuid, p_kind text, p_commodity uuid, p_stage text,
                                        p_low numeric, p_high numeric, p_qty numeric, p_capacity text default null, p_variety text default 'Local')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_lot(tests.mk_dcode(p_district), p_id, case when p_id is null then null else tests.mk_rv(p_id) end,
        p_kind, p_commodity, p_unit, p_variety, p_stage, p_low, p_high, p_qty, null, p_capacity, '[10, 11, 12]'::jsonb, tests.mk_year(),
        'FAQ', '["Organic (PGS-India)"]'::jsonb, '50 kg bags', null, 'internal note') $$;
create or replace function tests.mk_step(p_district uuid, p_id uuid, p_step text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.mkt_lot_step(tests.mk_dcode(p_district), p_id, p_step, p_note) $$;
create or replace function tests.mk_inst(p_district uuid, p_type text, p_unit uuid, p_name text, p_code text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.inst_save(tests.mk_dcode(p_district), null, null, p_type, p_unit, p_code, p_name, null, null,
                                            'active', null, null) $$;
create or replace function tests.mk_producer(p_district uuid, p_lot uuid, p_inst uuid)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_add_producer(tests.mk_dcode(p_district), p_lot, p_inst, 5, 'confirmed by phone') $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== commodity register (state level) ============================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.mk_commodity('test_rice', 'produce', 'Test rice')$$, '42501', null, 'DPM: cannot add a commodity (state level)');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.mk_commodity('test_rice', 'produce', 'Test rice')$$, '42501', null, 'PD: cannot add a commodity');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.mk_commodity('test_rice', 'produce', 'Test rice')$$, '42501', null, 'District Admin: cannot add a commodity');
select tests.authenticate_as('state');
select tests.remember('CR', tests.mk_commodity('test_rice', 'produce', 'Test rice'));
select tests.remember('CP', tests.mk_commodity('test_pickle', 'product', 'Test pickle'));
select tests.authenticate_as('super');
select tests.remember('CS', tests.mk_commodity('test_jobwork', 'service', 'Test job-work'));
select throws_ok($$select tests.mk_commodity('test_rice', 'produce', 'Again')$$, '23505', null, 'a commodity code is unique');
select throws_ok($$select tests.mk_commodity('Bad Code', 'produce', 'x')$$, '22023', null, 'a commodity code is lower case');
select throws_ok($$select saved_id from portal.mkt_save_commodity(tests.id('CR'), null, 'test_rice', 'product', 'Test rice', null, null, 10, true)$$,
  '22023', null, 'the kind of a commodity is fixed');
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.mkt_commodities(false)), 3::bigint, 'DPM: reads the commodity register');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.mkt_commodities(false)), 0::bigint, 'CRP: no market permission, no commodity');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.mkt_commodities(false)), 0::bigint, 'partner: no commodity');

-- ===== who may create a lot =========================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('L1', tests.mk_lot(tests.id('A'), null, tests.id('V1'), 'produce', tests.id('CR'), 'expected', 40, 60, null));
select tests.remember('L2', tests.mk_lot(tests.id('A'), null, tests.id('M2'), 'produce', tests.id('CR'), 'stock', null, null, 12));
select tests.remember('L3', tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'service', tests.id('CS'), null, null, null, null, '8 hours a day'));
select is((select status from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'draft', 'DPM A: a new lot is a draft');
select is((select trust_level from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'reported', 'a new lot is reported');
select is((select code from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))),
  tests.mk_dcode(tests.id('A')) || '-test-rice-' || tests.mk_year() || '-001', 'the code is district - commodity - season year - sequence');
select is((select code from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L2'))),
  tests.mk_dcode(tests.id('A')) || '-test-rice-' || tests.mk_year() || '-002', 'the sequence counts per district, commodity and year');
select is((select mandal_id from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), tests.id('M1'), 'a village lot is listed under its mandal');
select is((select months from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), array[10, 11, 12]::smallint[], 'months stored');
select is((select certifications from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), array['Organic (PGS-India)'], 'certifications stored');

-- The quantity rule (portal validation, then the table constraint).
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'expected', 60, 40, null)$$,
  '22023', null, 'expected: low above high is refused');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'expected', null, null, 12)$$,
  '22023', null, 'expected: exact tonnes without a range is refused');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'stock', 10, 20, null)$$,
  '22023', null, 'stock: a range without the tonnes in hand is refused');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'service', tests.id('CS'), null, null, null, null, null)$$,
  '22023', null, 'service: the capacity is required');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'product', tests.id('CR'), 'stock', null, null, 3)$$,
  '22023', null, 'the commodity must be of the lot''s kind');
select throws_ok($$insert into mkt.lots (district_id, geo_unit_id, code, kind, commodity_id, stage, qty_low_t, qty_high_t, qty_t, months, season_year)
  values (tests.id('A'), tests.id('M1'), 'x', 'produce', tests.id('CR'), 'expected', 10, 20, 15, '{1}', 2026)$$,
  '23514', null, 'table rule: an expected lot has no exact tonnes');
select throws_ok($$insert into mkt.lots (district_id, geo_unit_id, code, kind, commodity_id, stage, qty_t, months, season_year, status)
  values (tests.id('A'), tests.id('M1'), 'x', 'produce', tests.id('CR'), 'stock', 5, '{1}', 2026, 'published')$$,
  '42501', null, 'a user cannot insert a published lot');
select throws_ok($$select saved_id from portal.mkt_save_lot(tests.mk_dcode(tests.id('A')), null, null, 'produce', tests.id('CR'), tests.id('M1'),
  null, 'stock', null, null, 5, null, null, '[13]'::jsonb, tests.mk_year(), null, null, null, null, null)$$, '22023', null, 'months are 1 to 12');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('MB1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '22023', null, 'a place of another district is refused');
select throws_ok($$select tests.mk_lot(tests.id('B'), null, tests.id('MB1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '42501', null, 'DPM A: cannot create in B (district not in scope)');

select tests.authenticate_as('pd_a');
select tests.remember('L4', tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'product', tests.id('CP'), 'stock', null, null, 2));
select ok(tests.id('L4') is not null, 'PD A: enters a lot');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '42501', null, 'APM A: cannot enter a lot');
select tests.authenticate_as('ma_a');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '42501', null, 'Module Admin A: cannot enter a lot');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '42501', null, 'District Admin A: cannot enter a lot');
select tests.authenticate_as('state');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('M1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '42501', null, 'State Admin: cannot enter a lot');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.mk_lot(tests.id('A'), null, tests.id('V1'), 'produce', tests.id('CR'), 'stock', null, null, 5)$$,
  '22023', null, 'CRP A: cannot enter a lot (the commodity register is not even visible)');
select tests.authenticate_as('dpm_b');
select tests.remember('LB', tests.mk_lot(tests.id('B'), null, tests.id('MB1'), 'produce', tests.id('CR'), 'stock', null, null, 7));
select is((select code from portal.mkt_lots(tests.mk_dcode(tests.id('B')), tests.id('LB'))),
  tests.mk_dcode(tests.id('B')) || '-test-rice-' || tests.mk_year() || '-001', 'district B numbers its own lots');

-- ===== who sees what =================================================================================
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 4::bigint, 'DPM A: sees every lot of A');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('B')), null)), 0::bigint, 'DPM A: sees no lot of B');
select is(portal.mkt_overview(tests.mk_dcode(tests.id('B'))), null, 'DPM A: no overview of B');
select is((select (portal.mkt_overview(tests.mk_dcode(tests.id('A'))) #>> '{lots,to_check}')::int), 4, 'DPM A: four lots to check');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 4::bigint, 'PD A: sees every lot of A');
select tests.authenticate_as('da_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 4::bigint, 'District Admin A: reads every lot');
select tests.authenticate_as('ma_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 4::bigint, 'Module Admin A: reads every lot');
select tests.authenticate_as('state');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 4::bigint, 'State Admin: reads the lots of A');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('B')), null)), 1::bigint, 'State Admin: reads the lots of B');
select tests.authenticate_as('apm_a');
select is((select array_agg(id order by id) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)),
  (select array_agg(x order by x) from unnest(array[tests.id('L1'), tests.id('L3'), tests.id('L4')]) x),
  'APM A: sees only the lots of own mandal');
select tests.authenticate_as('dc_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 3::bigint, 'District Coordinator A: own mandal only');
select tests.authenticate_as('anchor_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 3::bigint, 'IFC Anchor A: own mandal only');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'CRP A: sees no lot');
select is(portal.mkt_overview(tests.mk_dcode(tests.id('A'))) #>> '{lots,total}', '0', 'CRP A: the overview counts nothing');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'partner: sees no lot');
select tests.authenticate_as('ce_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'public website editor: sees no lot');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'District Admin B: sees no lot of A');
select tests.authenticate_as('ended_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'ended assignment: sees nothing');
select tests.authenticate_as('future_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), null)), 0::bigint, 'future assignment: sees nothing');
select tests.authenticate_anon();
select throws_ok($$select count(*) from mkt.lots$$, '42501', null, 'anon: no access to mkt.lots');
select throws_ok($$select count(*) from mkt.lot_producers$$, '42501', null, 'anon: no access to mkt.lot_producers');
select throws_ok($$select count(*) from mkt.commodities$$, '42501', null, 'anon: no access to mkt.commodities');

-- ===== the APM check ================================================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'check')$$, '42501', null, 'DPM A: cannot check (no mkt.lot.check)');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'publish')$$, '42501', null, 'DPM A: cannot publish');
select tests.authenticate_as('apm2_a');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'check')$$, 'P0002', null, 'APM of another mandal: the lot is not found');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'publish')$$, '42501', null, 'APM A: cannot publish');
select is(tests.mk_step(tests.id('A'), tests.id('L1'), 'check', 'Business plan and CRP crop update'), 'draft', 'APM A: checks a lot of own mandal');
select is((select verified_by from mkt.lots where id = tests.id('L1')), tests.uid('apm_a'), 'checker stamped from the session');
select is((select trust_level from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'verified', 'a checked lot is verified');
select is((select check_note from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'Business plan and CRP crop update', 'the check note is kept');
select is((select checked_by_me from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), true, 'the record shows it was my check');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'check')$$, '22023', null, 'a lot is checked once');
select lives_ok($$update mkt.lots set verified_by = tests.uid('pd_a') where id = tests.id('L1')$$, 'a direct write of the checker is ignored');
select is((select verified_by from mkt.lots where id = tests.id('L1')), tests.uid('apm_a'), 'the checker stays the APM');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L4'), 'check')$$, '42501', null, 'PD A: cannot check a lot they entered (separation of duties)');
select is(tests.mk_step(tests.id('A'), tests.id('L2'), 'check', 'Weighment slip 42'), 'draft', 'PD A: checks a lot the DPM entered');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L2'), 'publish')$$, '42501', null, 'PD A: cannot publish a lot they checked themselves');

-- ===== publish and withdraw =========================================================================
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L3'), 'publish')$$, '22023', null, 'an unchecked lot cannot be published');
select throws_ok($$update mkt.lots set status = 'published' where id = tests.id('L3')$$, '22023', null, 'not even by a direct update');
select is(tests.mk_step(tests.id('A'), tests.id('L1'), 'publish'), 'published', 'PD A: publishes the lot the APM checked');
select is((select published_by from mkt.lots where id = tests.id('L1')), tests.uid('pd_a'), 'publisher stamped from the session');
select is((select trust_level from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'published', 'a published lot is on the trust ladder''s top');
select lives_ok($$update mkt.lots set published_at = now() - interval '1 year' where id = tests.id('L1')$$, 'a direct write of the publish stamp is ignored');
select is((select published_at > now() - interval '1 hour' from mkt.lots where id = tests.id('L1')), true, 'the publish stamp is unchanged');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.mk_lot(tests.id('A'), tests.id('L1'), tests.id('V1'), 'produce', tests.id('CR'), 'expected', 50, 70, null)$$,
  '22023', null, 'DPM A: a published lot cannot be changed (withdraw first)');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'withdraw', 'Sold out')$$, '42501', null, 'DPM A: cannot withdraw');
select throws_ok($$select portal.mkt_remove_lot(tests.mk_dcode(tests.id('A')), tests.id('L1'), 'mistake')$$, '22023', null,
  'a published lot cannot be removed');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.mk_step(tests.id('A'), tests.id('L1'), 'withdraw')$$, '22023', null, 'withdrawing needs a reason');
select is(tests.mk_step(tests.id('A'), tests.id('L1'), 'withdraw', 'Harvest delayed'), 'withdrawn', 'PD A: withdraws with a reason');
select is((select withdrawn_reason from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'Harvest delayed', 'the reason is kept');
select is((select trust_level from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'verified', 'a withdrawn lot stays checked');
select is(tests.mk_step(tests.id('A'), tests.id('L1'), 'publish'), 'published', 'PD A: a withdrawn, still-checked lot can be published again');
select is(tests.mk_step(tests.id('A'), tests.id('L1'), 'withdraw', 'Price talks paused'), 'withdrawn', 'and withdrawn again');

-- An edit of a withdrawn lot makes it an unchecked draft.
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.mk_lot(tests.id('A'), tests.id('L1'), tests.id('V1'), 'produce', tests.id('CR'), 'expected', 50, 70, null)$$,
  'DPM A: changes a withdrawn lot');
select is((select status || '/' || trust_level || '/' || coalesce(verified_at::text, 'unchecked')
             from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 'draft/reported/unchecked',
  'the edit makes it an unchecked draft');
select is((select published_at from mkt.lots where id = tests.id('L1')), null, 'and clears the publish stamps');
select throws_ok($$select saved_id from portal.mkt_save_lot(tests.mk_dcode(tests.id('A')), tests.id('L1'), 1, 'produce', tests.id('CR'), tests.id('V1'),
  null, 'stock', null, null, 5, null, null, '[1]'::jsonb, tests.mk_year(), null, null, null, null, null)$$, '40001', null, 'a stale row version is refused');
select throws_ok($$select saved_id from portal.mkt_save_lot(tests.mk_dcode(tests.id('A')), tests.id('L1'), null, 'product', tests.id('CP'), tests.id('V1'),
  null, 'stock', null, null, 5, null, null, '[1]'::jsonb, tests.mk_year(), null, null, null, null, null)$$, '22023', null, 'kind and commodity are fixed');
select throws_ok($$update mkt.lots set code = 'other-code' where id = tests.id('L1')$$, '42501', null, 'the code is fixed');

-- Uncheck: the checker's permission, then the lot needs a new check.
select tests.authenticate_as('pd_a');
select is(tests.mk_step(tests.id('A'), tests.id('L2'), 'uncheck'), 'draft', 'PD A: unchecks a lot');
select is((select verified_at from mkt.lots where id = tests.id('L2')), null, 'the check is cleared');

-- Removal of a draft entered by mistake.
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.mkt_remove_lot(tests.mk_dcode(tests.id('A')), tests.id('L3'), ' ')$$, '22023', null, 'removing needs a reason');
select ok(portal.mkt_remove_lot(tests.mk_dcode(tests.id('A')), tests.id('L3'), 'Entered twice'), 'DPM A: removes a draft with a reason');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L3'))), 0::bigint, 'a removed lot is no longer listed');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.mkt_remove_lot(tests.mk_dcode(tests.id('A')), tests.id('L4'), 'not mine')$$, '42501', null, 'APM A: cannot remove a lot');

-- ===== hidden producers ==============================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('FPO1', tests.mk_inst(tests.id('A'), 'fpo', tests.id('M1'), 'Producer FPO one', 'MK-FPO-1'));
select tests.remember('SHG2', tests.mk_inst(tests.id('A'), 'shg', tests.id('V2'), 'Producer SHG two', 'MK-SHG-2'));
select tests.remember('ZS', tests.mk_inst(tests.id('A'), 'zs', tests.id('DA'), 'Federation (not a producer)', 'MK-ZS-1'));
select tests.authenticate_as('dpm_b');
select tests.remember('FPOB', tests.mk_inst(tests.id('B'), 'fpo', tests.id('MB1'), 'Producer FPO of B', 'MK-FPO-B'));
select tests.authenticate_as('dpm_a');
select tests.remember('P1', tests.mk_producer(tests.id('A'), tests.id('L1'), tests.id('FPO1')));
select tests.remember('P2', tests.mk_producer(tests.id('A'), tests.id('L1'), tests.id('SHG2')));
select throws_ok($$select tests.mk_producer(tests.id('A'), tests.id('L1'), tests.id('FPO1'))$$, '23505', null, 'a producer is on a lot once');
select throws_ok($$select tests.mk_producer(tests.id('A'), tests.id('L1'), tests.id('ZS'))$$, '23514', null,
  'a type without the link role mkt_producer is refused (configuration)');
select throws_ok($$select tests.mk_producer(tests.id('A'), tests.id('L1'), tests.id('FPOB'))$$, '23514', null, 'an institution of another district is refused');
select is((select geo_path from mkt.lot_producers where id = tests.id('P1')), tests.path(tests.id('V1')), 'a producer entry follows the lot''s place');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 2::bigint, 'DPM A: sees the two producers');
select is((select name_en from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1')) where id = tests.id('P1')), 'Producer FPO one',
  'the producer''s name is shown to staff');
select is((select producers from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 2::bigint, 'the lot counts its producers');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 2::bigint, 'APM A: sees the producers of a lot in own mandal');
select throws_ok($$select tests.mk_producer(tests.id('A'), tests.id('L4'), tests.id('FPO1'))$$, '42501', null, 'APM A: cannot add producers');
select tests.authenticate_as('apm2_a');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 0::bigint, 'APM of another mandal: no producer');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 0::bigint, 'District Admin B: no producer of A');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 0::bigint, 'CRP A: no producer');
select tests.authenticate_as('dpm_a');
select throws_ok($$update mkt.lot_producers set institution_id = tests.id('SHG2') where id = tests.id('P1')$$, '42501', null, 'the institution of an entry is fixed');
select throws_ok($$select portal.mkt_remove_producer(tests.mk_dcode(tests.id('A')), tests.id('P2'), '')$$, '22023', null, 'removing a producer needs a reason');
select ok(portal.mkt_remove_producer(tests.mk_dcode(tests.id('A')), tests.id('P2'), 'Group withdrew'), 'DPM A: removes a producer with a reason');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 1::bigint, 'one producer left');

-- Moving the lot moves its producer entries.
select lives_ok($$select saved_id from portal.mkt_save_lot(tests.mk_dcode(tests.id('A')), tests.id('L1'), null, 'produce', tests.id('CR'), tests.id('M2'),
  null, 'expected', 50, 70, null, null, null, '[10, 11]'::jsonb, tests.mk_year(), null, null, null, null, null)$$, 'DPM A: moves the lot to another mandal');
select is((select geo_path from mkt.lot_producers where id = tests.id('P1')), tests.path(tests.id('M2')), 'its producer entries follow');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.mkt_lots(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 0::bigint, 'APM A: the moved lot left their scope');
select tests.authenticate_as('apm2_a');
select is((select count(*) from portal.mkt_lot_producers(tests.mk_dcode(tests.id('A')), tests.id('L1'))), 1::bigint, 'APM of the new mandal: sees it');

-- ===== preview and history ===========================================================================
select tests.authenticate_as('pd_a');
select is(portal.mkt_lot_preview(tests.mk_dcode(tests.id('A')), tests.id('L1')) ->> 'location_level', 'district', 'preview: the district level by default');
select ok(not (portal.mkt_lot_preview(tests.mk_dcode(tests.id('A')), tests.id('L1')) ?| array['geo_unit_id', 'mandal_id', 'notes', 'producers']),
  'preview: no place, note or producer key');
select ok(position('Producer FPO one' in portal.mkt_lot_preview(tests.mk_dcode(tests.id('A')), tests.id('L1'))::text) = 0,
  'preview: no producer name');
select is((select array_agg(event order by event) from portal.mkt_history(tests.mk_dcode(tests.id('A')), 'lot', tests.id('L1'))
            where item_type = 'lot'),
  array['checked', 'created', 'edited', 'edited', 'published', 'published', 'withdrawn', 'withdrawn'], 'history of the lot: every step once');
select ok(exists (select 1 from portal.mkt_history(tests.mk_dcode(tests.id('A')), 'lot', tests.id('L1'))
                   where event = 'producer_removed' and note = 'Group withdrew'), 'history: the producer removal with its reason');
select ok(not exists (select 1 from portal.mkt_history(tests.mk_dcode(tests.id('A')), 'lot', tests.id('L1')) where event = 'edited' and cardinality(fields) = 0),
  'history: every edit lists its changed fields');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.mkt_history(tests.mk_dcode(tests.id('A')), 'lot', tests.id('L1'))), 0::bigint, 'CRP A: no history');

select tests.clear_authentication();
select * from finish();
rollback;
