-- Platform Control → Districts (DATABASE_DESIGN §3.5; ADR-11, ADR-26; migrations 20261201200000, 20261201200100): only the
-- Super Admin (platform.district.manage) lists, edits, changes the status of (with a reason; suspension typed), adds domains
-- to and onboards districts; the LGD code never changes; the State Admin, District Admin and PD are refused, also on a
-- direct table write. A planned district stays invisible to anon after onboarding. No district literal: pilots and planned
-- districts are picked from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pc_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pc_version(p_district uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select d.row_version from core.districts d where d.id = p_district $$;
create or replace function tests.pc_district(p_district uuid)
returns core.districts language sql stable security definer set search_path = ''
as $$ select d from core.districts d where d.id = p_district $$;
create or replace function tests.pc_module(p_district uuid, p_key text)
returns text language sql stable security definer set search_path = ''
as $$ select core.module_status(p_key, p_district) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Two planned districts registered from LGD that are not onboarded (configuration order).
select tests.remember('P1', (select id from core.districts where status = 'planned' and onboarded_at is null order by lgd_code limit 1));
select tests.remember('P2', (select id from core.districts where status = 'planned' and onboarded_at is null order by lgd_code offset 1 limit 1));
insert into core.district_domains (hostname, district_id, is_primary, status) values ('pc-a.test.invalid', tests.id('A'), true, 'active');

-- ===== structure ================================================================================
select has_column('core', 'districts', 'status_reason', 'core.districts.status_reason exists');
select has_column('core', 'districts', 'onboarded_at', 'core.districts.onboarded_at exists');
select has_trigger('core', 'districts', 'districts_20_platform_guard', 'the district guard trigger exists');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and (p.proname like 'platform\_%' or p.proname in ('district_modules', 'district_module_set',
                  'module_states', 'feature_enabled', 'maintenance_status')) and p.prosecdef), 0::bigint,
          'every Platform Control portal function is security invoker');
