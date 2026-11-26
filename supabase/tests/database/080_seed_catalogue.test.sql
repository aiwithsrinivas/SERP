-- Seeded catalogue and registry: roles and levels from ROLE_PERMISSION_MATRIX, the reserved full-control
-- permission, delegation defaults, all LGD districts with two pilots, and internal geography consistency.
-- (Counts against the LGD CSV files are checked by tools/db-harness Vitest tests.)
begin;
select no_plan();

select is((select count(*) from iam.roles where district_id is null and is_system), 13::bigint, '13 system role templates');
select results_eq(
  $$select key, level from iam.roles where district_id is null and is_system order by level desc, key$$,
  $$values ('platform_super_admin', 100), ('state_admin', 90), ('project_director', 80), ('district_admin', 70),
           ('dpm', 60), ('module_admin', 55), ('apm', 50), ('district_coordinator', 50), ('content_editor', 40),
           ('ifc_anchor', 30), ('crp', 20), ('partner_user', 15), ('viewer', 10)$$,
  'role keys and levels match ROLE_PERMISSION_MATRIX §1');
select is(
  (select array_agg(r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
    where rp.permission_code = 'platform.full_control' and rp.deleted_at is null),
  array['platform_super_admin'], 'only the Super Admin template holds platform.full_control');
select is(
  (select count(*) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
    where rp.permission_code like 'platform.%' and r.key <> 'platform_super_admin'),
  0::bigint, 'no other role bundles a platform.* permission');
select is((select count(*) from iam.permissions p left join core.modules m on m.key = p.module_key where m.key is null),
  0::bigint, 'every permission belongs to a registered module');
select is((select count(*) from core.delegation_policies where district_id is null and capability in ('district.create', 'module.enable', 'user.manage', 'role.create')), 7::bigint, '7 seeded all-district delegation defaults of the foundation capabilities (later modules seed their own)');
select is(
  (select effect from core.delegation_policies d join iam.roles r on r.id = d.grantee_role_id
    where d.capability = 'module.enable' and r.key = 'district_admin'),
  'request', 'District Admin may only request modules');

select is((select count(*) from core.districts where source_system = 'lgd'), 28::bigint, 'all 28 LGD districts are registered');
select is((select count(*) from core.districts where status = 'pilot'), 2::bigint, 'two pilot districts (configuration)');
select is((select count(*) from core.districts where status not in ('pilot', 'planned')), 0::bigint, 'every other district is planned');
select is((select count(*) from core.districts d where not exists (
             select 1 from geo.geo_units g where g.district_id = d.id and g.level = 'district')),
  0::bigint, 'every district has its district-level geography unit');
select is((select count(*) from geo.geo_units where trust_level <> 'reference' and source_system = 'lgd'),
  0::bigint, 'LGD mirror data is trust_level = reference');
select is(
  (select count(*) from geo.geo_units g join core.districts d on d.id = g.district_id
    where g.path::text not like 'd' || d.lgd_code || '%'),
  0::bigint, 'every unit''s path starts with its own district code');
select is(
  (select count(*) from (select district_id from geo.geo_units where level = 'village'
                          except
                         select district_id from geo.geo_units where level = 'mandal') x),
  0::bigint, 'villages only exist in districts that have mandals');

select * from finish();
rollback;
