-- Unit tests for authz.can / can_reach / has_full_control / is_member / delegated / can_grant_role and
-- the derived scope table (SECURITY_DESIGN §2.2, DATABASE_DESIGN §7.2).
begin;
select no_plan();
select tests.setup_cast();

-- Scope derivation -----------------------------------------------------------------------------
select is(
  (select count(*) from authz.user_scopes where user_id = tests.uid('pd_a')),
  (select count(*) from iam.role_permissions where role_id = tests.role_id('project_director') and deleted_at is null),
  'PD scopes = one row per permission in the project_director bundle');
select is(
  (select count(distinct scope_path::text) from authz.user_scopes where user_id = tests.uid('apm_a')),
  1::bigint, 'APM scopes all carry the mandal path');
select is(
  (select min(scope_path::text) from authz.user_scopes where user_id = tests.uid('apm_a')),
  tests.path(tests.id('M1'))::text, 'APM scope root is mandal M1');
select is((select count(*) from authz.user_scopes where user_id = tests.uid('suspended_a')), 0::bigint,
  'a suspended user holds no scopes');
select is((select count(*) from authz.user_scopes where user_id = tests.uid('partner_a')), 0::bigint,
  'partner_user has no foundation permissions');

-- module_keys narrows a role to some modules.
select tests.create_user('geo_only');
select tests.assign('geo_only', 'district_admin', tests.id('A'), null, current_date, null, array['geography']);
select is(
  (select count(*) from authz.user_scopes where user_id = tests.uid('geo_only') and permission_code not like 'geo.%'),
  0::bigint, 'module_keys = {geography} keeps only geography permissions');
select ok(
  (select count(*) from authz.user_scopes where user_id = tests.uid('geo_only')) > 0,
  'module_keys = {geography} keeps the geography permissions');

-- Super Admin ------------------------------------------------------------------------------------
select tests.authenticate_as('super');
select ok(authz.has_full_control(), 'Super Admin has full control');
select ok(authz.can('any.permission.at_all', tests.id('B'), tests.path(tests.id('VB1'))), 'Super Admin passes any permission in any district');
select ok(authz.delegated('anything', tests.id('A')), 'Super Admin passes every delegation check');
select ok(authz.can_grant_role(tests.role_id('state_admin'), null), 'Super Admin may grant State Admin');

-- State Admin ------------------------------------------------------------------------------------
select tests.authenticate_as('state');
select ok(not authz.has_full_control(), 'State Admin does not have full control');
select ok(authz.can('geo.unit.update', tests.id('B'), tests.path(tests.id('VB1'))), 'State Admin: geo.unit.update in any district');
select ok(not authz.can('core.district.create', null, null), 'State Admin cannot create districts (Super Admin only)');
select ok(authz.can_grant_role(tests.role_id('district_admin'), tests.id('B')), 'State Admin may grant District Admin');
select ok(not authz.can_grant_role(tests.role_id('state_admin'), null), 'State Admin may not grant State Admin (same level)');
select ok(authz.delegated('module.enable', tests.id('A')), 'State Admin: module.enable delegated (allow)');
select ok(not authz.delegated('district.create', null), 'State Admin: district.create is request-only');

-- Project Director of A --------------------------------------------------------------------------
select tests.authenticate_as('pd_a');
select ok(authz.can('core.district.read', tests.id('A'), null), 'PD A: core.district.read in A');
select ok(not authz.can('core.district.read', tests.id('B'), null), 'PD A: not in B');
select ok(not authz.can('core.district.update', tests.id('A'), null), 'PD A: no core.district.update (permission not in bundle)');
select ok(authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('V2'))), 'PD A: district-wide scope covers every village of A');
select ok(authz.is_member(), 'PD A is a member');
select ok(authz.can_grant_role(tests.role_id('crp'), tests.id('A')),
  'can_grant_role alone is level-based (PD 80 > CRP 20); assignment writes also need iam.assignment.manage');

