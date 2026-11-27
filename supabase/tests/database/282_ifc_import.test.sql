-- Import of IFC clusters and cluster areas (DATABASE_DESIGN §9.1.1, §14.5.1): clusters matched by code, then by name inside
-- the primary mandal; phases; the FPO by official code; covered counts with date and source; areas with villages by LGD
-- name inside the mandal (unmatched = reported, never guessed); commit with the IFC write rights; rollback while untouched.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.gname(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.name_en from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.glgd(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.lgd_code from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.xupload(p_district uuid, p_template text, p_headers jsonb, p_rows jsonb)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'ifc.csv', 'csv', repeat('ab', 32), 1024, null,
                                p_headers::text, p_rows::text)
$$;
create or replace function tests.xmap(p_district uuid, p_batch uuid, p_mapping jsonb)
returns jsonb language sql volatile set search_path = ''
as $$ select portal.exchange_map(tests.dcode(p_district), p_batch, p_mapping::text) $$;
create or replace function tests.xaction(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select r.action from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.xerrors(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select string_agg(e ->> 'column' || ':' || (e ->> 'code'), ',' order by e ->> 'column')
        from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r, jsonb_array_elements(r.errors) e where r.row_no = p_row_no $$;
create or replace function tests.xrowid(p_district uuid, p_batch uuid, p_row_no integer)
returns uuid language sql stable set search_path = ''
as $$ select r.id from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.cluster(p_code text)
returns ifc.clusters language sql stable security definer set search_path = ''
as $$ select c.* from ifc.clusters c where upper(c.cluster_code) = upper(p_code) order by c.created_at desc limit 1 $$;
create or replace function tests.areas(p_cluster uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from ifc.cluster_areas a where a.cluster_id = p_cluster and a.deleted_at is null $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.create_user('dpmpd');
select tests.assign('dpmpd', 'dpm', tests.id('A'));
select tests.assign('dpmpd', 'project_director', tests.id('A'));

select tests.authenticate_as('dpm_a');
select tests.remember('FPO', (select saved_id from portal.inst_save(tests.dcode(tests.id('A')), null, null, 'fpo', tests.id('M1'), 'FPO-I1', 'IFC Test FPO',
                                                                  null, null, 'active', null, null)));
select tests.clear_authentication();
insert into ifc.clusters (district_id, geo_unit_id, cluster_code, name_en, phase, target_households)
values (tests.id('A'), tests.id('M2'), 'T-IFC-OLD', 'Old Cluster', 'I', 100);

-- ===== clusters =================================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('L1', tests.xupload(tests.id('A'), 'ifc.cluster', '["Code","Name","Mandal","Phase","FPO","Target HH","Covered","As on","Source"]',
  jsonb_build_array(
    jsonb_build_array('t-ifc-01', 'New Cluster', tests.gname(tests.id('M1')), '3', 'FPO-I1', '250', '', '', ''),
    jsonb_build_array('', 'old cluster', tests.gname(tests.id('M2')), '', '', '', '40', to_char(current_date - 3, 'DD/MM/YYYY'), 'APM visit'),
    jsonb_build_array('T-IFC-02', 'Phaseless', tests.gname(tests.id('M1')), '', '', '', '', '', ''),
    jsonb_build_array('', 'Codeless', tests.gname(tests.id('M1')), 'II', '', '', '', '', ''),
    jsonb_build_array('T-IFC-03', 'Bad phase', tests.gname(tests.id('M1')), 'IV', '', '', '', '', ''),
    jsonb_build_array('T-IFC-04', 'No date', tests.gname(tests.id('M1')), 'I', '', '', '25', '', ''),
    jsonb_build_array('T-IFC-01', 'Again', tests.gname(tests.id('M1')), 'I', '', '', '', '', ''),
    jsonb_build_array('T-IFC-05', 'Other FPO', tests.gname(tests.id('M1')), 'I', 'NOPE', '', '', '', ''))));
select is(tests.xmap(tests.id('A'), tests.id('L1'), '{"cluster_code":"Code","name_en":"Name","mandal":"Mandal","phase":"Phase","fpo_code":"FPO","target_households":"Target HH","covered_households":"Covered","covered_as_of":"As on","covered_source":"Source"}') ->> 'insert',
  '1', 'one new cluster');
select is(tests.xaction(tests.id('A'), tests.id('L1'), 1), 'insert', 'phase 3 is III; the FPO by official code');
select is((select x.mapped ->> '_phase' from exchange.import_rows x where x.batch_id = tests.id('L1') and x.row_no = 1), 'III', 'phase normalised');
select is(tests.xaction(tests.id('A'), tests.id('L1'), 2), 'update', 'name inside the primary mandal matches; a dated covered count fills');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 3), 'phase:required', 'a new cluster needs a phase');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 4), 'cluster_code:code_required', 'a new cluster needs a code');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 5), 'phase:choice', 'an unknown phase is an error');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 6), 'covered_as_of:as_of_required,covered_source:source_required', 'a count needs its date and source');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 7), 'cluster_code:duplicate_in_file', 'the same code twice in the file');
select is(tests.xerrors(tests.id('A'), tests.id('L1'), 8), 'fpo_code:institution_not_found', 'an unknown FPO is an error');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('L1'))$$, '42501', null,
  'PD A cannot commit clusters (no ifc.cluster.create)');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('L1')) ->> 'inserted', '1', 'committed by a holder of both rights');
