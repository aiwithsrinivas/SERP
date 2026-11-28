-- Feature flags (DATABASE_DESIGN §3.5; PLATFORM_CONTROL_INTEGRATIONS_AI §1.2): core.feature_flags with a global row and
-- optional district rows, resolved by core.feature_enabled; RLS matrix (members read global rows, district rows only where
-- the user reaches the district; only the Super Admin writes, always with a reason); the guard (district rows need a
-- global row that allows them; key and district fixed). Seeded flags are configuration. No district literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.ff_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.ff_on(p_key text, p_district uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select core.feature_enabled(p_key, p_district) $$;
create or replace function tests.ff_version(p_key text, p_district uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select f.row_version from core.feature_flags f where f.key = p_key and f.district_id is not distinct from p_district and f.deleted_at is null $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_table('core', 'feature_flags', 'core.feature_flags exists');
select policies_are('core', 'feature_flags', array['feature_flags_select', 'feature_flags_insert', 'feature_flags_update'],
                    'select, insert and update policies only (no delete)');
select has_trigger('core', 'feature_flags', 'feature_flags_90_audit', 'feature flags are audited');
select has_trigger('core', 'feature_flags', 'feature_flags_20_guard', 'the flag guard exists');
select ok(not has_table_privilege('anon', 'core.feature_flags', 'select'), 'anon cannot read flags');
select ok(not has_table_privilege('authenticated', 'core.feature_flags', 'delete'), 'no delete grant');
select is((select count(*) from pg_description d join pg_class c on c.oid = d.objoid
            where c.oid = 'core.feature_flags'::regclass and d.objsubid > 0),
          (select count(*) from information_schema.columns where table_schema = 'core' and table_name = 'feature_flags'),
          'every column has a comment');
select is((select enabled from core.feature_flags where key = 'fieldapp.install_hint' and district_id is null), true,
          'fieldapp.install_hint is seeded on');
select is(tests.ff_on('fieldapp.install_hint', tests.id('A')), true, 'a district without its own row follows the global value');
select is(tests.ff_on('no.such_flag', tests.id('A')), false, 'an unknown flag is off');

-- ===== reads ====================================================================================
-- A test flag and a district row of B (as the owner, like a seed).
insert into core.feature_flags (key, module_key, enabled, name_en, description_en, district_override, reason)
values ('test.flag_one', 'core', false, 'Test flag', 'For pgTAP only', true, 'pgTAP fixture'),
       ('test.flag_fixed', 'core', true, 'Fixed flag', 'Same everywhere', false, 'pgTAP fixture');
insert into core.feature_flags (key, district_id, enabled, reason) values ('test.flag_one', tests.id('B'), true, 'pgTAP: B pilots it');
select is(tests.ff_on('test.flag_one', tests.id('B')), true, 'the district row wins in B');
select is(tests.ff_on('test.flag_one', tests.id('A')), false, '... and A keeps the global value');

select tests.authenticate_as('pd_a');
select is((select count(*) from core.feature_flags where district_id is null and key like 'test.%'), 2::bigint, 'PD A: reads the global rows');
select is((select count(*) from core.feature_flags where district_id = tests.id('B')), 0::bigint, 'PD A: does not see B''s district rows');
select is(portal.feature_enabled(tests.ff_code(tests.id('A')), 'fieldapp.install_hint'), true, 'PD A: featureEnabled for their district');
select is(portal.feature_enabled(tests.ff_code(tests.id('B')), 'test.flag_one'), false, 'PD A: false for a district they cannot see');
select throws_ok(format($$select * from portal.platform_flags(%L)$$, tests.ff_code(tests.id('A'))), '42501', null, 'PD A: no flags screen');
select throws_ok($$insert into core.feature_flags (key, module_key, name_en, reason) values ('test.pd', 'core', 'PD', 'try it')$$,
                 '42501', null, 'PD A: cannot add a flag');
select tests.clear_authentication();

select tests.authenticate_as('pd_b');
select is(portal.feature_enabled(tests.ff_code(tests.id('B')), 'test.flag_one'), true, 'PD B: sees the B value');
select is((select count(*) from core.feature_flags where district_id = tests.id('B')), 1::bigint, 'PD B: reads B''s district row');
select tests.clear_authentication();

select tests.authenticate_as('state');
select throws_ok(format($$select * from portal.platform_flags(%L)$$, tests.ff_code(tests.id('A'))), '42501', null, 'State Admin: no flags screen');
with u as (update core.feature_flags set enabled = true, reason = 'state try' where key = 'test.flag_one' and district_id is null returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change a flag') from u;
select tests.clear_authentication();
select tests.authenticate_as('da_a');
select throws_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'district', true, 'DA try', null)$$, tests.ff_code(tests.id('A'))),
                 '42501', null, 'District Admin: cannot set a flag');