-- APM of mandal M1 -------------------------------------------------------------------------------
select tests.authenticate_as('apm_a');
select ok(authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('M1'))), 'APM: own mandal');
select ok(authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('V1'))), 'APM: village inside own mandal');
select ok(not authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('M2'))), 'APM: not another mandal');
select ok(not authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('V2'))), 'APM: not a village of another mandal');
select ok(not authz.can('geo.unit.read', tests.id('A'), null), 'APM: district-level objects need a district-wide scope');
select ok(not authz.can('geo.unit.read', tests.id('A'), tests.path(tests.id('DA'))), 'APM: can() does not cover the district node');
select ok(authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('DA'))), 'APM: can_reach() covers the ancestor district node');
select ok(not authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('M2'))), 'APM: can_reach() does not cover a sibling mandal');
select ok(authz.can_reach('core.district.read', tests.id('A'), null), 'APM: can_reach(district) for the portal shell');
select ok(not authz.can_reach('core.district.read', tests.id('B'), null), 'APM: cannot reach district B');

-- District Admin: delegation and grant rules -----------------------------------------------------
select tests.authenticate_as('da_a');
select ok(authz.delegated('user.manage', tests.id('A')), 'DA A: user.manage delegated (allow)');
select ok(not authz.delegated('module.enable', tests.id('A')), 'DA A: module.enable is request-only by default');
select ok(not authz.delegated('user.manage', tests.id('B')), 'DA A: no delegation in district B');
select ok(authz.can_grant_role(tests.role_id('apm'), tests.id('A')), 'DA A may grant APM (50 < 70)');
select ok(not authz.can_grant_role(tests.role_id('project_director'), tests.id('A')), 'DA A may not grant PD (80 > 70)');
select ok(not authz.can_grant_role(tests.role_id('district_admin'), tests.id('A')), 'DA A may not grant District Admin (same level)');
select ok(not authz.can_grant_role(tests.role_id('platform_super_admin'), tests.id('A')), 'DA A may not grant Super Admin');
select is(authz.max_role_level(tests.id('A')), 70, 'DA A max level in A is 70');
select is(authz.max_role_level(tests.id('B')), 0, 'DA A has no level in B');

-- District-specific delegation exceptions win, and do not leak to other districts.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('module.enable', tests.role_id('district_admin'), tests.id('A'), 'allow', 'test: exception for A');
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('user.manage', tests.role_id('district_admin'), tests.id('B'), 'deny', 'test: deny for B');
select tests.authenticate_as('da_a');
select ok(authz.delegated('module.enable', tests.id('A')), 'DA A: district exception allow wins over all-district request');
select tests.authenticate_as('da_b');
select ok(not authz.delegated('module.enable', tests.id('B')), 'DA B: the exception for A does not leak to B');
select ok(not authz.delegated('user.manage', tests.id('B')), 'DA B: district deny wins over all-district allow');
select tests.authenticate_as('da_a');
select ok(authz.delegated('user.manage', tests.id('A')), 'DA A: the deny for B does not affect A');

-- Expired delegation rows are ignored.
select tests.clear_authentication();
update core.delegation_policies set valid_from = current_date - 10, valid_to = current_date
 where capability = 'module.enable' and district_id = tests.id('A');
select tests.authenticate_as('da_a');
select ok(not authz.delegated('module.enable', tests.id('A')), 'an expired district exception no longer applies');

-- Validity window and suspension -----------------------------------------------------------------
select tests.authenticate_as('ended_a');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'an assignment that ended today grants nothing');
select ok(not authz.is_member(), 'ended assignment: not a member');
select tests.authenticate_as('future_a');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'an assignment starting tomorrow grants nothing yet');
select tests.authenticate_as('suspended_a');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'a suspended user is denied');
select tests.authenticate_as('nobody');
select ok(not authz.is_member(), 'a user without assignments is not a member');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'a user without assignments is denied');
select tests.authenticate_anon();
select ok(not authz.can('core.district.read', tests.id('A'), null), 'anon is denied');
select ok(not authz.has_full_control(), 'anon has no full control');

-- Ending an assignment revokes immediately (trigger refresh).
select tests.clear_authentication();
update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:pd_a');
select tests.authenticate_as('pd_a');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'end-dating an assignment revokes access at once');

select tests.clear_authentication();
select * from finish();
rollback;