select is((tests.cluster('T-IFC-01')).phase, 'III', 'the cluster is phase III');
select is((tests.cluster('T-IFC-01')).linked_fpo_institution_id, tests.id('FPO'), 'linked to the FPO');
select is((tests.cluster('T-IFC-01')).geo_unit_id, tests.id('M1'), 'in its primary mandal');
select is((tests.cluster('T-IFC-OLD')).covered_households, 40, 'the existing cluster got its covered count');
select is((tests.cluster('T-IFC-OLD')).covered_source, 'APM visit', '... with its source');

-- A newer covered count is an update ("newer"); another target is a conflict.
select tests.authenticate_as('dpm_a');
select tests.remember('L2', tests.xupload(tests.id('A'), 'ifc.cluster', '["Code","Name","Mandal","Covered","As on","Source","Target HH"]',
  jsonb_build_array(jsonb_build_array('T-IFC-OLD', 'Old Cluster', tests.gname(tests.id('M2')), '55', to_char(current_date - 1, 'DD/MM/YYYY'), 'APM visit 2', ''),
                    jsonb_build_array('T-IFC-01', 'New Cluster', tests.gname(tests.id('M1')), '', '', '', '300'))));
select isnt(tests.xmap(tests.id('A'), tests.id('L2'), '{"cluster_code":"Code","name_en":"Name","mandal":"Mandal","covered_households":"Covered","covered_as_of":"As on","covered_source":"Source","target_households":"Target HH"}'),
  null, 'validated');
select is(tests.xaction(tests.id('A'), tests.id('L2'), 1), 'update', 'a later dated count replaces the older one without a conflict');
select is(tests.xaction(tests.id('A'), tests.id('L2'), 2), 'conflict', 'another target is a conflict');
select is((select x.match_kind from exchange.import_rows x where x.batch_id = tests.id('L2') and x.row_no = 2), 'official_code', 'matched by code');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('L2'), tests.xrowid(tests.id('A'), tests.id('L2'), 2), 'skip'), 1, 'keep the target');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('L2')), '{"inserted": 0, "updated": 1, "skipped": 1}'::jsonb, 'one updated, one skipped');
select is((tests.cluster('T-IFC-01')).target_households, 250, 'the skipped target is kept');