select tests.clear_authentication();

-- ===== the Super Admin writes, with a reason =========================================================
select tests.authenticate_as('super');
select is((select count(*) from portal.platform_flags(tests.ff_code(tests.id('B'))) where key like 'test.%'), 2::bigint, 'Super Admin: lists the flags');
select is((select district_enabled from portal.platform_flags(tests.ff_code(tests.id('B'))) where key = 'test.flag_one'), true,
          'the screen shows B''s own value');
select throws_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'district', true, '', null)$$, tests.ff_code(tests.id('A'))),
                 '22023', null, 'a reason is required');
select throws_ok($$insert into core.feature_flags (key, module_key, name_en) values ('test.no_reason', 'core', 'No reason')$$,
                 '22023', null, 'the guard asks a user for a reason on a direct write too');
select lives_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'district', true, 'Pilot in A too', null)$$, tests.ff_code(tests.id('A'))),
                'Super Admin: switches the flag on for A');
select is(tests.ff_on('test.flag_one', tests.id('A')), true, 'A now has it on');
select throws_ok(format($$select portal.platform_flag_set(%L, 'test.flag_fixed', 'district', false, 'Not allowed', null)$$, tests.ff_code(tests.id('A'))),
                 '23514', null, 'a flag without district override has no district value');
select throws_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'platform', true, 'Stale', %s)$$,
                        tests.ff_code(tests.id('A')), tests.ff_version('test.flag_one', null) + 5),
                 '40001', null, 'a stale global change is refused');
select lives_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'platform', true, 'Everyone now', %s)$$,
                       tests.ff_code(tests.id('A')), tests.ff_version('test.flag_one', null)), 'Super Admin: switches the global value on');
select is(tests.ff_on('test.flag_one', tests.id('A')), true, 'global on');
select lives_ok(format($$select portal.platform_flag_reset(%L, 'test.flag_one', 'Back to the global value', %s)$$,
                       tests.ff_code(tests.id('A')), tests.ff_version('test.flag_one', tests.id('A'))), 'Super Admin: removes A''s own value');
select is((select district_enabled from portal.platform_flags(tests.ff_code(tests.id('A'))) where key = 'test.flag_one'), null,
          'A follows the global value again');
select lives_ok(format($$select portal.platform_flag_set(%L, 'test.flag_one', 'district', false, 'Off in A again', null)$$, tests.ff_code(tests.id('A'))),
                'a removed district value can be set again (the row is revived)');
select is(tests.ff_on('test.flag_one', tests.id('A')), false, 'A off, global on');
select throws_ok(format($$update core.feature_flags set district_id = %L, reason = 'move' where key = 'test.flag_one' and district_id = %L$$,
                        tests.id('B'), tests.id('A')), '22023', null, 'the district of a flag row never changes');
select throws_ok(format($$insert into core.feature_flags (key, district_id, enabled, reason) values ('test.flag_fixed', %L, false, 'try')$$, tests.id('A')),
                 '23514', null, 'the guard refuses a district row for a flag without override');
with u as (update core.feature_flags set record_status = 'inactive', reason = 'kill switch' where key = 'test.flag_one' and district_id is null returning 1)
select is(count(*)::int, 1, 'Super Admin: deactivates the flag') from u;
select is(tests.ff_on('test.flag_one', tests.id('B')), false, 'an inactive flag is off everywhere, district rows included');
select tests.clear_authentication();
select ok((select count(*) from audit.events where entity_type = 'core.feature_flags') >= 4, 'flag changes are audited');

select * from finish();
rollback;
