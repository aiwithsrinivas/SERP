-- RLS matrix for iam: permissions, roles, role_permissions, profiles, user_assignments.
-- Includes the elevation-of-privilege rules (grant only lower levels, own scope; no platform.* bundling).
begin;
select no_plan();
select tests.setup_cast();
select tests.create_user('newbie');

-- ===== iam.permissions =========================================================================
select tests.authenticate_anon();
select throws_ok($$select count(*) from iam.permissions$$, '42501', null, 'anon: no access to iam');
select tests.authenticate_as('crp_a');
select is((select count(*) from iam.permissions), (select count(*) from iam.permissions), 'member: reads the permission catalogue');
select ok((select count(*) from iam.permissions) > 0, 'member: catalogue is not empty');
select tests.authenticate_as('nobody');
select is((select count(*) from iam.permissions), 0::bigint, 'non-member: catalogue hidden');
select tests.authenticate_as('state');
select throws_ok($$insert into iam.permissions (code, module_key, action, description) values ('core.test.read', 'core', 'read', 'x')$$, '42501', null, 'State Admin: cannot create permission codes');
with u as (update iam.permissions set description = 'x' where code = 'geo.unit.read' returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change permission codes') from u;
select tests.authenticate_as('super');
select lives_ok($$insert into iam.permissions (code, module_key, action, description) values ('core.test.read', 'core', 'read', 'test')$$, 'Super Admin: creates permission codes');

-- ===== iam.roles ===============================================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.roles where district_id is null), 13::bigint, 'PD A: sees the 13 state templates');
select tests.authenticate_as('da_a');
select lives_ok($$insert into iam.roles (key, district_id, name_en, level) values ('field_helper', tests.id('A'), 'Field helper', 25)$$,
  'DA A: creates a district role in A below own level');
select throws_ok($$insert into iam.roles (key, district_id, name_en, level) values ('helper_b', tests.id('B'), 'Helper B', 25)$$,
  '42501', null, 'DA A: cannot create roles in B');
select throws_ok($$insert into iam.roles (key, district_id, name_en, level) values ('state_helper', null, 'State helper', 25)$$,
  '42501', null, 'DA A: cannot create state templates');
select throws_ok($$insert into iam.roles (key, district_id, name_en, level) values ('big_role', tests.id('A'), 'Big', 75)$$,
  '42501', null, 'DA A: cannot create a role at or above own level');
select throws_ok($$insert into iam.roles (key, district_id, name_en, level, is_system) values ('sys_role', tests.id('A'), 'Sys', 10, true)$$,
  '42501', null, 'DA A: cannot create system roles');
with u as (update iam.roles set name_en = 'Field helper (A)' where key = 'field_helper' returning 1)
select is(count(*)::int, 1, 'DA A: changes its district role') from u;
select throws_ok($$update iam.roles set level = 90 where key = 'field_helper'$$, '42501', null, 'DA A: cannot lift a role above own level');
with u as (update iam.roles set name_en = 'x' where id = tests.role_id('crp') returning 1)
select is(count(*)::int, 0, 'DA A: cannot change system templates') from u;
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.roles where district_id = tests.id('A')), 1::bigint, 'PD A: sees A''s district role');
select throws_ok($$insert into iam.roles (key, district_id, name_en, level) values ('pd_role', tests.id('A'), 'PD role', 10)$$,
  '42501', null, 'PD A: cannot create roles (no iam.role.manage)');
select tests.authenticate_as('pd_b');
select is((select count(*) from iam.roles where district_id = tests.id('A')), 0::bigint, 'PD B: cannot see A''s district roles');
select tests.authenticate_as('state');
select lives_ok($$insert into iam.roles (key, district_id, name_en, level) values ('state_custom', null, 'State custom', 45)$$,
  'State Admin: creates a state template below own level');
