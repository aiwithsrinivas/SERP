-- Disabled and archived modules are read-only in the database (DATABASE_DESIGN §3.5; ADR-26): the restrictive policies
-- authz.module_writable(<module>, district_id) on the pattern tables of the buyer hub (mkt.*) and the CHC register (chc.*)
-- refuse inserts and updates in a district where the module is disabled or archived, for every role (the Super Admin
-- re-enables the module instead); reads keep working and other districts are not affected. No district literal.
begin;
select no_plan();
select tests.setup_cast();
select tests.create_user('dpm_b');
select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.ma_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.ma_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
-- Security invoker wrappers: they run as the role under test.
create or replace function tests.ma_centre(p_district uuid, p_id uuid, p_name text, p_unit uuid, p_row_version integer default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_centre(tests.ma_code(p_district), p_id, p_row_version, p_name, null, p_unit, 'fpo',
        tests.ma_today() - 400, tests.ma_today() - 420, 7, 'Formed by resolution 1', 'operational', null) $$;
create or replace function tests.ma_buyer(p_district uuid, p_id uuid, p_name text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_buyer(tests.ma_code(p_district), p_id, null, p_name, 'processor', 'Test town',
        case when p_id is null then '+91 90000 00001' end, null, null, null, true) $$;
create or replace function tests.ma_set(p_district uuid, p_key text, p_status text)
returns void language plpgsql volatile security definer set search_path = ''
as $$
begin
  insert into core.district_modules (district_id, module_key, status) values (p_district, p_key, p_status)
  on conflict (district_id, module_key) do update set status = excluded.status, deleted_at = null;
end;
$$;
create or replace function tests.ma_centre_version(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select c.row_version from chc.centres c where c.id = p_id $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select is((select count(*) from pg_policies where schemaname in ('mkt', 'chc') and permissive = 'RESTRICTIVE'
            and (coalesce(with_check, '') like '%module_writable%')), 20::bigint,
          'an insert and an update restrictive policy on each of the ten pattern tables');
select is((select count(*) from pg_policies where schemaname in ('mkt', 'chc') and permissive = 'RESTRICTIVE' and cmd = 'SELECT'),
          0::bigint, 'reads are not restricted');

-- ===== baseline: enabled =========================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('C1', tests.ma_centre(tests.id('A'), null, 'Archive test centre', tests.id('V1')));
select tests.remember('BY1', tests.ma_buyer(tests.id('A'), null, 'Archive test buyer'));
select ok(tests.id('C1') is not null and tests.id('BY1') is not null, 'DPM A: writes a centre and a buyer while both modules are enabled');
select tests.clear_authentication();
select tests.authenticate_as('dpm_b');
select tests.remember('CB', tests.ma_centre(tests.id('B'), null, 'Other district centre', tests.id('VB1')));
select tests.clear_authentication();

-- ===== archived: read-only =========================================================================
select tests.ma_set(tests.id('A'), 'chc', 'archived');
select tests.authenticate_as('dpm_a');
select is((select count(*) from chc.centres where id = tests.id('C1')), 1::bigint, 'archived: DPM A still reads the centre');
select throws_ok($$select tests.ma_centre(tests.id('A'), null, 'New centre', tests.id('V1'))$$, '42501', null,
                 'archived: DPM A cannot add a centre');
select throws_ok($$select tests.ma_centre(tests.id('A'), tests.id('C1'), 'Renamed', tests.id('V1'), tests.ma_centre_version(tests.id('C1')))$$,
                 '42501', null, 'archived: DPM A cannot change a centre');
select throws_ok(format($$update chc.centres set name_en = 'Direct' where id = %L$$, tests.id('C1')), '42501', null,
                 'archived: a direct update is refused too');
select lives_ok($$select tests.ma_buyer(tests.id('A'), tests.id('BY1'), 'Archive test buyer (renamed)')$$,
                'another module (market) in the same district is unaffected');
select tests.clear_authentication();
select tests.authenticate_as('dpm_b');
select lives_ok($$select tests.ma_centre(tests.id('B'), tests.id('CB'), 'Other district centre (renamed)', tests.id('VB1'), tests.ma_centre_version(tests.id('CB')))$$,
                'archived in A only: DPM B still changes centres in B');
select tests.clear_authentication();
select tests.authenticate_as('super');
select throws_ok(format($$update chc.centres set name_en = 'Super' where id = %L$$, tests.id('C1')), '42501', null,
                 'archived: read-only for the Super Admin as well (re-enable the module to write)');
select tests.clear_authentication();

-- ===== disabled: hidden, data kept, no writes ========================================================
select tests.ma_set(tests.id('A'), 'market', 'disabled');
select tests.authenticate_as('dpm_a');
select is((select count(*) from mkt.buyers where id = tests.id('BY1')), 1::bigint, 'disabled: the data is kept');
select throws_ok($$select tests.ma_buyer(tests.id('A'), null, 'Another buyer')$$, '42501', null, 'disabled: DPM A cannot add a buyer');
select throws_ok($$select tests.ma_buyer(tests.id('A'), tests.id('BY1'), 'Renamed again')$$, '42501', null, 'disabled: DPM A cannot change a buyer');
select tests.clear_authentication();
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.ma_buyer(tests.id('A'), null, 'PD buyer')$$, '42501', null, 'disabled: the PD cannot add a buyer either');
select tests.clear_authentication();

-- ===== enabled again: writable ========================================================================
select tests.ma_set(tests.id('A'), 'chc', 'enabled');
select tests.ma_set(tests.id('A'), 'market', 'enabled');
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.ma_centre(tests.id('A'), tests.id('C1'), 'Centre again', tests.id('V1'), tests.ma_centre_version(tests.id('C1')))$$,
                'enabled again: DPM A changes the centre');
select lives_ok($$select tests.ma_buyer(tests.id('A'), null, 'Second buyer')$$, 'enabled again: DPM A adds a buyer');
select tests.clear_authentication();

select * from finish();
rollback;
