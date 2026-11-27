-- Import of scheme targets (DATABASE_DESIGN §9.1.1, §14.1.3): programme with a measure and enabled for the district,
-- financial year and quarter, district (empty / Total) or mandal, unit checks and the ₹ lakh conversion, in-file
-- duplicates; matching with the live target; commit needs exchange.import.commit AND proj.target.set AND the delegated
-- target.set (an importer without them cannot commit targets); rollback while untouched. No programme literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.gname(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.name_en from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.xupload(p_district uuid, p_template text, p_headers jsonb, p_rows jsonb)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'targets.csv', 'csv', repeat('34', 32), 1024, null,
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
create or replace function tests.target(p_batch uuid, p_row_no integer)
returns proj.targets language sql stable security definer set search_path = ''
as $$ select t.* from proj.targets t where t.id = (select x.target_id from exchange.import_rows x where x.batch_id = p_batch and x.row_no = p_row_no) $$;
create or replace function tests.prog(p_key text)
returns text language sql stable security definer set search_path = ''
as $$ select p.code from proj.programmes p where p.id = tests.id(p_key) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Programmes from configuration: a count measure and a ₹ crore measure (enabled), one more not enabled, one without measure.
select tests.remember('PC', (select p.id from proj.programmes p join config.indicators i on i.code = p.measure_indicator_code
                              where i.unit = 'count' and p.deleted_at is null order by p.code limit 1));
select tests.remember('PR', (select p.id from proj.programmes p join config.indicators i on i.code = p.measure_indicator_code
                              where i.unit = 'inr_crore' and p.deleted_at is null order by p.code limit 1));
select tests.remember('PX', (select p.id from proj.programmes p where p.measure_indicator_code is not null and p.deleted_at is null
                              and p.id not in (tests.id('PC'), tests.id('PR')) order by p.code limit 1));
insert into proj.programmes (code, category_code, name_en) values ('test.no_measure', 'test.fixture', 'Test programme without a measure');
select tests.remember('PN', (select p.id from proj.programmes p where p.code = 'test.no_measure'));
delete from proj.programme_districts where district_id = tests.id('A') and programme_id = tests.id('PX');
insert into proj.programme_districts (district_id, programme_id) values (tests.id('A'), tests.id('PC')), (tests.id('A'), tests.id('PR'))
on conflict (district_id, programme_id) do update set status = 'enabled';
select ok(tests.id('PC') is not null and tests.id('PR') is not null and tests.id('PX') is not null and tests.id('PN') is not null,
  'the catalogue has count and ₹ crore measures (plus a test programme without measure)');

-- ===== stage ====================================================================================
select tests.create_user('mod_a'); select tests.assign('mod_a', 'module_admin', tests.id('A')); -- uploads but cannot commit (the DPM may commit since OPEN_DECISIONS #281)
select tests.authenticate_as('mod_a');
select tests.remember('T1', tests.xupload(tests.id('A'), 'proj.target', '["Programme","FY","Quarter","Mandal","Target","Unit"]',
  jsonb_build_array(
    jsonb_build_array(tests.prog('PC'), '2026-27', '', tests.gname(tests.id('M1')), '100', ''),
    jsonb_build_array(upper(tests.prog('PC')), '2026-2027', '', 'Total', '400', 'count'),
    jsonb_build_array(tests.prog('PC'), '2026-27', '1', tests.gname(tests.id('M1')), '30', ''),
    jsonb_build_array(tests.prog('PC'), '2026/27', '', tests.gname(tests.id('M1')), '120', ''),
    jsonb_build_array(tests.prog('PC'), '2026-27', '5', tests.gname(tests.id('M1')), '1', ''),
    jsonb_build_array(tests.prog('PC'), '2026-27', '', tests.gname(tests.id('M2')), '12.5', ''),
    jsonb_build_array(tests.prog('PR'), '2026-27', '', tests.gname(tests.id('M1')), '922.55', 'inr lakh'),
    jsonb_build_array(tests.prog('PR'), '2026-27', '', tests.gname(tests.id('M2')), '5', 'count'),
    jsonb_build_array('nope.programme', '2026-27', '', '', '5', ''),
    jsonb_build_array(tests.prog('PX'), '2026-27', '', '', '5', ''),
    jsonb_build_array(tests.prog('PN'), '2026-27', '', '', '5', ''),
    jsonb_build_array(tests.prog('PC'), '2026-28', '', '', '5', ''),
    jsonb_build_array(tests.prog('PC'), '2026-27', '', 'Nowhere', '5', ''))));
select is(tests.xmap(tests.id('A'), tests.id('T1'), '{"programme":"Programme","financial_year":"FY","quarter":"Quarter","mandal":"Mandal","target_value":"Target","unit":"Unit","source_note":{"value":"Test action plan 2026-27"}}') ->> 'insert',
  '4', 'four targets to set');
select is(tests.xaction(tests.id('A'), tests.id('T1'), 2), 'insert', 'the Total row is the district target (programme code without case)');
select is(tests.xaction(tests.id('A'), tests.id('T1'), 3), 'insert', 'a quarter is another period');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 4), 'target_value:duplicate_in_file', 'the same programme, place and period twice (2026/27 = 2026-27)');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 5), 'quarter:range', 'a quarter is 1 to 4');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 6), 'target_value:whole_number', 'a count target is whole');
select is(tests.xaction(tests.id('A'), tests.id('T1'), 7), 'insert', '₹ lakh for a ₹ crore measure is converted');
select is((select (x.mapped ->> '_value')::numeric from exchange.import_rows x where x.batch_id = tests.id('T1') and x.row_no = 7), 9.2255, '... 922.55 lakh = 9.2255 crore');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 8), 'unit:unit_mismatch', 'another unit than the measure is an error');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 9), 'programme:programme_not_found', 'an unknown programme is an error');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 10), 'programme:programme_not_enabled', 'a programme the district does not run is an error');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 11), 'programme:no_measure', 'a programme without a measure takes no target');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 12), 'financial_year:financial_year', 'a wrong financial year is an error');
select is(tests.xerrors(tests.id('A'), tests.id('T1'), 13), 'mandal:mandal_not_found', 'an unknown mandal is an error');

