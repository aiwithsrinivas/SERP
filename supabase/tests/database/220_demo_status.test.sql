-- Demo data banner (migration 20261129200000_portal_demo_status.sql; tools/demo-data, OPEN_DECISIONS #180-#189):
-- portal.demo_status is security invoker, executable by signed-in users only, false by default, true only for the
-- district whose demo.data.present override is true, and null for a district the caller cannot see. No district literal:
-- pilots come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dm_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select has_function('portal', 'demo_status', array['text'], 'portal.demo_status(text) exists');
select is((select prosecdef from pg_proc where oid = 'portal.demo_status(text)'::regprocedure), false, 'portal.demo_status is security invoker');
select ok(has_function_privilege('authenticated', 'portal.demo_status(text)', 'execute'), 'authenticated may execute portal.demo_status');
select ok(not has_function_privilege('anon', 'portal.demo_status(text)', 'execute'), 'anon may not execute portal.demo_status');
select is((select s.value from core.settings s where s.key = 'demo.data.present' and s.district_id is null), 'false'::jsonb,
          'the platform default of demo.data.present is false (seeded)');

-- ===== default: no banner ========================================================================
select tests.authenticate_as('pd_a');
select is(portal.demo_status(tests.dm_code(tests.id('A'))), false, 'PD of A: no demo data by default');
select tests.clear_authentication();

-- ===== the pack's district override (written by the owner, as supabase/demo/load.sql does) =======
insert into core.settings (key, district_id, value, description)
values ('demo.data.present', tests.id('A'), 'true'::jsonb, 'test');

select tests.authenticate_as('pd_a');
select is(portal.demo_status(tests.dm_code(tests.id('A'))), true, 'PD of A: banner on for A');
select is(portal.demo_status(tests.dm_code(tests.id('B'))), null, 'PD of A: B is not visible, so no answer');
select tests.clear_authentication();

select tests.authenticate_as('apm_a');
select is(portal.demo_status(tests.dm_code(tests.id('A'))), true, 'APM of A (mandal scope): banner on for A');
select tests.clear_authentication();

select tests.authenticate_as('pd_b');
select is(portal.demo_status(tests.dm_code(tests.id('B'))), false, 'PD of B: no banner for B');
select tests.clear_authentication();

select tests.authenticate_as('nobody');
select is(portal.demo_status(tests.dm_code(tests.id('A'))), null, 'a user without a role sees no district');
select tests.clear_authentication();

select tests.authenticate_anon();
select throws_ok($$select portal.demo_status('x')$$, '42501', null, 'anon cannot call portal.demo_status');
select tests.clear_authentication();

select * from finish();
rollback;
