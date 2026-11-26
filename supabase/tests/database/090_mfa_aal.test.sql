-- Two-step verification is enforced in the database (ADR-23; migration 20261126100100).
-- Assignments whose role has mfa_required give NO permissions through authz.can / can_reach / can_anywhere /
-- has_full_control / is_member unless the JWT has aal = 'aal2'. Roles without the flag are unaffected.
-- The seeded templates no longer set the flag (OPEN_DECISIONS #45), so this file sets it for the test.
-- Matrix: role x district x action at aal1 vs aal2. No role name is checked in code: the flag is data.
begin;
select no_plan();
select tests.setup_cast();

-- ===== Configuration (seeded data, not code) ===================================================
-- Since 26-Nov-2026 two-step verification is optional for every template (OPEN_DECISIONS #45).
select is((select count(*) from iam.roles where district_id is null and mfa_required), 0::bigint,
  'no template requires two-step verification (optional per user, OPEN_DECISIONS #45)');
select is(
  (select array_agg(key order by key) from iam.roles where district_id is null and idle_timeout_minutes = 30),
  array['district_admin', 'platform_super_admin', 'project_director', 'state_admin']::text[],
  'admin and PD templates keep the 30-minute idle timeout');
select ok((select bool_and(idle_timeout_minutes > 30) from iam.roles where district_id is null and idle_timeout_minutes <> 30),
  'other templates have a longer idle timeout');

-- The enforcement itself must keep working for any role that is configured to require it again.
-- Turn the flag on (inside this rolled-back transaction) for the templates the matrix below uses.
update iam.roles set mfa_required = true
 where district_id is null and key in ('platform_super_admin', 'state_admin', 'district_admin', 'project_director');
select is((select count(*) from iam.roles where district_id is null and mfa_required), 4::bigint,
  'test setup: four templates require two-step verification for the matrix below');
select is((select count(*) from authz.user_scopes s join iam.user_assignments a on a.id = s.assignment_id
            join iam.roles r on r.id = a.role_id where s.mfa_required is distinct from r.mfa_required), 0::bigint,
  'every derived scope carries its role''s mfa_required flag');

-- ===== authz functions at aal1 vs aal2 =========================================================
select tests.authenticate_as('super', 'aal1');
select ok(not authz.has_full_control(), 'Super Admin at aal1: no full control');
select ok(not authz.can('geo.unit.read', tests.id('A'), null), 'Super Admin at aal1: authz.can is false');
select ok(not authz.is_member(), 'Super Admin at aal1: not a member (catalogues hidden)');
select tests.authenticate_as('super', 'aal2');
select ok(authz.has_full_control(), 'Super Admin at aal2: full control');

select tests.authenticate_as('state', 'aal1');
select ok(not authz.can('core.district.read', tests.id('B'), null), 'State Admin at aal1: no district read');
select ok(not authz.can_anywhere('iam.user.invite'), 'State Admin at aal1: can_anywhere is false');
select tests.authenticate_as('state', 'aal2');
select ok(authz.can('core.district.read', tests.id('B'), null), 'State Admin at aal2: district read');

select tests.authenticate_as('pd_a', 'aal1');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'PD A at aal1: no district read');
select ok(not authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('V1'))), 'PD A at aal1: can_reach is false');
select tests.authenticate_as('pd_a', 'aal2');
select ok(authz.can('core.district.read', tests.id('A'), null), 'PD A at aal2: district read');

-- A JWT without any aal claim counts as aal1.
select set_config('request.jwt.claims', json_build_object('sub', tests.uid('pd_a'), 'role', 'authenticated')::text, true);
select ok(not authz.can('core.district.read', tests.id('A'), null), 'PD A with no aal claim: treated as aal1');

-- Roles without mfa_required work at aal1.
select tests.authenticate_as('dpm_a', 'aal1');
select ok(authz.can('core.district.read', tests.id('A'), null), 'DPM A at aal1: district read (role does not require MFA)');
select tests.authenticate_as('apm_a', 'aal1');
select ok(authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('V1'))), 'APM A at aal1: own mandal villages');

