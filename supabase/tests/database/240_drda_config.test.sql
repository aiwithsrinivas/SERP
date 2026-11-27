-- DRDA data loads, configuration (migrations 20261129400000-20261129400200; DATABASE_DESIGN §7.3, §14.1.1, §14.5.1):
-- config.designations (structure, RLS: members read, only the Super Admin writes, suggested role templates exist), the
-- widened figure units and four-decimal values, and IFC phase III. No district, mandal or role literal in assertions
-- except role template keys from the seed; pilots and users come from tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dz_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dz_update(p_code text, p_status text)
returns integer language plpgsql volatile set search_path = ''
as $$ declare v integer; begin
  update config.designations set suggestion_status = p_status where code = p_code;
  get diagnostics v = row_count; return v;
end $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== config.designations: structure =========================================================
select has_table('config', 'designations', 'config.designations exists');
select col_is_pk('config', 'designations', 'code', 'code is the primary key');
select is((select relrowsecurity from pg_class where oid = 'config.designations'::regclass), true, 'RLS is enabled');
select is((select count(*) from pg_policies where schemaname = 'config' and tablename = 'designations' and cmd in ('DELETE', 'ALL')),
  0::bigint, 'no delete policy');
select is((select count(*) from pg_policies where schemaname = 'config' and tablename = 'designations'), 3::bigint, 'select, insert and update policies');
select ok(obj_description('config.designations'::regclass) is not null, 'table comment');
select is((select count(*) from information_schema.columns c
            where c.table_schema = 'config' and c.table_name = 'designations'
              and col_description('config.designations'::regclass, c.ordinal_position::int) is null), 0::bigint, 'every column has a comment');
select ok(exists (select 1 from pg_trigger where tgrelid = 'config.designations'::regclass and tgname = 'designations_90_audit'), 'audit trigger');
select is(has_table_privilege('anon', 'config.designations', 'select'), false, 'anon cannot read designations');

-- ===== seed: the organogram =====================================================================
select is((select count(*) from config.designations where deleted_at is null), 31::bigint, '31 designations seeded from the organogram');
select is((select count(*) from config.designations d
            where d.suggested_role_key is not null
              and not exists (select 1 from iam.roles r where r.key = d.suggested_role_key and r.district_id is null and r.deleted_at is null)),
  0::bigint, 'every suggested role is a seeded state role template');
select is((select count(*) from config.designations where suggestion_status <> 'to_confirm'), 0::bigint,
  'every role suggestion awaits the owner (OPEN_DECISIONS #209)');
select is((select count(*) from config.designations where suggested_role_key in
            (select r.key from iam.roles r join iam.role_permissions rp on rp.role_id = r.id
              where rp.permission_code like 'platform.%' and rp.deleted_at is null)), 0::bigint, 'no designation suggests a platform role');
select is((select count(*) from config.designations where name_te is null), 0::bigint, 'every designation has a (working) Telugu name');

-- ===== RLS ======================================================================================
select tests.authenticate_as('apm_a');
select is((select count(*) from config.designations), 31::bigint, 'APM A (a member) reads the vocabulary');
select throws_ok($$insert into config.designations (code, name_en, office, work_level) values ('test_post', 'Test post', 'field', 'village')$$,
  '42501', null, 'APM A cannot add a designation');
select is(tests.dz_update('voa', 'confirmed'), 0,
  'APM A cannot change a designation');
select tests.authenticate_as('state');
select throws_ok($$insert into config.designations (code, name_en, office, work_level) values ('test_post', 'Test post', 'field', 'village')$$,
  '42501', null, 'State Admin cannot add a designation');
select tests.authenticate_as('super');
select lives_ok($$insert into config.designations (code, name_en, office, work_level) values ('test_post', 'Test post', 'field', 'village')$$,
  'Super Admin adds a designation');
select is(tests.dz_update('test_post', 'confirmed'),
  1, 'Super Admin confirms a suggestion');