-- ===== commit: exchange.import.commit + proj.target.set + delegated target.set =====================
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T1'))$$, '42501', null, 'Module Admin A cannot commit (no exchange.import.commit)');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T1'))$$, '42501', null,
  'PD A holds exchange.import.commit but not proj.target.set: cannot commit targets');
select throws_ok($$select proj.exchange_target_commit(tests.id('T1'))$$, '42501', null, '... not even by calling the target function');
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('target.set', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: not delegated in district A');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T1'))$$, '42501', null,
  'District Admin A cannot commit while target.set is not delegated in the district');
select tests.clear_authentication();
delete from core.delegation_policies where capability = 'target.set' and district_id = tests.id('A') and effect = 'deny';
select tests.authenticate_as('da_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T1')) ->> 'inserted', '4', 'District Admin A commits the targets');
select is((tests.target(tests.id('T1'), 1)).source_system, 'district_register', 'the target records its source');
select is((tests.target(tests.id('T1'), 1)).import_batch_id, tests.id('T1'), '... and batch');
select is((tests.target(tests.id('T1'), 1)).trust_level, 'reported'::core.trust_level, '... reported');
select is((tests.target(tests.id('T1'), 1)).created_by, tests.uid('da_a'), '... set by the committer');
select is((tests.target(tests.id('T1'), 2)).geo_unit_id, null, 'the district target has no mandal');
select is((tests.target(tests.id('T1'), 3)).quarter, 1::smallint, 'the quarterly target');
select is((tests.target(tests.id('T1'), 7)).target_value, 9.2255::numeric(20, 4), 'the converted ₹ crore value');
select ok((tests.target(tests.id('T1'), 7)).source_note_en like '%922.55 lakh%', 'the source note keeps the ₹ lakh value');

