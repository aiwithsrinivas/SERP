-- Dashboard designer: who designs comes from data (DATABASE_DESIGN §14.1.5, §7.2): the permission dashboard.layout.manage
-- in the scope AND an allow for the delegated capability dashboard.customise (core.delegation_policies; seeded for State
-- Admin and District Admin). A district exception beats the all-district row; the permission alone or the allow alone is
-- not enough. No role name is checked in the functions.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dd_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.dd_state_layout()
returns uuid language sql stable security definer set search_path = ''
as $$ select l.id from config.dashboard_layouts l join config.dashboards d on d.id = l.dashboard_id
       where d.key = 'district_overview' and l.district_id is null and l.deleted_at is null $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== catalogue and seeded defaults ==============================================================
select is((select module_key from config.delegable_capabilities where code = 'dashboard.customise'), 'dashboard',
          'dashboard.customise is in the capability catalogue');
select is((select array_agg(r.key || ':' || d.effect order by r.key) from core.delegation_policies d join iam.roles r on r.id = d.grantee_role_id
            where d.capability = 'dashboard.customise' and d.district_id is null and d.deleted_at is null),
          array['district_admin:allow', 'state_admin:allow'], 'seeded allows: District Admin and State Admin');
select tests.authenticate_as('pd_a');
select is((select array_agg(x ->> 'key' order by x ->> 'key') from jsonb_array_elements(core.delegated_roles('dashboard.customise', tests.id('A'))) x),
          array['district_admin', 'state_admin'], 'core.delegated_roles lists them for the Delegation screen');
select tests.clear_authentication();

-- ===== allowed by default =========================================================================
select tests.authenticate_as('da_a');
select is(authz.can_design_dashboard(tests.id('A')), true, 'DA A: may design A (permission + allow)');
select is(authz.can_design_dashboard(tests.id('B')), false, 'DA A: not B');
select is(authz.can_design_dashboard(null), false, 'DA A: not the state template (district scope)');
select tests.clear_authentication();
select tests.authenticate_as('state');
select is(authz.can_design_dashboard(null), true, 'State Admin: the state template');
select is(authz.can_design_dashboard(tests.id('A')), true, 'State Admin: any district');
select tests.clear_authentication();

-- ===== a district exception of A denies the District Admin ========================================
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('dashboard.customise', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: A keeps the state template');

select tests.authenticate_as('da_a');
select is(authz.can_design_dashboard(tests.id('A')), false, 'DA A: the district exception wins');
select is((select bool_or(can_edit) from portal.dashboard_design_overview(tests.dd_code(tests.id('A')))), false,
          'DA A: the designer opens read-only (the permission is still held)');
select throws_ok(format($$select portal.dashboard_design_create_variant(%L, 'district_overview')$$, tests.dd_code(tests.id('A'))),
                 '42501', null, 'DA A: cannot start the variant');
select tests.clear_authentication();
select tests.authenticate_as('da_b');
select is(authz.can_design_dashboard(tests.id('B')), true, 'DA B: unaffected by A''s exception');
select isnt(portal.dashboard_design_create_variant(tests.dd_code(tests.id('B')), 'district_overview'), null, 'DA B: starts the variant of B');
select tests.clear_authentication();

-- ===== the allow alone is not enough: a PD with an allow but without the permission ===============
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('dashboard.customise', tests.role_id('project_director'), null, 'allow', 'test: PD allowed, no permission');
select tests.authenticate_as('pd_a');
select is(authz.can_design_dashboard(tests.id('A')), false, 'PD A: an allow without dashboard.layout.manage is not enough');
select throws_ok(format($$select portal.dashboard_design_create_variant(%L, 'district_overview')$$, tests.dd_code(tests.id('A'))),
                 '42501', null, 'PD A: refused');
select tests.clear_authentication();

-- ===== the permission alone is not enough: the State Admin denied state-wide ======================
update core.delegation_policies set effect = 'deny'
 where capability = 'dashboard.customise' and grantee_role_id = tests.role_id('state_admin') and district_id is null;
select tests.authenticate_as('state');
select is(authz.can_design_dashboard(null), false, 'State Admin: denied, the state template is read-only');
select throws_ok(format($$select portal.dashboard_design_start_draft(%L, %L)$$, tests.dd_code(tests.id('A')), tests.dd_state_layout()),
                 '42501', null, 'State Admin: cannot open a draft');
select is((select count(*) from portal.dashboard_design_overview(tests.dd_code(tests.id('A')))), 2::bigint,
          'State Admin: still sees the list (dashboard.layout.manage)');
select tests.clear_authentication();

-- ===== the Super Admin is never limited by delegation ============================================
select tests.authenticate_as('super');
select is(authz.can_design_dashboard(null), true, 'Super Admin: always');
select isnt(portal.dashboard_design_start_draft(tests.dd_code(tests.id('A')), tests.dd_state_layout()), null, 'Super Admin: opens a state draft');
select tests.clear_authentication();

-- ===== an expired allow stops working =============================================================
update core.delegation_policies set valid_to = current_date
 where capability = 'dashboard.customise' and grantee_role_id = tests.role_id('district_admin') and district_id is null;
select tests.authenticate_as('da_b');
select is(authz.can_design_dashboard(tests.id('B')), false, 'DA B: the all-district allow has ended');
select tests.clear_authentication();

select * from finish();
rollback;