-- ===== cluster areas ============================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('A1', tests.xupload(tests.id('A'), 'ifc.cluster_area', '["Code","Cluster","Mandal","Village"]',
  jsonb_build_array(
    jsonb_build_array('T-IFC-01', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1'))),
    jsonb_build_array('', 'New Cluster', tests.glgd(tests.id('M1')), 'Nowhere village'),
    jsonb_build_array('T-IFC-01', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V2'))),
    jsonb_build_array('T-IFC-01', '', tests.gname(tests.id('M2')), tests.gname(tests.id('V2'))),
    jsonb_build_array('T-IFC-01', '', tests.gname(tests.id('M1')), ''),
    jsonb_build_array('T-IFC-99', '', tests.gname(tests.id('M1')), ''),
    jsonb_build_array('t-ifc-01', '', tests.gname(tests.id('M1')), upper(tests.gname(tests.id('V1')))))));
select is(tests.xmap(tests.id('A'), tests.id('A1'), '{"cluster_code":"Code","cluster_name":"Cluster","mandal":"Mandal","village":"Village"}') ->> 'insert',
  '2', 'two areas to add');
select is(tests.xaction(tests.id('A'), tests.id('A1'), 1), 'insert', 'a village of the mandal by its LGD name');
select is(tests.xerrors(tests.id('A'), tests.id('A1'), 2), 'village:village_not_found', 'an unknown village is reported, never guessed');
select is(tests.xerrors(tests.id('A'), tests.id('A1'), 3), 'village:village_not_found', 'a village of another mandal is not taken');
select is(tests.xaction(tests.id('A'), tests.id('A1'), 4), 'insert', 'a village in a further mandal');
select is(tests.xaction(tests.id('A'), tests.id('A1'), 5), 'unchanged', 'the primary mandal itself is not an extra area');
select is(tests.xerrors(tests.id('A'), tests.id('A1'), 6), 'cluster_code:cluster_not_found', 'an unknown cluster is an error');
select is(tests.xerrors(tests.id('A'), tests.id('A1'), 7), 'village:duplicate_in_file', 'the same area twice in the file');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('A1')) ->> 'inserted', '2', 'areas committed');
select is(tests.areas((tests.cluster('T-IFC-01')).id), 2::bigint, 'the cluster covers two areas');

select tests.authenticate_as('dpm_a');
select tests.remember('A2', tests.xupload(tests.id('A'), 'ifc.cluster_area', '["Code","Mandal","Village"]',
  jsonb_build_array(jsonb_build_array('T-IFC-01', tests.gname(tests.id('M1')), tests.gname(tests.id('V1'))))));
select is(tests.xmap(tests.id('A'), tests.id('A2'), '{"cluster_code":"Code","mandal":"Mandal","village":"Village"}') ->> 'unchanged', '1',
  'an area already recorded is unchanged');

-- ===== rollback ================================================================================
select tests.authenticate_as('dpmpd');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('L1'), 'Wrong file')$$, '55000', null,
  'areas now refer to a cluster of the batch: no rollback');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('A1'), 'Wrong file') ->> 'reverted', '2', 'the areas roll back');
select is(tests.areas((tests.cluster('T-IFC-01')).id), 0::bigint, 'the areas are removed');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('L1'), 'Wrong file')$$, '55000', null,
  'the old cluster changed again (batch L2): the first batch can no longer be rolled back');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('L2'), 'Wrong file') ->> 'reverted', '1', 'the later batch rolls back first');
select is((tests.cluster('T-IFC-OLD')).covered_households, 40, 'the older count is back');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('L1'), 'Wrong file')$$, '55000', null,
  'a later change counts even when it was rolled back: the first batch stays');
select ok((tests.cluster('T-IFC-01')).deleted_at is null, 'its new cluster stays');
select tests.authenticate_as('dpm_a');
select tests.remember('L3', tests.xupload(tests.id('A'), 'ifc.cluster', '["Code","Name","Mandal","Phase"]',
  jsonb_build_array(jsonb_build_array('T-IFC-09', 'Short-lived cluster', tests.gname(tests.id('M2')), 'Phase 2'))));
select is(tests.xmap(tests.id('A'), tests.id('L3'), '{"cluster_code":"Code","name_en":"Name","mandal":"Mandal","phase":"Phase"}') ->> 'insert', '1', 'one more cluster');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('L3')) ->> 'inserted', '1', 'committed');
select is((tests.cluster('T-IFC-09')).phase, 'II', '"Phase 2" is II');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('L3'), 'Test') ->> 'reverted', '1', 'an untouched batch rolls back');
select ok((tests.cluster('T-IFC-09')).deleted_at is not null, 'the cluster is removed');
select tests.authenticate_as('apm_a');
select throws_ok($$select ifc.exchange_commit(tests.id('A2'))$$, '42501', null, 'APM A cannot run the commit function');
select tests.authenticate_as('da_b');
select throws_ok($$select ifc.exchange_stage(tests.id('A2'))$$, '42501', null, 'District Admin B cannot validate a batch of A');

select * from finish();
rollback;
