-- RLS matrix for core: districts, district_domains, modules, district_modules, delegation_policies.
-- role × district × action (select / insert / update); anon; Super Admin; role without the permission.
begin;
select no_plan();
select tests.setup_cast();

-- Fixtures (as the session owner).
insert into core.district_domains (hostname, district_id, is_primary, status) values
  ('a.test.invalid', tests.id('A'), true, 'active'),
  ('b.test.invalid', tests.id('B'), true, 'active'),
  ('a-pending.test.invalid', tests.id('A'), false, 'pending'),
  ('planned.test.invalid', (select id from core.districts where status = 'planned' order by lgd_code limit 1), true, 'active');
insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'audit'), (tests.id('B'), 'audit');
select tests.remember('PLANNED', (select id from core.districts where status = 'planned' order by lgd_code limit 1));

-- ===== core.districts =========================================================================
select tests.authenticate_anon();
select is((select count(id) from core.districts), 2::bigint, 'anon: sees only the pilot/live districts (2 pilots)');
select is((select count(id) from core.districts where status = 'planned'), 0::bigint, 'anon: planned districts are hidden');
select throws_ok($$select created_by from core.districts$$, '42501', null, 'anon: housekeeping columns are not readable');
select throws_ok($$insert into core.districts (code, name_en, lgd_code) values ('x-test', 'X', '999901')$$, '42501', null, 'anon: cannot insert districts');
select throws_ok($$update core.districts set contact = '{}' $$, '42501', null, 'anon: cannot update districts');

select tests.authenticate_as('super');
select is((select count(*) from core.districts), 28::bigint, 'Super Admin: sees all 28 districts');
select lives_ok($$insert into core.districts (code, name_en, lgd_code) values ('x-test', 'X Test', '999901')$$, 'Super Admin: can register a district');
with u as (update core.districts set contact = '{"phone":"test"}' where id = tests.id('B') returning 1)
select is(count(*)::int, 1, 'Super Admin: can update any district') from u;

select tests.authenticate_as('state');
select is((select count(*) from core.districts where code <> 'x-test'), 28::bigint, 'State Admin: sees all districts');
select throws_ok($$insert into core.districts (code, name_en, lgd_code) values ('y-test', 'Y Test', '999902')$$, '42501', null, 'State Admin: cannot create districts (request only)');
with u as (update core.districts set contact = '{"phone":"state"}' where id = tests.id('B') returning 1)
select is(count(*)::int, 1, 'State Admin: can update district B') from u;

select tests.authenticate_as('da_a');
select is((select count(*) from core.districts), 1::bigint, 'DA A: sees only district A');
with u as (update core.districts set branding = '{"accent":"test"}' where id = tests.id('A') returning 1)
select is(count(*)::int, 1, 'DA A: can update district A') from u;
with u as (update core.districts set branding = '{"accent":"test"}' where id = tests.id('B') returning 1)
select is(count(*)::int, 0, 'DA A: cannot update district B') from u;
select throws_ok($$insert into core.districts (code, name_en, lgd_code) values ('z-test', 'Z Test', '999903')$$, '42501', null, 'DA A: cannot create districts');

select tests.authenticate_as('pd_a');
select is((select count(*) from core.districts), 1::bigint, 'PD A: sees only district A');
select is((select count(*) from core.districts where id = tests.id('B')), 0::bigint, 'PD A: district B invisible');
with u as (update core.districts set contact = '{}' where id = tests.id('A') returning 1)
select is(count(*)::int, 0, 'PD A: cannot update district A (no core.district.update)') from u;

select tests.authenticate_as('apm_a');
select is((select count(*) from core.districts), 1::bigint, 'APM A (mandal scope): sees district A for the portal shell');
select tests.authenticate_as('crp_a');
select is((select count(*) from core.districts), 1::bigint, 'CRP A (village scope): sees district A');
select tests.authenticate_as('pd_b');
select is((select array_agg(id) from core.districts), array[tests.id('B')], 'PD B: sees only district B');
select tests.authenticate_as('partner_a');
select is((select count(*) from core.districts), 0::bigint, 'partner_user (no permission): sees no district');
select tests.authenticate_as('nobody');
select is((select count(*) from core.districts), 0::bigint, 'user without assignment: sees no district');
select tests.authenticate_as('ended_a');
select is((select count(*) from core.districts), 0::bigint, 'ended assignment: sees no district');
select tests.authenticate_as('suspended_a');
select is((select count(*) from core.districts), 0::bigint, 'suspended user: sees no district');

-- ===== core.district_domains ==================================================================
select tests.authenticate_anon();
select is((select array_agg(hostname order by hostname) from core.district_domains where hostname like '%.test.invalid'),
  array['a.test.invalid', 'b.test.invalid'], 'anon: resolves only active hostnames of pilot/live districts');
select throws_ok($$insert into core.district_domains (hostname, district_id) values ('evil.test.invalid', tests.id('A'))$$, '42501', null, 'anon: cannot add hostnames');

select tests.authenticate_as('pd_a');
select is((select count(*) from core.district_domains where hostname like '%.test.invalid'), 2::bigint, 'PD A: sees A''s hostnames (active and pending), not B''s');
select tests.authenticate_as('state');
select is((select count(*) from core.district_domains where hostname like '%.test.invalid'), 4::bigint, 'State Admin: sees every hostname');
select lives_ok($$insert into core.district_domains (hostname, district_id) values ('a2.test.invalid', tests.id('A'))$$, 'State Admin: can add a hostname (core.domain.manage)');
with u as (update core.district_domains set status = 'disabled' where hostname = 'b.test.invalid' returning 1)
select is(count(*)::int, 1, 'State Admin: can change a hostname') from u;
select tests.authenticate_as('da_a');
select throws_ok($$insert into core.district_domains (hostname, district_id) values ('a3.test.invalid', tests.id('A'))$$, '42501', null, 'DA A: cannot add hostnames (no core.domain.manage)');
with u as (update core.district_domains set status = 'disabled' where hostname = 'a.test.invalid' returning 1)
select is(count(*)::int, 0, 'DA A: cannot change hostnames') from u;

