-- Maintenance mode (DATABASE_DESIGN §3.5; ADR-26): settings platform.maintenance.* (global and per district, the stronger
-- applies), the banner status for the portal, the Super Admin-only screen functions, and the database guard: read-only
-- maintenance refuses writes of everyone except the Super Admin on the pattern tables (authz.module_writable). Every other
-- table relies on the portal-side block for now (OPEN_DECISIONS #371). No district literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.mm_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.mm_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.mm_mode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select core.maintenance_mode(p_district) $$;
-- Security invoker wrapper: runs as the role under test.
create or replace function tests.mm_centre(p_district uuid, p_name text, p_unit uuid)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_centre(tests.mm_code(p_district), null, null, p_name, null, p_unit, 'fpo',
        tests.mm_today() - 400, tests.mm_today() - 420, 7, 'Formed by resolution 1', 'operational', null) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure and defaults =====================================================================
select ok(exists (select 1 from config.setting_definitions where key = 'platform.maintenance.mode' and district_override
                    and district_permission is null and value_type = 'enum'), 'platform.maintenance.mode is described (Super Admin only, district override)');
select is(core.setting('platform.maintenance.mode', null), '"off"'::jsonb, 'seeded platform default: off');
select is(tests.mm_mode(tests.id('A')), 'off', 'no maintenance by default');
select ok(jsonb_typeof(core.setting('platform.onboarding.default_modules', null)) = 'array', 'the onboarding module list is seeded');

-- ===== who may set it ===============================================================================
select tests.authenticate_as('da_a');
select throws_ok(format($$select portal.platform_maintenance_set(%L, 'district', 'read_only', null, null)$$, tests.mm_code(tests.id('A'))),
                 '42501', null, 'District Admin: cannot set maintenance');
select throws_ok(format($$select portal.settings_save(%L, 'platform.maintenance.mode', 'district', '"read_only"', null)$$, tests.mm_code(tests.id('A'))),
                 '42501', null, 'District Admin: nor through the Settings screen');
select is((select mode from portal.maintenance_status(tests.mm_code(tests.id('A')))), 'off', 'District Admin: reads the banner status');
select tests.clear_authentication();
select tests.authenticate_as('state');
select throws_ok($$select * from portal.platform_maintenance()$$, '42501', null, 'State Admin: no maintenance screen');
select tests.clear_authentication();

-- ===== banner in one district ======================================================================
select tests.authenticate_as('super');
select throws_ok(format($$select portal.platform_maintenance_set(%L, 'district', 'paused', null, null)$$, tests.mm_code(tests.id('A'))),
                 '22023', null, 'an unknown mode is refused');
select lives_ok(format($$select portal.platform_maintenance_set(%L, 'district', 'banner', 'Upgrade tonight', 'ఈ రాత్రి అప్‌గ్రేడ్')$$,
                       tests.mm_code(tests.id('A'))), 'Super Admin: banner in A');
select is((select scope from portal.platform_maintenance() where district_code = tests.mm_code(tests.id('A'))), 'district',
          'the screen lists A''s own maintenance');
select tests.clear_authentication();
select tests.authenticate_as('pd_a');
select is((select mode from portal.maintenance_status(tests.mm_code(tests.id('A')))), 'banner', 'PD A: the banner is on in A');
select is((select message_te from portal.maintenance_status(tests.mm_code(tests.id('A')))), 'ఈ రాత్రి అప్‌గ్రేడ్', 'PD A: with the Telugu text');
select is((select read_only_for_me from portal.maintenance_status(tests.mm_code(tests.id('A')))), false, 'a banner does not block writes');
select tests.clear_authentication();
select tests.authenticate_as('pd_b');
select is((select mode from portal.maintenance_status(tests.mm_code(tests.id('B')))), 'off', 'PD B: no banner in B');
select is((select count(*) from portal.maintenance_status(tests.mm_code(tests.id('A')))), 0::bigint, 'PD B: no status of A');
select tests.clear_authentication();

-- ===== read-only in A ===============================================================================
select tests.authenticate_as('super');
select lives_ok(format($$select portal.platform_maintenance_set(%L, 'district', 'read_only', null, null)$$, tests.mm_code(tests.id('A'))),
                'Super Admin: read-only maintenance in A');
select lives_ok($$select tests.mm_centre(tests.id('A'), 'Super Admin centre', tests.id('V1'))$$, 'read-only: the Super Admin still writes');
select tests.clear_authentication();
select tests.authenticate_as('dpm_a');
select is((select read_only_for_me from portal.maintenance_status(tests.mm_code(tests.id('A')))), true, 'DPM A: told that writes are refused');
select throws_ok($$select tests.mm_centre(tests.id('A'), 'Blocked centre', tests.id('V1'))$$, '42501', null,
                 'read-only: DPM A cannot add a centre (pattern table)');
select is((select count(*) from chc.centres where name_en = 'Super Admin centre'), 1::bigint, 'read-only: reads still work');
select tests.clear_authentication();

-- ===== the stronger value wins ========================================================================
select tests.authenticate_as('super');
select lives_ok(format($$select portal.platform_maintenance_set(%L, 'platform', 'banner', 'Platform notice', null)$$, tests.mm_code(tests.id('A'))),
                'Super Admin: platform-wide banner');
select is(tests.mm_mode(tests.id('B')), 'banner', 'B shows the platform banner');
select is(tests.mm_mode(tests.id('A')), 'read_only', 'A keeps its stronger read-only');
select lives_ok(format($$select portal.platform_maintenance_set(%L, 'district', 'off', null, null)$$, tests.mm_code(tests.id('B'))),
                'a district row "off" ...');
select is(tests.mm_mode(tests.id('B')), 'banner', '... cannot switch off a platform-wide maintenance');
select lives_ok(format($$select portal.platform_maintenance_clear(%L)$$, tests.mm_code(tests.id('A'))), 'Super Admin: clears A''s own maintenance');
select is(tests.mm_mode(tests.id('A')), 'banner', 'A follows the platform value again');
select lives_ok(format($$select portal.platform_maintenance_set(%L, 'platform', 'off', null, null)$$, tests.mm_code(tests.id('A'))),
                'Super Admin: platform maintenance off');
select is(tests.mm_mode(tests.id('A')), 'off', 'maintenance over');
select tests.clear_authentication();
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.mm_centre(tests.id('A'), 'After maintenance', tests.id('V1'))$$, 'DPM A writes again');
select tests.clear_authentication();
select ok((select count(*) from audit.events where entity_type = 'core.settings' and after ? 'value') >= 4, 'maintenance changes are audited');

select * from finish();
rollback;