with u as (update iam.roles set name_en = 'x' where id = tests.role_id('crp') returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change system templates (Super Admin only)') from u;
select tests.authenticate_as('super');
with u as (update iam.roles set name_en = name_en where id = tests.role_id('crp') returning 1)
select is(count(*)::int, 1, 'Super Admin: can change system templates') from u;

-- ===== iam.role_permissions ====================================================================
select tests.authenticate_as('da_a');
select lives_ok($$insert into iam.role_permissions (role_id, permission_code)
                  select id, 'geo.unit.read' from iam.roles where key = 'field_helper'$$,
  'DA A: bundles a permission it holds into its district role');
select throws_ok($$insert into iam.role_permissions (role_id, permission_code)
                   select id, 'platform.full_control' from iam.roles where key = 'field_helper'$$,
  '42501', null, 'DA A: cannot bundle platform.full_control');
select throws_ok($$insert into iam.role_permissions (role_id, permission_code)
                   select id, 'geo.unit.create' from iam.roles where key = 'field_helper'$$,
  '42501', null, 'DA A: cannot bundle a permission it does not hold');
select throws_ok($$insert into iam.role_permissions (role_id, permission_code) values (tests.role_id('crp'), 'iam.user.read')$$,
  '42501', null, 'DA A: cannot change a system template bundle');
with u as (update iam.role_permissions set deleted_at = now()
            where role_id = (select id from iam.roles where key = 'field_helper') and permission_code = 'geo.unit.read' returning 1)
select is(count(*)::int, 1, 'DA A: removes a permission from its district role (soft delete)') from u;
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.role_permissions where role_id = tests.role_id('project_director')),
  tests.owner_bundle_size('project_director'), 'PD A: reads the whole PD template bundle');
select tests.authenticate_as('nobody');
select is((select count(*) from iam.role_permissions), 0::bigint, 'non-member: bundles hidden');

-- ===== iam.profiles ============================================================================
select tests.authenticate_anon();
select throws_ok($$select count(*) from iam.profiles$$, '42501', null, 'anon: no access to profiles');
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.profiles where id = tests.uid('pd_a')), 1::bigint, 'PD A: own profile');
select is((select count(*) from iam.profiles where id = tests.uid('crp_a')), 1::bigint, 'PD A: profile of a CRP in A');
select is((select count(*) from iam.profiles where id = tests.uid('pd_b')), 0::bigint, 'PD A: not the PD of B');
select is((select count(*) from iam.profiles where id = tests.uid('super')), 0::bigint, 'PD A: not state-level users');
select tests.authenticate_as('apm_a');
select is((select count(*) from iam.profiles where id = tests.uid('crp_a')), 1::bigint, 'APM A: CRP in own mandal');
select is((select count(*) from iam.profiles where id = tests.uid('pd_a')), 0::bigint, 'APM A: not district-wide staff');
select tests.authenticate_as('crp_a');
select is((select count(*) from iam.profiles), 1::bigint, 'CRP A: only own profile');
with u as (update iam.profiles set full_name = 'CRP A (renamed)' where id = tests.uid('crp_a') returning 1)
select is(count(*)::int, 1, 'CRP A: edits own name') from u;
select throws_ok($$update iam.profiles set status = 'active' where id = tests.uid('crp_a')$$, '42501', null, 'CRP A: cannot change own status');
with u as (update iam.profiles set full_name = 'x' where id = tests.uid('pd_a') returning 1)
select is(count(*)::int, 0, 'CRP A: cannot edit other profiles') from u;
select tests.authenticate_as('nobody');
select is((select count(*) from iam.profiles), 1::bigint, 'user without assignment: only own profile');

select tests.authenticate_as('da_a');
with u as (update iam.profiles set status = 'suspended' where id = tests.uid('crp_a') returning 1)
select is(count(*)::int, 1, 'DA A: suspends a CRP in A') from u;
select tests.clear_authentication();
select is((select count(*) from authz.user_scopes where user_id = tests.uid('crp_a')), 0::bigint, 'suspension removes the CRP''s scopes immediately');
select tests.authenticate_as('da_a');
with u as (update iam.profiles set status = 'suspended' where id = tests.uid('pd_a') returning 1)
select is(count(*)::int, 0, 'DA A: cannot suspend the PD (higher level)') from u;
with u as (update iam.profiles set status = 'suspended' where id = tests.uid('pd_b') returning 1)
select is(count(*)::int, 0, 'DA A: cannot suspend users of B') from u;
select tests.authenticate_as('state');
with u as (update iam.profiles set status = 'active' where id = tests.uid('pd_a') returning 1)
select is(count(*)::int, 1, 'State Admin: manages the PD''s profile') from u;