-- ===== core.modules ===========================================================================
select tests.authenticate_anon();
select throws_ok($$select count(*) from core.modules$$, '42501', null, 'anon: no access to the module registry');
select tests.authenticate_as('pd_a');
select is((select count(*) from core.modules), tests.owner_count('core.modules'), 'PD A (member): reads the whole module registry');
with u as (update core.modules set version = '9.9.9' where key = 'core' returning 1)
select is(count(*)::int, 0, 'PD A: cannot change modules') from u;
select tests.authenticate_as('nobody');
select is((select count(*) from core.modules), 0::bigint, 'non-member: module registry hidden');
select tests.authenticate_as('state');
select throws_ok($$insert into core.modules (key, name_en, kind) values ('test-mod', 'Test', 'domain')$$, '42501', null, 'State Admin: cannot install modules');
with u as (update core.modules set version = '9.9.9' where key = 'core' returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change the registry') from u;
select tests.authenticate_as('super');
select lives_ok($$insert into core.modules (key, name_en, kind) values ('test-mod', 'Test', 'domain')$$, 'Super Admin: can install modules');
with u as (update core.modules set version = '0.1.1' where key = 'test-mod' returning 1)
select is(count(*)::int, 1, 'Super Admin: can change modules') from u;

-- ===== core.district_modules ==================================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from core.district_modules), 1::bigint, 'PD A: sees A''s module rows only');
select tests.authenticate_as('pd_b');
select is((select count(*) from core.district_modules where district_id = tests.id('A')), 0::bigint, 'PD B: cannot see A''s module rows');
select tests.authenticate_as('state');
select is((select count(*) from core.district_modules), 2::bigint, 'State Admin: sees all module rows');
select lives_ok($$insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'test-mod')$$, 'State Admin: can enable a module for A (permission + delegation allow)');
with u as (update core.district_modules set status = 'disabled' where district_id = tests.id('B') returning 1)
select is(count(*)::int, 1, 'State Admin: can disable a module in B') from u;
select tests.authenticate_as('da_a');
select throws_ok($$insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'geography')$$, '42501', null, 'DA A: cannot enable modules (delegation is request-only)');
with u as (update core.district_modules set status = 'enabled' where district_id = tests.id('A') returning 1)
select is(count(*)::int, 0, 'DA A: cannot change module rows without delegation') from u;

select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('module.enable', tests.role_id('district_admin'), tests.id('A'), 'allow', 'test: onboarding exception for A');
select tests.authenticate_as('da_a');
select lives_ok($$insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'geography')$$, 'DA A: can enable a module once a district exception allows it');
select tests.authenticate_as('da_b');
select throws_ok($$insert into core.district_modules (district_id, module_key) values (tests.id('B'), 'geography')$$, '42501', null, 'DA B: the exception for A does not apply in B');
select tests.authenticate_as('pd_a');
select throws_ok($$insert into core.district_modules (district_id, module_key) values (tests.id('A'), 'identity')$$, '42501', null, 'PD A: no core.district.update/enable permission');

-- ===== core.delegation_policies ===============================================================
select tests.authenticate_as('state');
select is((select count(*) from core.delegation_policies where district_id is null and capability in ('district.create', 'module.enable', 'user.manage', 'role.create')), 7::bigint, 'State Admin: reads the all-district delegation rows (foundation capabilities)');
select tests.authenticate_as('da_a');
select is((select count(*) from core.delegation_policies where capability in ('district.create', 'module.enable', 'user.manage', 'role.create')), 8::bigint, 'DA A: reads all-district rows + A''s exception (foundation capabilities)');
select tests.authenticate_as('da_b');
select is((select count(*) from core.delegation_policies where district_id = tests.id('A')), 0::bigint, 'DA B: a district exception does not leak to another district');
select tests.authenticate_as('pd_a');
select is((select count(*) from core.delegation_policies), 0::bigint, 'PD A: no core.delegation.read');
select tests.authenticate_as('da_a');
select throws_ok($$insert into core.delegation_policies (capability, grantee_role_id, effect) values ('user.manage', tests.role_id('apm'), 'allow')$$, '42501', null, 'DA A: cannot write delegation_policies');
with u as (update core.delegation_policies set effect = 'allow' where district_id is null returning 1)
select is(count(*)::int, 0, 'DA A: cannot change delegation_policies') from u;
select tests.authenticate_as('state');
select throws_ok($$insert into core.delegation_policies (capability, grantee_role_id, effect) values ('user.manage', tests.role_id('apm'), 'allow')$$, '42501', null, 'State Admin: cannot write delegation_policies');
with u as (update core.delegation_policies set reason = 'x' where district_id is null returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change delegation_policies') from u;
select tests.authenticate_as('super');
select lives_ok($$insert into core.delegation_policies (capability, grantee_role_id, effect, reason) values ('user.manage', tests.role_id('apm'), 'request', 'test')$$, 'Super Admin: writes delegation_policies');
with u as (update core.delegation_policies set effect = 'deny' where capability = 'user.manage' and grantee_role_id = tests.role_id('apm') returning 1)
select is(count(*)::int, 1, 'Super Admin: changes delegation_policies') from u;

select tests.clear_authentication();
select * from finish();
rollback;
