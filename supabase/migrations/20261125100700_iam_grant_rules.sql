-- Module: identity · Grant rules and the write policies for roles, role bundles, profiles and assignments.
-- ROLE_PERMISSION_MATRIX §1 (levels), §4 (separation of duties); SECURITY_DESIGN §5 (elevation of privilege);
-- DATABASE_DESIGN §7.2 (a delegable action needs the permission AND a delegation row).
-- Rules: a user may grant only roles with a LOWER level than their own, within their own scope; a district
-- role may bundle only permissions the creator holds in that district; platform.* permissions and system
-- templates are reserved for the Super Admin.

create function authz.max_role_level(p_district_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(max(r.level), 0)
    from iam.user_assignments a
    join iam.roles r on r.id = a.role_id and r.deleted_at is null and r.record_status = 'active'
   where a.user_id = (select auth.uid())
     and a.deleted_at is null
     and a.valid_from <= current_date
     and (a.valid_to is null or a.valid_to > current_date)
     and (a.district_id is null or a.district_id = p_district_id)
     and not exists (select 1 from iam.profiles p where p.id = a.user_id and p.status = 'suspended');
$$;

comment on function authz.max_role_level(uuid) is 'Highest role level the signed-in user currently holds in the district (state assignments count everywhere).';

create function authz.user_max_level(p_user_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(max(r.level), 0)
    from iam.user_assignments a
    join iam.roles r on r.id = a.role_id and r.deleted_at is null
   where a.user_id = p_user_id
     and a.deleted_at is null
     and (a.valid_to is null or a.valid_to > current_date);
$$;

comment on function authz.user_max_level(uuid) is 'Highest role level any current or future assignment gives the target user (anywhere).';

-- Can the signed-in user grant this role in this district? (level strictly lower, district role only in
-- its own district, never a role that bundles platform.* permissions).
create function authz.can_grant_role(p_role_id uuid, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1
      from iam.roles r
     where r.id = p_role_id
       and r.deleted_at is null
       and r.record_status = 'active'
       and (r.district_id is null or r.district_id = p_district_id)
       and r.level < authz.max_role_level(p_district_id)
       and not exists (
             select 1 from iam.role_permissions rp
              where rp.role_id = r.id and rp.deleted_at is null and rp.permission_code like 'platform.%'
           )
  );
$$;

comment on function authz.can_grant_role(uuid, uuid) is 'True when the signed-in user may grant the role in the district: lower level than their own, same district, no platform.* permissions (ROLE_PERMISSION_MATRIX §1, §4).';

-- Role definition rule shared by insert and update on iam.roles.
create function authz.can_define_role(p_district_id uuid, p_level integer, p_is_system boolean)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or (
        not p_is_system
    and authz.can('iam.role.manage', p_district_id, null)
    and authz.delegated('role.create', p_district_id)
    and p_level < authz.max_role_level(p_district_id)
  );
$$;

comment on function authz.can_define_role(uuid, integer, boolean) is 'True when the signed-in user may create or change a role with this district, level and system flag (iam.role.manage + delegation role.create + lower level; system templates Super Admin only).';

create function authz.can_manage_role(p_role_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1 from iam.roles r
     where r.id = p_role_id
       and authz.can_define_role(r.district_id, r.level, r.is_system)
  );
$$;

comment on function authz.can_manage_role(uuid) is 'True when the signed-in user may change the existing role (and its bundle).';

-- A role bundle may contain only permissions the editor holds in the role's district; platform.* never.
create function authz.can_bundle_permission(p_role_id uuid, p_permission_code text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1 from iam.roles r
     where r.id = p_role_id
       and p_permission_code not like 'platform.%'
       and authz.can_define_role(r.district_id, r.level, r.is_system)
       and authz.can(p_permission_code, r.district_id, null)
  );
$$;

comment on function authz.can_bundle_permission(uuid, text) is 'True when the signed-in user may add the permission to the role: they manage the role and hold the permission district-wide there; platform.* is Super Admin only.';

-- Profiles: admins with iam.user.update over one of the target's assignments, delegated user.manage,
-- and a higher level than every role the target holds.
create function authz.can_update_profile(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1
      from iam.user_assignments a
     where a.user_id = p_user_id
       and a.deleted_at is null
       and authz.can('iam.user.update', a.district_id, authz.geo_path_of(a.scope_geo_unit_id))
       and authz.delegated('user.manage', a.district_id)
       and authz.user_max_level(p_user_id) < authz.max_role_level(a.district_id)
  );
$$;

comment on function authz.can_update_profile(uuid) is 'True when the signed-in user may change another user''s profile (status, email): iam.user.update in scope, delegated user.manage, higher level than the target.';

revoke execute on function authz.max_role_level(uuid), authz.user_max_level(uuid), authz.can_grant_role(uuid, uuid),
  authz.can_define_role(uuid, integer, boolean), authz.can_manage_role(uuid),
  authz.can_bundle_permission(uuid, text), authz.can_update_profile(uuid) from public;
grant execute on function authz.max_role_level(uuid), authz.user_max_level(uuid), authz.can_grant_role(uuid, uuid),
  authz.can_define_role(uuid, integer, boolean), authz.can_manage_role(uuid),
  authz.can_bundle_permission(uuid, text), authz.can_update_profile(uuid) to authenticated, service_role;

-- iam.roles
create policy roles_insert on iam.roles for insert to authenticated
  with check (authz.can_define_role(district_id, level, is_system));
create policy roles_update on iam.roles for update to authenticated
  using (authz.can_manage_role(id))
  with check (authz.can_define_role(district_id, level, is_system));

-- iam.role_permissions
create policy role_permissions_insert on iam.role_permissions for insert to authenticated
  with check (authz.can_bundle_permission(role_id, permission_code));
create policy role_permissions_update on iam.role_permissions for update to authenticated
  using (authz.can_manage_role(role_id))
  with check (authz.can_bundle_permission(role_id, permission_code));

-- iam.profiles
create policy profiles_update on iam.profiles for update to authenticated
  using (id = (select auth.uid()) or authz.can_update_profile(id))
  with check (id = (select auth.uid()) or authz.can_update_profile(id));

-- iam.user_assignments: iam.assignment.manage over the scope + delegated user.manage + grantable role.
create policy user_assignments_insert on iam.user_assignments for insert to authenticated
  with check (
        authz.can('iam.assignment.manage', district_id, authz.geo_path_of(scope_geo_unit_id))
    and authz.delegated('user.manage', district_id)
    and authz.can_grant_role(role_id, district_id)
  );
create policy user_assignments_update on iam.user_assignments for update to authenticated
  using (
        authz.can('iam.assignment.manage', district_id, authz.geo_path_of(scope_geo_unit_id))
    and authz.delegated('user.manage', district_id)
    and authz.can_grant_role(role_id, district_id)
  )
  with check (
        authz.can('iam.assignment.manage', district_id, authz.geo_path_of(scope_geo_unit_id))
    and authz.delegated('user.manage', district_id)
    and authz.can_grant_role(role_id, district_id)
  );