select throws_ok($$insert into config.designations (code, name_en, office, work_level) values ('bad_level', 'Bad', 'field', 'state')$$,
  '23514', null, 'the working level is from the vocabulary');
select tests.authenticate_as('nobody');
select is((select count(*) from config.designations), 0::bigint, 'a user without an assignment reads nothing');
reset role;
select set_config('request.jwt.claims', '', true);

-- ===== figure units and precision ===============================================================
select ok(pg_get_constraintdef((select oid from pg_constraint where conname = 'indicators_unit_check')) like '%acres%tonnes%',
  'indicators accept the acres and tonnes units');
select ok(pg_get_constraintdef((select oid from pg_constraint where conname = 'aggregate_reports_unit_check')) like '%acres%tonnes%',
  'figures accept the acres and tonnes units');
select ok(pg_get_constraintdef((select oid from pg_constraint where conname = 'targets_unit_check')) like '%acres%tonnes%',
  'targets accept the acres and tonnes units');
select is((select numeric_precision || ',' || numeric_scale from information_schema.columns
            where table_schema = 'proj' and table_name = 'aggregate_reports' and column_name = 'value'), '20,4', 'figure values keep four decimals');
select is((select numeric_precision || ',' || numeric_scale from information_schema.columns
            where table_schema = 'proj' and table_name = 'targets' and column_name = 'target_value'), '20,4', 'target values keep four decimals');
select ok(exists (select 1 from config.indicators where unit = 'acres') and exists (select 1 from config.indicators where unit = 'tonnes'),
  'the seed registers indicators in acres and tonnes');

select tests.authenticate_as('dpm_a');
select lives_ok($$select portal.aggregate_create(tests.dz_dcode(tests.id('A')), 'farm.bamboo_acres', null, null, 99.53, null, null,
  current_date, 'Test period', 'DRDA note (test)', null)$$, 'a DPM records an extent in acres with decimals');
select is((select value from proj.aggregate_reports where indicator_code = 'farm.bamboo_acres' and source_system = 'portal' order by created_at desc limit 1),
  99.53::numeric, 'the extent is stored as entered');
select is((select unit from proj.aggregate_reports where indicator_code = 'farm.bamboo_acres' and source_system = 'portal' order by created_at desc limit 1),
  'acres', 'the unit comes from the indicator');
select lives_ok($$select portal.aggregate_create(tests.dz_dcode(tests.id('A')), 'farm.backyard_poultry_amount_paid', null, null, 0.3024, null, null,
  current_date, 'Test period', 'DRDA note (test): Rs 30.24 lakh', null)$$, 'an amount converted from ₹ lakh keeps four decimals');
select is((select value from proj.aggregate_reports where indicator_code = 'farm.backyard_poultry_amount_paid' and source_system = 'portal' order by created_at desc limit 1),
  0.3024::numeric, '₹30.24 lakh is ₹0.3024 crore, not rounded');

-- ===== IFC phase III ============================================================================
select lives_ok($$select saved_id from portal.ifc_save_cluster(tests.dz_dcode(tests.id('A')), null, null, 'IFC-P3-01', 'Phase three', null, 'III',
  tests.id('M1'), 300, null, null, null, null)$$, 'a DPM registers a Phase III cluster');
select is((portal.ifc_overview(tests.dz_dcode(tests.id('A')), null) #>> '{clusters,phase_iii}')::int, 1, 'the overview counts Phase III');
select ok((portal.ifc_overview(tests.dz_dcode(tests.id('A')), null) -> 'by_mandal' -> 0) ? 'phase_iii', 'the mandal table carries Phase III');
select throws_ok($$select saved_id from portal.ifc_save_cluster(tests.dz_dcode(tests.id('A')), null, null, 'IFC-P4-01', 'Phase four', null, 'IV',
  tests.id('M1'), 300, null, null, null, null)$$, '22023', null, 'phase IV does not exist');

select * from finish();
rollback;