-- ===== an existing target: same value unchanged, another value a conflict ==========================
select tests.clear_authentication();
update proj.targets set trust_level = 'verified', verified_at = now() where id = (tests.target(tests.id('T1'), 1)).id;
select tests.authenticate_as('mod_a');
select tests.remember('T2', tests.xupload(tests.id('A'), 'proj.target', '["Programme","FY","Mandal","Target","Source"]',
  jsonb_build_array(jsonb_build_array(tests.prog('PC'), '2026-27', tests.gname(tests.id('M1')), '110', 'Revised plan'),
                    jsonb_build_array(tests.prog('PC'), '2026-27', '', '400', 'Revised plan'))));
select isnt(tests.xmap(tests.id('A'), tests.id('T2'), '{"programme":"Programme","financial_year":"FY","mandal":"Mandal","target_value":"Target","source_note":"Source"}'), null,
  'validated');
select is(tests.xaction(tests.id('A'), tests.id('T2'), 1), 'conflict', 'another value for a target is a conflict');
select ok(exists (select 1 from exchange.import_rows x, jsonb_array_elements(x.changes) c where x.batch_id = tests.id('T2') and x.row_no = 1
                   and c ->> 'field' = 'trust_level'), '... and says the verified target goes back to reported');
select is(tests.xaction(tests.id('A'), tests.id('T2'), 2), 'unchanged', 'the same value is unchanged');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T2'))$$, '22023', null, 'undecided: no commit');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('T2'), tests.xrowid(tests.id('A'), tests.id('T2'), 1), 'update'), 1, 'use the file');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T2')) ->> 'updated', '1', 'committed');
select is((tests.target(tests.id('T2'), 1)).target_value, 110::numeric(20, 4), 'the new value');
select is((tests.target(tests.id('T2'), 1)).trust_level, 'reported'::core.trust_level, 'back to reported');
select is((tests.target(tests.id('T2'), 1)).source_note_en, 'Revised plan', 'with the file''s source');

-- ===== rollback =================================================================================
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('T1'), 'Wrong file')$$, '55000', null,
  'a target of the first batch changed since: no rollback');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('T2'), 'Wrong file')$$, '42501', null,
  'PD A cannot roll back targets');
select tests.authenticate_as('da_a');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('T2'), 'Wrong file') ->> 'reverted', '1', 'the second batch rolls back');
select is((tests.target(tests.id('T2'), 1)).target_value, 100::numeric(20, 4), 'the previous value is back');
select tests.authenticate_as('mod_a');
select tests.remember('T3', tests.xupload(tests.id('A'), 'proj.target', '["Programme","FY","Mandal","Target","Source"]',
  jsonb_build_array(jsonb_build_array(tests.prog('PC'), '2027-28', tests.gname(tests.id('M2')), '9', 'Next year plan'))));
select is(tests.xmap(tests.id('A'), tests.id('T3'), '{"programme":"Programme","financial_year":"FY","mandal":"Mandal","target_value":"Target","source_note":"Source"}') ->> 'insert',
  '1', 'one more target');
select tests.authenticate_as('da_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('T3')) ->> 'inserted', '1', 'committed');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('T3'), 'Test') ->> 'reverted', '1', 'an untouched batch rolls back');
select ok((tests.target(tests.id('T3'), 1)).deleted_at is not null, 'the target is removed');
select tests.authenticate_as('da_b');
select throws_ok($$select proj.exchange_target_rollback(tests.id('T3'))$$, '42501', null, 'District Admin B cannot touch a batch of A');
select tests.authenticate_as('apm_a');
select throws_ok($$select proj.exchange_target_stage(tests.id('T3'))$$, '42501', null, 'APM A cannot run the stage function');

-- A signed-in user still cannot stamp a portal target with a batch outside a commit.
select tests.authenticate_as('da_a');
select throws_ok(format($$insert into proj.targets (district_id, programme_id, financial_year, target_value, unit, source_note_en, source_system, import_batch_id)
                          values (%L, %L, '2028-29', 1, 'count', 'x', 'district_register', %L)$$, tests.id('A'), tests.id('PC'), tests.id('T1')),
  '42501', null, 'outside a commit, a target with an import stamp is refused by the guard');

select * from finish();
rollback;