select ok(not has_function_privilege('anon', 'portal.platform_districts()', 'execute'), 'anon cannot call portal.platform_districts');
select ok(exists (select 1 from iam.permissions where code = 'platform.district.manage'), 'platform.district.manage is seeded');
select is((select array_agg(distinct r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
            where rp.permission_code like 'platform.%' and rp.deleted_at is null and r.district_id is null),
          array['platform_super_admin'], 'platform.* codes are bundled only to the Super Admin template');

-- ===== reads: Super Admin only ================================================================
select tests.authenticate_as('super');
select is((select count(*) from portal.platform_districts()), (select count(*) from core.districts where deleted_at is null),
          'Super Admin: lists every district');
select is((select status from portal.platform_districts() where id = tests.id('A')), 'pilot', 'the list shows the status');
select is((select domains_active from portal.platform_districts() where id = tests.id('A')), 1, 'the list counts active domains');
select is(portal.platform_district(tests.pc_code(tests.id('A'))) ->> 'lgd_code', (tests.pc_district(tests.id('A'))).lgd_code,
          'Super Admin: opens a district record');
select throws_ok($$select portal.platform_district('no-such-district')$$, 'P0002', null, 'an unknown district is not found');
select ok((portal.platform_overview() -> 'districts' ->> 'pilot')::int >= 2, 'the overview counts districts per status');
select tests.clear_authentication();

select tests.authenticate_as('state');
select throws_ok($$select * from portal.platform_districts()$$, '42501', null, 'State Admin: no Platform Control districts list');
select throws_ok($$select portal.platform_overview()$$, '42501', null, 'State Admin: no overview');
select tests.clear_authentication();
select tests.authenticate_as('da_a');
select throws_ok($$select * from portal.platform_districts()$$, '42501', null, 'District Admin: no districts list');
select throws_ok(format($$select portal.platform_district(%L)$$, tests.pc_code(tests.id('A'))), '42501', null, 'District Admin: not even their own record here');
select tests.clear_authentication();
select tests.authenticate_as('pd_a');
select throws_ok($$select * from portal.platform_onboard_options()$$, '42501', null, 'PD: no onboarding list');
select tests.clear_authentication();

-- ===== the status guard (direct writes) ========================================================
select tests.authenticate_as('da_a');
select throws_ok(format($$update core.districts set status = 'live', status_reason = 'go live' where id = %L$$, tests.id('A')),
                 '42501', null, 'District Admin: cannot change the status of their district, even with core.district.update');
select throws_ok(format($$update core.districts set lgd_code = '999999' where id = %L$$, tests.id('A')),
                 '42501', null, 'District Admin: the LGD code never changes');
with u as (update core.districts set branding = branding || '{"accent":"river"}' where id = tests.id('A') returning 1)
select is(count(*)::int, 1, 'District Admin: branding of their own district stays writable (unchanged rule)') from u;
select tests.clear_authentication();
select tests.authenticate_as('state');
select throws_ok(format($$update core.districts set status = 'suspended', status_reason = 'state' where id = %L$$, tests.id('B')),
                 '42501', null, 'State Admin: cannot change a district status');
select tests.clear_authentication();
select tests.authenticate_as('super');
select throws_ok(format($$update core.districts set lgd_code = '999999' where id = %L$$, tests.id('A')),
                 '42501', null, 'Super Admin: the LGD code never changes either');
select throws_ok(format($$update core.districts set status = 'live', status_reason = null where id = %L$$, tests.id('B')),
                 '22023', null, 'Super Admin: a status change needs a reason');
select throws_ok(format($$update core.districts set status_changed_at = now() where id = %L$$, tests.id('B')),
                 '42501', null, 'the status stamp is set only with a status change');

-- ===== status through the portal ===============================================================
select throws_ok(format($$select portal.platform_district_status(%L, %s, 'suspended', 'Audit of accounts', null)$$,
                        tests.pc_code(tests.id('B')), tests.pc_version(tests.id('B'))),
                 '22023', null, 'suspending needs the district code typed');
select throws_ok(format($$select portal.platform_district_status(%L, %s, 'suspended', 'no', %L)$$,
                        tests.pc_code(tests.id('B')), tests.pc_version(tests.id('B')), tests.pc_code(tests.id('B'))),
                 '22023', null, 'a reason of at least 3 characters is required');
select throws_ok(format($$select portal.platform_district_status(%L, %s, 'live', 'Stale version', null)$$,
                        tests.pc_code(tests.id('B')), tests.pc_version(tests.id('B')) - 1),
                 '40001', null, 'a stale row version is refused');
select lives_ok(format($$select portal.platform_district_status(%L, %s, 'suspended', 'Audit of accounts', %L)$$,
                       tests.pc_code(tests.id('B')), tests.pc_version(tests.id('B')), tests.pc_code(tests.id('B'))),
                'Super Admin: suspends a district with a reason and the typed code');
select is((tests.pc_district(tests.id('B'))).status, 'suspended', 'the district is suspended');
select is((tests.pc_district(tests.id('B'))).status_reason, 'Audit of accounts', 'the reason is kept');
select is((tests.pc_district(tests.id('B'))).status_changed_by, tests.uid('super'), 'the stamp names the Super Admin');
select tests.clear_authentication();
select ok((select count(*) from audit.events where entity_type = 'core.districts' and entity_id = tests.id('B')::text
            and after ? 'status') >= 1, 'the status change is audited');

select tests.authenticate_anon();
select is((select count(*) from core.districts where id = tests.id('B')), 0::bigint, 'anon: a suspended district no longer resolves');
select tests.clear_authentication();

select tests.authenticate_as('super');
select lives_ok(format($$select portal.platform_district_status(%L, %s, 'pilot', 'Audit closed', null)$$,
                       tests.pc_code(tests.id('B')), tests.pc_version(tests.id('B'))), 'Super Admin: back to pilot');

-- ===== names, branding and contact ============================================================
select lives_ok(format($$select portal.platform_district_save(%L, %s, %L, 'పరీక్ష', 'en', '{"accent":"mango","tagline_en":"Test tagline"}',
                                                            '{"phone":"08922 123456","email":"drda@example.invalid","hours_en":"10:00-17:00"}')$$,
                       tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1')), (tests.pc_district(tests.id('P1'))).name_en),
                'Super Admin: saves names, branding and contact as known keys');
select is((tests.pc_district(tests.id('P1'))).branding ->> 'accent', 'mango', 'branding accent stored');
select is((tests.pc_district(tests.id('P1'))).contact ->> 'phone', '08922 123456', 'contact phone stored');
select is((tests.pc_district(tests.id('P1'))).default_locale, 'en', 'default language stored');
select lives_ok(format($$select portal.platform_district_save(%L, %s, %L, 'పరీక్ష', 'te', '{"tagline_en":null}', '{}')$$,
                       tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1')), (tests.pc_district(tests.id('P1'))).name_en),
                'JSON null removes a key');
select ok(not ((tests.pc_district(tests.id('P1'))).branding ? 'tagline_en') and (tests.pc_district(tests.id('P1'))).branding ->> 'accent' = 'mango',
          'the removed key is gone, the others are kept');
select throws_ok(format($$select portal.platform_district_save(%L, %s, 'Name', null, 'te', '{"accent":"neon"}', '{}')$$,
                        tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1'))), '22023', null, 'an accent outside the design tokens is refused');
select throws_ok(format($$select portal.platform_district_save(%L, %s, 'Name', null, 'te', '{"logo_url":"x"}', '{}')$$,
                        tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1'))), '22023', null, 'an unknown branding key is refused');
select throws_ok(format($$select portal.platform_district_save(%L, %s, 'Name', null, 'te', '{}', '{"email":"not-an-email"}')$$,
                        tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1'))), '22023', null, 'an invalid e-mail is refused');
select throws_ok(format($$select portal.platform_district_save(%L, %s, 'Name', null, 'te', '{}', '{}')$$,
                        tests.pc_code(tests.id('P1')), tests.pc_version(tests.id('P1')) - 1), '40001', null, 'a stale save is refused');

-- ===== domains (configuration only) ==============================================================
select lives_ok(format($$select portal.platform_domain_save(%L, 'P1-Site.Test.Invalid', null, true, 'active')$$, tests.pc_code(tests.id('P1'))),
                'Super Admin: adds an active primary domain to a planned district (stored lower-case)');
select is((select status from core.district_domains where hostname = 'p1-site.test.invalid'), 'active', 'the domain row is stored');
select throws_ok(format($$select portal.platform_domain_save(%L, 'pc-a.test.invalid', null, false, 'pending')$$, tests.pc_code(tests.id('P1'))),
                 '23505', null, 'a hostname of another district is refused');
select throws_ok(format($$select portal.platform_domain_save(%L, 'not a host', null, false, 'pending')$$, tests.pc_code(tests.id('P1'))),
                 '22023', null, 'an invalid hostname is refused');
select lives_ok(format($$select portal.platform_domain_save(%L, 'p1-second.test.invalid', null, true, 'pending')$$, tests.pc_code(tests.id('P1'))),
                'a second primary domain moves the primary flag');
select is((select array_agg(hostname order by hostname) from core.district_domains where district_id = tests.id('P1') and is_primary),
          array['p1-second.test.invalid'], 'one primary domain per district');
select tests.clear_authentication();

select tests.authenticate_anon();
select is((select count(*) from core.district_domains where hostname = 'p1-site.test.invalid'), 0::bigint,
          'anon: an active domain of a planned district does not resolve');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select throws_ok(format($$select portal.platform_domain_save(%L, 'da.test.invalid', null, false, 'pending')$$, tests.pc_code(tests.id('A'))),
                 '42501', null, 'District Admin: cannot add domains here');
select tests.clear_authentication();

-- ===== onboarding ===============================================================================
select tests.authenticate_as('super');
select ok(exists (select 1 from portal.platform_onboard_options() where id = tests.id('P1')), 'a planned, not onboarded LGD district is offered');
select ok(not exists (select 1 from portal.platform_onboard_options() where id = tests.id('A')), 'a pilot is not offered');
select ok((select villages from portal.platform_onboard_options() where id = tests.id('P1')) > 0, 'the option shows the LGD village count');
select is(portal.platform_onboard(tests.pc_code(tests.id('P1')), 'పరీక్ష జిల్లా', 'te', null),
          (select count(*)::integer from core.modules where not is_core and deleted_at is null),
          'Super Admin: onboarding writes one row per non-core module');
select is((tests.pc_district(tests.id('P1'))).status, 'planned', 'onboarding keeps the district planned');
select ok((tests.pc_district(tests.id('P1'))).onboarded_at is not null, 'onboarded_at is set');
select is((tests.pc_district(tests.id('P1'))).onboarded_by, tests.uid('super'), 'onboarded_by names the Super Admin');
select is((tests.pc_district(tests.id('P1'))).name_te, 'పరీక్ష జిల్లా', 'the Telugu name is set');
select is((select count(*) from jsonb_array_elements_text(core.setting('platform.onboarding.default_modules', null)) k
            where tests.pc_module(tests.id('P1'), k) <> 'enabled'), 0::bigint, 'every default module is enabled');
select ok((select count(*) from core.district_modules where district_id = tests.id('P1') and status = 'disabled') > 0,
          'modules outside the default list start disabled');
select is((select count(*) from core.district_modules dm join core.modules m on m.key = dm.module_key
            where dm.district_id = tests.id('P1') and dm.status = 'enabled'
              and exists (select 1 from unnest(m.depends_on) dep where tests.pc_module(tests.id('P1'), dep) <> 'enabled')), 0::bigint,
          'no enabled module misses a dependency');
select throws_ok(format($$select portal.platform_onboard(%L, null, 'te', null)$$, tests.pc_code(tests.id('P1'))),
                 '22023', null, 'a district is onboarded once');
select ok(not exists (select 1 from portal.platform_onboard_options() where id = tests.id('P1')), 'an onboarded district is no longer offered');
select throws_ok(format($$select portal.platform_onboard(%L, null, 'te', '["no-such-module"]')$$, tests.pc_code(tests.id('P2'))),
                 '22023', null, 'an unknown module is refused');
select lives_ok(format($$select portal.platform_onboard(%L, null, 'te', '["market"]')$$, tests.pc_code(tests.id('P2'))),
                'Super Admin: onboards with an explicit module list');
select is(tests.pc_module(tests.id('P2'), 'market'), 'enabled', 'the chosen module is enabled');
select is(tests.pc_module(tests.id('P2'), 'institutions'), 'enabled', 'its dependency is enabled too');
select is(tests.pc_module(tests.id('P2'), 'exchange'), 'enabled', 'and the dependency of the dependency');
select is(tests.pc_module(tests.id('P2'), 'projects'), 'disabled', 'a module not asked for starts disabled');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select throws_ok(format($$update core.districts set onboarded_at = now() where id = %L$$, tests.id('A')),
                 '42501', null, 'District Admin: cannot mark a district onboarded');
select tests.clear_authentication();

select tests.authenticate_anon();
select is((select count(*) from core.districts where id in (tests.id('P1'), tests.id('P2'))), 0::bigint,
          'anon: onboarded planned districts stay invisible');
select is((select count(*) from core.districts where status not in ('pilot', 'live')), 0::bigint, 'anon: sees no planned district at all');
select tests.clear_authentication();

select * from finish();
rollback;
