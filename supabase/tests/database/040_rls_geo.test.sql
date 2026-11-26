-- RLS matrix for geo.geo_units: district isolation, mandal/village scopes, ancestors for drill-down,
-- LGD lock, anon, Super Admin, and roles without the permission.
begin;
select no_plan();
select tests.setup_cast();

-- Expected counts, computed as the session owner.
select tests.remember('dummy', gen_random_uuid());
create temporary table expected on commit drop as
select (select count(*) from geo.geo_units where district_id = tests.id('A') and valid_to is null) as units_a,
       (select count(*) from geo.geo_units where valid_to is null) as units_all,
       tests.subtree_count(tests.id('M1')) as m1_subtree;
grant select on expected to authenticated;

-- anon ------------------------------------------------------------------------------------------
select tests.authenticate_anon();
select throws_ok($$select count(*) from geo.geo_units$$, '42501', null, 'anon: no access to the geography master');

-- Super Admin / State Admin ---------------------------------------------------------------------
select tests.authenticate_as('super');
select is((select count(*) from geo.geo_units where valid_to is null), (select units_all from expected), 'Super Admin: sees every unit of every district');
select tests.authenticate_as('state');
select is((select count(*) from geo.geo_units where valid_to is null), (select units_all from expected), 'State Admin: sees every unit');

-- District-wide roles ---------------------------------------------------------------------------
select tests.authenticate_as('pd_a');
select is((select count(*) from geo.geo_units), (select units_a from expected), 'PD A: sees all of A''s units');
select is((select count(*) from geo.geo_units where district_id = tests.id('B')), 0::bigint, 'PD A: sees none of B''s units');
select tests.authenticate_as('da_a');
select is((select count(*) from geo.geo_units where district_id <> tests.id('A')), 0::bigint, 'DA A: no other district''s geography');
select tests.authenticate_as('pd_b');
select is((select count(*) from geo.geo_units where district_id = tests.id('A')), 0::bigint, 'PD B: sees none of A''s units (Vizianagaram user never lists Manyam villages, and vice versa)');

-- Geography-scoped roles ------------------------------------------------------------------------
select tests.authenticate_as('apm_a');
select is((select count(*) from geo.geo_units), (select m1_subtree + 1 from expected), 'APM A: own mandal subtree + the district node');
select is((select count(*) from geo.geo_units where id = tests.id('V1')), 1::bigint, 'APM A: sees a village of own mandal');
select is((select count(*) from geo.geo_units where id in (tests.id('M2'), tests.id('V2'))), 0::bigint, 'APM A: does not see another mandal or its villages');
select tests.authenticate_as('crp_a');
select is((select count(*) from geo.geo_units), 3::bigint, 'CRP A: own village + its mandal + district (ancestors for drill-down)');
select is((select count(*) from geo.geo_units where id = tests.id('V2')), 0::bigint, 'CRP A: no other village');

-- No permission ---------------------------------------------------------------------------------
select tests.authenticate_as('partner_a');
select is((select count(*) from geo.geo_units), 0::bigint, 'partner_user: no geography');
select tests.authenticate_as('nobody');
select is((select count(*) from geo.geo_units), 0::bigint, 'no assignment: no geography');

-- Insert ----------------------------------------------------------------------------------------
select tests.authenticate_as('state');
select lives_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
                  values (tests.id('A'), 'habitation', tests.id('V1'), 'h_test1', 'Test habitation', 'manual')$$,
  'State Admin: can add a habitation (geo.unit.create)');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
                   values (tests.id('B'), 'habitation', tests.id('V1'), 'h_test2', 'Cross-district', 'manual')$$,
  '23514', null, 'a unit cannot hang under another district''s parent');
select tests.authenticate_as('da_a');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
                   values (tests.id('A'), 'habitation', tests.id('V1'), 'h_test3', 'By DA', 'manual')$$,
  '42501', null, 'DA A: cannot insert units directly (no geo.unit.create; manual additions go through approval)');
select tests.authenticate_as('apm_a');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
                   values (tests.id('A'), 'habitation', tests.id('V1'), 'h_test4', 'By APM', 'manual')$$,
  '42501', null, 'APM A: cannot insert units');

-- Update ----------------------------------------------------------------------------------------
select tests.authenticate_as('da_a');
with u as (update geo.geo_units set name_te = 'పరీక్ష' where id = tests.id('V1') returning 1)
select is(count(*)::int, 1, 'DA A: can set the Telugu name of an LGD village in A') from u;
select throws_ok($$update geo.geo_units set name_en = 'Renamed' where id = tests.id('V1')$$,
  '42501', null, 'DA A: LGD names are locked (correction request instead)');
select throws_ok($$update geo.geo_units set code = 'v000' where id = tests.id('V1')$$,
  '42501', null, 'DA A: LGD codes are locked');
with u as (update geo.geo_units set name_te = 'పరీక్ష' where id = tests.id('VB1') returning 1)
select is(count(*)::int, 0, 'DA A: cannot update B''s units') from u;
select tests.authenticate_as('apm_a');
with u as (update geo.geo_units set name_te = 'x' where id = tests.id('V1') returning 1)
select is(count(*)::int, 0, 'APM A: read-only on geography (no geo.unit.update)') from u;
select tests.authenticate_as('pd_a');
with u as (update geo.geo_units set name_te = 'x' where district_id = tests.id('A') returning 1)
select is(count(*)::int, 0, 'PD A: read-only on geography') from u;
select tests.authenticate_as('state');
select throws_ok($$update geo.geo_units set name_en = 'Renamed by state' where id = tests.id('V1')$$,
  '42501', null, 'State Admin: LGD names are locked for State Admin too');
select tests.authenticate_as('super');
with u as (update geo.geo_units set name_en = name_en || ' (corrected)' where id = tests.id('V1') returning 1)
select is(count(*)::int, 1, 'Super Admin: may correct an LGD unit (audited)') from u;

select tests.clear_authentication();
select * from finish();
rollback;
