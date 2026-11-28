-- Module lifecycle per district (DATABASE_DESIGN §3.5; PLATFORM_CONTROL_INTEGRATIONS_AI §1.2, §1.3; ADR-26): enabled ->
-- disabled (hidden, data kept) -> archived (read-only); dependency checks both ways; core modules always on. RLS matrix:
-- Super Admin always; State Admin (core.module.enable + delegated module.enable allow); District Admin only with a district
-- exception (the seeded default is request); PD and DPM never. No district literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pm_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pm_status(p_district uuid, p_key text)
returns text language sql stable security definer set search_path = ''
as $$ select core.module_status(p_key, p_district) $$;
create or replace function tests.pm_version(p_district uuid, p_key text)
returns integer language sql stable security definer set search_path = ''
as $$ select dm.row_version from core.district_modules dm where dm.district_id = p_district and dm.module_key = p_key $$;
-- Security invoker wrapper: runs as the role under test.
create or replace function tests.pm_set(p_district uuid, p_key text, p_status text, p_confirm text default null)
returns integer language sql volatile set search_path = ''
as $$ select portal.district_module_set(tests.pm_code(p_district), p_key, p_status, tests.pm_version(p_district, p_key), p_confirm) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_trigger('core', 'district_modules', 'district_modules_20_guard', 'the module lifecycle guard exists');
select has_function('core', 'module_status', array['text', 'uuid'], 'core.module_status exists');
select has_function('authz', 'module_writable', array['text', 'uuid'], 'authz.module_writable exists');
select ok(not has_function_privilege('anon', 'authz.module_writable(text, uuid)', 'execute'), 'anon cannot call authz.module_writable');
select is(tests.pm_status(tests.id('A'), 'market'), 'enabled', 'no row = enabled');
select is(tests.pm_status(tests.id('A'), 'geography'), 'enabled', 'core modules are enabled');
select is(tests.pm_status(tests.id('A'), 'no-such-module'), null, 'an unknown module has no status');
select ok(exists (select 1 from core.delegation_policies d join iam.roles r on r.id = d.grantee_role_id
                   where d.capability = 'module.enable' and r.key = 'state_admin' and d.effect = 'allow' and d.district_id is null),
          'module.enable is delegated to the State Admin (seeded)');
select ok(exists (select 1 from core.delegation_policies d join iam.roles r on r.id = d.grantee_role_id
                   where d.capability = 'module.enable' and r.key = 'district_admin' and d.effect = 'request' and d.district_id is null),
          'the District Admin may only request (seeded)');
select ok(exists (select 1 from config.delegable_capabilities where code = 'module.enable'), 'module.enable is in the capability catalogue');

-- ===== reads ====================================================================================
select tests.authenticate_as('super');
select is((select count(*) from portal.district_modules(tests.pm_code(tests.id('A')))), tests.owner_count('core.modules'),
          'Super Admin: every module of the registry, per district');
select is((select bool_and(can_manage) from portal.district_modules(tests.pm_code(tests.id('A'))) where not is_core), true,
          'Super Admin: may change every non-core module');
select is((select bool_or(can_manage) from portal.district_modules(tests.pm_code(tests.id('A'))) where is_core), false,
          'nobody changes a core module');
select ok((select 'projects' = any (required_by) from portal.platform_modules() where key = 'programmes'), 'registry: what needs a module');
select ok((select districts_enabled from portal.platform_modules() where key = 'market') >= 2, 'registry: districts running a module');
select tests.clear_authentication();

select tests.authenticate_as('state');
select is((select bool_and(can_manage) from portal.district_modules(tests.pm_code(tests.id('B'))) where not is_core), true,
          'State Admin: may change modules in any district (delegated allow)');
