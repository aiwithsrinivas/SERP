-- Delegation screen (DATABASE_DESIGN §7.2; ADR-11; migration 20261130500100): read for holders of core.delegation.read
-- (State Admin, District Admin; a district's exceptions only inside it), writes only for the Super Admin
-- (platform.delegation.manage): change an effect, add an all-district row or a district exception, remove a row; every
-- change audited. A new row takes effect in authz.delegated at once. No district literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dl_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dl_row(p_capability text, p_role text, p_district uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select d.id from core.delegation_policies d where d.capability = p_capability and d.grantee_role_id = tests.role_id(p_role)
       and d.district_id is not distinct from p_district $$;
create or replace function tests.dl_version(p_id uuid)
returns integer language sql stable security definer set search_path = ''
as $$ select d.row_version from core.delegation_policies d where d.id = p_id $$;
grant execute on all functions in schema tests to authenticated, anon;

select has_function('portal', 'delegation_overview', array['text'], 'portal.delegation_overview exists');
select has_function('portal', 'delegation_save', array['text', 'uuid', 'integer', 'text', 'uuid', 'text', 'text', 'text'], 'portal.delegation_save exists');
select has_function('portal', 'delegation_remove', array['text', 'uuid', 'integer', 'text'], 'portal.delegation_remove exists');
select is((select prosecdef from pg_proc where oid = 'portal.delegation_save(text, uuid, integer, text, uuid, text, text, text)'::regprocedure),
          false, 'portal.delegation_save is security invoker');

-- A district exception of B (written as the owner, like the Super Admin would).
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('target.set', tests.role_id('dpm'), tests.id('B'), 'deny', 'test: B sets targets centrally');

-- ===== read ======================================================================================
select tests.authenticate_as('da_a');
select ok((select count(*) from portal.delegation_overview(tests.dl_code(tests.id('A')))) >= 17, 'DA A: reads the all-district rows');
select is((select count(*) from portal.delegation_overview(tests.dl_code(tests.id('A'))) where scope = 'district'), 0::bigint,
          'DA A: B''s exception does not show in A');
select is((select bool_or(can_manage) from portal.delegation_overview(tests.dl_code(tests.id('A')))), false, 'DA A: read-only');
select is((select capability_name_en from portal.delegation_overview(tests.dl_code(tests.id('A'))) where capability = 'user.manage' limit 1),
          'Manage users', 'capability names come from the catalogue');
select is((select capability_kind from portal.delegation_overview(tests.dl_code(tests.id('A')))
            where capability = 'settings.write:inst.completeness.low_threshold' limit 1), 'setting', 'settings capabilities are named from the definition');
select throws_ok($$select * from portal.delegation_overview(tests.dl_code(tests.id('B')))$$, '42501', null, 'DA A: B refused');
select throws_ok(format($$select portal.delegation_save(%L, %L, %s, null, null, null, 'deny', 'no')$$, tests.dl_code(tests.id('A')),
                        tests.dl_row('user.manage', 'district_admin', null), tests.dl_version(tests.dl_row('user.manage', 'district_admin', null))),
                 '42501', null, 'DA A: cannot change its own delegation');
select throws_ok($$insert into core.delegation_policies (capability, grantee_role_id, effect) values ('module.enable', tests.role_id('dpm'), 'allow')$$, '42501', null,
                 'DA A: RLS refuses a direct write too');
select tests.clear_authentication();

select tests.authenticate_as('da_b');
select is((select count(*) from portal.delegation_overview(tests.dl_code(tests.id('B'))) where scope = 'district'), 1::bigint,
          'DA B: sees B''s exception');
select is((select overridden from portal.delegation_overview(tests.dl_code(tests.id('B')))
            where capability = 'target.set' and role_key = 'dpm' and scope = 'all'), true, 'DA B: the all-district row is marked overridden');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select throws_ok($$select * from portal.delegation_overview(tests.dl_code(tests.id('A')))$$, '42501', null, 'PD A: no core.delegation.read');
select tests.clear_authentication();

select tests.authenticate_as('state');
select ok((select count(*) from portal.delegation_overview(tests.dl_code(tests.id('B')))) >= 18, 'State Admin: reads any district');
select throws_ok(format($$select portal.delegation_save(%L, null, null, 'designation.confirm', %L, 'all', 'allow', 'self grant')$$,
                        tests.dl_code(tests.id('A')), tests.role_id('state_admin')),
                 '42501', null, 'State Admin: cannot delegate to itself');
select tests.clear_authentication();

-- ===== the Super Admin writes =====================================================================
select tests.authenticate_as('super');
select is((select bool_and(can_manage) from portal.delegation_overview(tests.dl_code(tests.id('A')))), true, 'Super Admin: may manage');
select ok((select count(*) from portal.delegation_options() where kind = 'capability' and code = 'designation.confirm') = 1,
          'options: catalogue capabilities');
select ok((select count(*) from portal.delegation_options() where kind = 'capability' and code = 'settings.write:public_site.helpline') = 1,
          'options: settings.write:<key> of a district-overridable setting');
select is((select count(*) from portal.delegation_options() where kind = 'capability' and code = 'settings.write:exchange.import.max_rows'),
          0::bigint, 'options: never a platform-wide setting');
select is((select count(*) from portal.delegation_options() where kind = 'role' and code = 'platform_super_admin'), 0::bigint,
          'options: never the Super Admin role');

-- change an effect
select is(portal.delegation_save(tests.dl_code(tests.id('A')), tests.dl_row('module.enable', 'district_admin', null),
          tests.dl_version(tests.dl_row('module.enable', 'district_admin', null)), null, null, null, 'allow', 'test: DAs enable modules'),
          tests.dl_row('module.enable', 'district_admin', null), 'Super Admin: request -> allow');
select is((select effect from core.delegation_policies where id = tests.dl_row('module.enable', 'district_admin', null)), 'allow', 'effect changed');
select throws_ok(format($$select portal.delegation_save(%L, %L, 1, null, null, null, 'deny', 'stale')$$, tests.dl_code(tests.id('A')),
                        tests.dl_row('module.enable', 'district_admin', null)), '40001', null, 'stale version refused');
select throws_ok(format($$select portal.delegation_save(%L, %L, %s, null, null, null, 'maybe', 'x')$$, tests.dl_code(tests.id('A')),
                        tests.dl_row('module.enable', 'district_admin', null), tests.dl_version(tests.dl_row('module.enable', 'district_admin', null))),
                 '22023', null, 'unknown effect refused');
select throws_ok(format($$select portal.delegation_save(%L, %L, %s, null, null, null, 'deny', '  ')$$, tests.dl_code(tests.id('A')),
                        tests.dl_row('module.enable', 'district_admin', null), tests.dl_version(tests.dl_row('module.enable', 'district_admin', null))),
                 '22023', null, 'a reason is required');

-- add an all-district row: the helpline for District Admins (OPEN_DECISIONS #56 can be decided from the screen)
select ok(portal.delegation_save(tests.dl_code(tests.id('A')), null, null, 'settings.write:public_site.helpline', tests.role_id('district_admin'),
          'all', 'allow', 'test: DAs keep their helpline') is not null, 'Super Admin: adds an all-district row');
select throws_ok(format($$select portal.delegation_save(%L, null, null, 'settings.write:public_site.helpline', %L, 'all', 'deny', 'again')$$,
                        tests.dl_code(tests.id('A')), tests.role_id('district_admin')), '23505', null, 'a duplicate row is refused');
select throws_ok(format($$select portal.delegation_save(%L, null, null, 'no.such.capability', %L, 'all', 'allow', 'x')$$,
                        tests.dl_code(tests.id('A')), tests.role_id('district_admin')), '22023', null, 'unknown capability refused');
select throws_ok(format($$select portal.delegation_save(%L, null, null, 'user.manage', %L, 'all', 'allow', 'x')$$,
                        tests.dl_code(tests.id('A')), tests.role_id('platform_super_admin')), '22023', null, 'the Super Admin role refused');
-- add a district exception of A
select ok(portal.delegation_save(tests.dl_code(tests.id('A')), null, null, 'settings.write:public_site.helpline', tests.role_id('district_admin'),
          'district', 'deny', 'test: A keeps the State helpline') is not null, 'Super Admin: adds an exception for A');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select ok(not authz.can_write_setting('public_site.helpline', tests.id('A')), 'DA A: the exception of A denies the helpline');
select is(portal.website_overview(tests.dl_code(tests.id('A'))) #>> '{can,site_settings}', 'false', 'Website Manager follows the same rule in A');
select tests.clear_authentication();
select tests.authenticate_as('da_b');
select ok(authz.can_write_setting('public_site.helpline', tests.id('B')), 'DA B: the all-district allow applies in B');
select is(portal.website_overview(tests.dl_code(tests.id('B'))) #>> '{can,site_settings}', 'true', 'Website Manager: DA B may change the helpline');
select tests.clear_authentication();

-- remove the exception: A falls back to the all-district row
select tests.authenticate_as('super');
select throws_ok(format($$select portal.delegation_remove(%L, %L, %s, '')$$, tests.dl_code(tests.id('A')),
                        tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A')),
                        tests.dl_version(tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A')))),
                 '22023', null, 'remove needs a reason');
select ok(portal.delegation_remove(tests.dl_code(tests.id('A')), tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A')),
          tests.dl_version(tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A'))), 'test: back to the State rule'),
          'Super Admin: removes the exception');
select ok(portal.delegation_save(tests.dl_code(tests.id('A')), null, null, 'settings.write:public_site.helpline', tests.role_id('district_admin'),
          'district', 'request', 'test: re-added') = tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A')),
          'a removed row is revived, not duplicated');
select ok(portal.delegation_remove(tests.dl_code(tests.id('A')), tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A')),
          tests.dl_version(tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A'))), 'test: removed again'),
          'Super Admin: removes it again');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select ok(authz.can_write_setting('public_site.helpline', tests.id('A')), 'DA A: the all-district allow applies again');
select tests.clear_authentication();

select ok((select count(*) from audit.events e where e.entity_type = 'core.delegation_policies'
            and e.entity_id = tests.dl_row('settings.write:public_site.helpline', 'district_admin', tests.id('A'))::text) >= 4,
          'every delegation change is audited');

select * from finish();
rollback;