select tests.clear_authentication();
select tests.create_user('noprofile');
delete from iam.profiles where id = tests.uid('noprofile');
select tests.authenticate_as('da_a');
select throws_ok($$insert into iam.profiles (id, full_name) values (tests.uid('noprofile'), 'x')$$, '42501', null, 'DA A: cannot insert profiles (invitations create them)');
select tests.authenticate_as('super');
select lives_ok($$insert into iam.profiles (id, full_name) values (tests.uid('noprofile'), 'x')$$, 'Super Admin: can insert a profile');

-- ===== iam.user_assignments ====================================================================
select tests.authenticate_anon();
select throws_ok($$select count(*) from iam.user_assignments$$, '42501', null, 'anon: no access to assignments');
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.user_assignments where district_id = tests.id('B')), 0::bigint, 'PD A: no assignments of B');
select ok((select count(*) from iam.user_assignments where district_id = tests.id('A')) >= 8, 'PD A: sees A''s assignments');
select is((select count(*) from iam.user_assignments where district_id is null), 0::bigint, 'PD A: no state-level assignments');
select tests.authenticate_as('apm_a');
select is((select count(*) from iam.user_assignments), 2::bigint, 'APM A: own assignment + the CRP in own mandal');
select tests.authenticate_as('crp_a');
select is((select count(*) from iam.user_assignments), 1::bigint, 'CRP A: own assignment only');

select tests.authenticate_as('da_a');
select lives_ok($$insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id)
                  values (tests.uid('newbie'), tests.role_id('apm'), tests.id('A'), tests.id('M2'))$$,
  'DA A: grants APM for a mandal of A');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('project_director'), tests.id('A'))$$,
  '42501', null, 'DA A: cannot grant PD (higher level)');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('district_admin'), tests.id('A'))$$,
  '42501', null, 'DA A: cannot grant District Admin (same level)');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('da_a'), tests.role_id('state_admin'), null)$$,
  '42501', null, 'DA A: cannot grant itself State Admin');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('apm'), tests.id('B'))$$,
  '42501', null, 'DA A: cannot grant in district B');
with u as (update iam.user_assignments set role_id = tests.role_id('state_admin'), district_id = null where id = tests.id('assignment:da_a') returning 1)
select is(count(*)::int, 0, 'DA A: cannot change its own assignment') from u;
with u as (update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:pd_a') returning 1)
select is(count(*)::int, 0, 'DA A: cannot end the PD''s assignment (higher level)') from u;
with u as (update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:apm_a') returning 1)
select is(count(*)::int, 1, 'DA A: ends the APM''s assignment') from u;
select tests.authenticate_as('apm_a');
select is((select count(*) from core.districts), 0::bigint, 'the ended APM loses access at once');

select tests.authenticate_as('da_b');
with u as (update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:crp_a') returning 1)
select is(count(*)::int, 0, 'DA B: cannot touch A''s assignments') from u;
select tests.authenticate_as('pd_a');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('crp'), tests.id('A'))$$,
  '42501', null, 'PD A: cannot grant roles (no iam.assignment.manage)');

select tests.authenticate_as('state');
select lives_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('district_admin'), tests.id('B'))$$,
  'State Admin: grants District Admin in B');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('state_admin'), null)$$,
  '42501', null, 'State Admin: cannot grant State Admin');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id) values (tests.uid('newbie'), tests.role_id('apm'), tests.id('A'), tests.id('MB1'))$$,
  '23514', null, 'a geography scope from another district is rejected');
select tests.authenticate_as('super');
select lives_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), tests.role_id('state_admin'), null)$$,
  'Super Admin: grants State Admin');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('newbie'), (select id from iam.roles where key = 'field_helper'), tests.id('B'))$$,
  '23514', null, 'a district role cannot be assigned in another district');

select tests.clear_authentication();
select * from finish();
rollback;