select lives_ok($$select count(*) from portal.platform_modules()$$, 'State Admin: reads the registry');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select is((select bool_or(can_manage) from portal.district_modules(tests.pm_code(tests.id('A')))), false,
          'District Admin: read-only without a delegation allow (request only)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'market', 'disabled')$$, '42501', null, 'District Admin: cannot disable a module');
select throws_ok(format($$insert into core.district_modules (district_id, module_key, status) values (%L, 'market', 'disabled')$$, tests.id('A')),
                 '42501', null, 'District Admin: RLS refuses the direct write too');
select throws_ok(format($$select * from portal.district_modules(%L)$$, tests.pm_code(tests.id('B'))), '42501', null,
                 'District Admin A: cannot see the modules of B');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select throws_ok(format($$select * from portal.district_modules(%L)$$, tests.pm_code(tests.id('A'))), '42501', null,
                 'PD: no module screen (no core.module.enable)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'market', 'disabled')$$, '42501', null, 'PD: cannot change modules');
select throws_ok($$select count(*) from portal.platform_modules()$$, '42501', null, 'PD: no registry');
select is((select count(*) from portal.module_states(tests.pm_code(tests.id('A')))), tests.owner_count('core.modules'),
          'PD: the shell still reads the module states of their district');
select is((select count(*) from portal.module_states(tests.pm_code(tests.id('B')))), 0::bigint, 'PD A: no module states of B');
select tests.clear_authentication();
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.pm_set(tests.id('A'), 'chc', 'disabled')$$, '42501', null, 'DPM: cannot change modules');
select tests.clear_authentication();

-- ===== a district exception lets the District Admin of A (only) manage ==============================
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('module.enable', tests.role_id('district_admin'), tests.id('A'), 'allow', 'test: A manages its own modules');
select tests.authenticate_as('da_a');
select is((select bool_and(can_manage) from portal.district_modules(tests.pm_code(tests.id('A'))) where not is_core), true,
          'District Admin A: may manage with the exception');
select lives_ok($$select tests.pm_set(tests.id('A'), 'market', 'disabled')$$, 'District Admin A: disables the buyer hub in A');
select is(tests.pm_status(tests.id('A'), 'market'), 'disabled', 'market is disabled in A');
select is(tests.pm_status(tests.id('B'), 'market'), 'enabled', '... and still enabled in B');
select is((select status from portal.module_states(tests.pm_code(tests.id('A'))) where module_key = 'market'), 'disabled',
          'the shell sees market disabled in A');
select lives_ok($$select tests.pm_set(tests.id('A'), 'market', 'enabled')$$, 'District Admin A: enables it again');
select tests.clear_authentication();
select tests.authenticate_as('da_b');
select throws_ok($$select tests.pm_set(tests.id('B'), 'market', 'disabled')$$, '42501', null, 'District Admin B: the exception of A does not apply in B');
select tests.clear_authentication();

-- ===== dependency checks (Super Admin) ==============================================================
select tests.authenticate_as('super');
select throws_ok($$select tests.pm_set(tests.id('A'), 'programmes', 'disabled')$$, '23514', null,
                 'cannot disable a module others need (programmes is needed by projects and schemes)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'exchange', 'archived', 'exchange')$$, '23514', null,
                 'cannot archive a module an enabled module needs (institutions needs exchange)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'geography', 'disabled')$$, '23514', null, 'a core module is always on');
select lives_ok($$select tests.pm_set(tests.id('A'), 'fieldapp', 'disabled')$$, 'disables the field app (nothing needs it)');
select lives_ok($$select tests.pm_set(tests.id('A'), 'work', 'disabled')$$, 'disables tasks');
select throws_ok($$select tests.pm_set(tests.id('A'), 'projects', 'archived')$$, '22023', null, 'archiving needs the module key typed');
select lives_ok($$select tests.pm_set(tests.id('A'), 'projects', 'archived', 'projects')$$,
                'archives projects once nothing enabled needs it');
select is(tests.pm_status(tests.id('A'), 'projects'), 'archived', 'projects is archived (read-only)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'work', 'enabled')$$, '23514', null,
                 'cannot enable a module whose dependency is not enabled (work needs projects)');
select throws_ok($$select tests.pm_set(tests.id('A'), 'institutions', 'disabled')$$, '23514', null,
                 'cannot disable a module an archived module needs');
select is((select missing from portal.district_modules(tests.pm_code(tests.id('A'))) where module_key = 'work'), array['projects'],
          'the module screen names the missing dependency');
select ok((select 'projects' = any (required_by) from portal.district_modules(tests.pm_code(tests.id('A'))) where module_key = 'institutions'),
          'the module screen names what still needs a module here');
select lives_ok($$select tests.pm_set(tests.id('A'), 'projects', 'enabled')$$, 'projects enabled again');
select lives_ok($$select tests.pm_set(tests.id('A'), 'work', 'enabled')$$, 'work enabled again');
select throws_ok(format($$select portal.district_module_set(%L, 'market', 'disabled', 99, null)$$, tests.pm_code(tests.id('A'))),
                 '40001', null, 'a stale row version is refused');
select throws_ok(format($$select portal.district_module_set(%L, 'market', 'paused', null, null)$$, tests.pm_code(tests.id('A'))),
                 '22023', null, 'an unknown status is refused');
select tests.clear_authentication();

-- The guard also stops the database owner (e.g. a seed) from switching a core module off.
select throws_ok(format($$insert into core.district_modules (district_id, module_key, status) values (%L, 'identity', 'disabled')$$, tests.id('B')),
                 '23514', null, 'owner: a core module cannot be disabled either');
select ok((select count(*) from audit.events where entity_type = 'core.district_modules' and district_id = tests.id('A')) >= 4,
          'module changes are audited');

-- A module switched off in the registry (record_status) is disabled everywhere.
update core.modules set record_status = 'inactive' where key = 'ifc';
select is(tests.pm_status(tests.id('A'), 'ifc'), 'disabled', 'an inactive registry module is disabled in every district');

select * from finish();
rollback;