-- ===== RLS on tables at aal1 (role x district x action) ========================================
select tests.authenticate_as('pd_a', 'aal1');
select is((select count(*) from core.districts), 0::bigint, 'PD A at aal1: sees no district');
select is((select count(*) from geo.geo_units where district_id = tests.id('A')), 0::bigint, 'PD A at aal1: sees no geography');
select is((select count(*) from iam.user_assignments where district_id = tests.id('A') and user_id <> tests.uid('pd_a')), 0::bigint,
  'PD A at aal1: sees no other assignments');
select is((select count(*) from iam.user_assignments where user_id = tests.uid('pd_a')), 1::bigint,
  'PD A at aal1: still sees its own assignment (own-row rule)');
select tests.authenticate_as('pd_a', 'aal2');
select ok((select count(*) from geo.geo_units where district_id = tests.id('A')) > 0, 'PD A at aal2: sees A''s geography');

select tests.authenticate_as('da_a', 'aal1');
select throws_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('nobody'), tests.role_id('crp'), tests.id('A'))$$,
  '42501', null, 'DA A at aal1: cannot grant roles');
with u as (update geo.geo_units set name_te = 'x' where id = tests.id('V1') returning 1)
select is(count(*)::int, 0, 'DA A at aal1: cannot update geography') from u;
select tests.authenticate_as('da_a', 'aal2');
select lives_ok($$insert into iam.user_assignments (user_id, role_id, district_id) values (tests.uid('nobody'), tests.role_id('crp'), tests.id('A'))$$,
  'DA A at aal2: grants a CRP role');

select tests.authenticate_as('super', 'aal1');
select throws_ok($$insert into core.settings (key, district_id, value) values ('test.some.key', null, '1'::jsonb)$$,
  '42501', null, 'Super Admin at aal1: cannot write settings');
select is((select count(*) from iam.permissions), 0::bigint, 'Super Admin at aal1: permission catalogue hidden');

-- ===== A user with one MFA role and one non-MFA role ===========================================
select tests.clear_authentication();
select tests.create_user('mixed');
select tests.assign('mixed', 'dpm', tests.id('B'));
insert into iam.user_assignments (user_id, role_id, district_id)
values (tests.uid('mixed'), tests.role_id('project_director'), tests.id('A'));
select tests.authenticate_as('mixed', 'aal1');
select ok(authz.can('core.district.read', tests.id('B'), null), 'mixed user at aal1: the non-MFA role (B) counts');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'mixed user at aal1: the MFA role (A) does not');
select tests.authenticate_as('mixed', 'aal2');
select ok(authz.can('core.district.read', tests.id('A'), null), 'mixed user at aal2: both count');

-- ===== Configuration change re-derives scopes (no code change) =================================
select tests.clear_authentication();
update iam.roles set mfa_required = true where id = tests.role_id('dpm');
select tests.authenticate_as('dpm_a', 'aal1');
select ok(not authz.can('core.district.read', tests.id('A'), null), 'turning mfa_required on for a role applies at once');
select tests.clear_authentication();
update iam.roles set mfa_required = false where id = tests.role_id('dpm');
select tests.authenticate_as('dpm_a', 'aal1');
select ok(authz.can('core.district.read', tests.id('A'), null), 'turning it off again restores aal1 access');

-- ===== portal.my_context reports the requirement ================================================
select tests.authenticate_as('pd_a', 'aal1');
select is((portal.my_context() ->> 'mfa_required')::boolean, true, 'my_context: PD at aal1 is told two-step verification is required');
select is(portal.my_context() ->> 'aal', 'aal1', 'my_context: reports aal1');
select is(jsonb_array_length(portal.my_context() -> 'districts'), 0, 'my_context: PD at aal1 gets no district permissions');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, true, 'my_context: PD at aal1 still has an active assignment');
select is((portal.my_context() ->> 'idle_timeout_minutes')::int, 30, 'my_context: idle timeout from the role (30)');
select tests.authenticate_as('pd_a', 'aal2');
select is(jsonb_array_length(portal.my_context() -> 'districts'), 1, 'my_context: PD at aal2 gets its district');
select tests.authenticate_as('dpm_a', 'aal1');
select is((portal.my_context() ->> 'mfa_required')::boolean, false, 'my_context: DPM does not require two-step verification');
select ok((portal.my_context() ->> 'idle_timeout_minutes')::int > 30, 'my_context: DPM has the longer idle timeout');

select tests.clear_authentication();
select * from finish();
rollback;
