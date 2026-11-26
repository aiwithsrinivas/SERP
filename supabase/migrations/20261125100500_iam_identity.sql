-- Module: identity · Permissions, roles, role bundles, profiles and user assignments; scope derivation.
-- DATABASE_DESIGN §3 (ERD), §3.2; SECURITY_DESIGN §2; ROLE_PERMISSION_MATRIX.
-- Code checks permission codes, never role names (ADR-05). Roles are data (seeded state templates).
-- Write policies for roles, role_permissions and user_assignments need delegation checks and are added
-- in 20261125100700_iam_grant_rules.sql; until then RLS is enabled and those writes are denied.

-- ---------------------------------------------------------------------------------------------
-- iam.permissions (catalogue, generated from module manifests)
-- ---------------------------------------------------------------------------------------------
create table iam.permissions (
  code        text primary key check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  module_key  text not null references core.modules (key),
  action      text not null check (action in ('read', 'create', 'update', 'delete', 'verify', 'approve',
                                              'publish', 'import', 'export', 'admin')),
  description text not null,
  created_at  timestamptz not null default now(),
  created_by  uuid references auth.users (id) on delete set null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id) on delete set null,
  row_version integer not null default 1,
  deleted_at  timestamptz
);

comment on table iam.permissions is 'Permission catalogue: one code per action on a module, e.g. geo.unit.read (SECURITY_DESIGN §2.1). Generated from module manifests; new codes only by the Super Admin.';
comment on column iam.permissions.code is 'Permission code <area>.<entity>.<action>; the only thing code and RLS check.';
comment on column iam.permissions.module_key is 'Module that declares the permission (core.modules.key).';
comment on column iam.permissions.action is 'read | create | update | delete | verify | approve | publish | import | export | admin.';
comment on column iam.permissions.description is 'What the permission allows (English).';
comment on column iam.permissions.created_at is 'When the row was created.';
comment on column iam.permissions.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.permissions.updated_at is 'When the row was last changed.';
comment on column iam.permissions.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.permissions.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.permissions.deleted_at is 'Soft-delete time; a deleted permission grants nothing.';

create index permissions_module_idx on iam.permissions (module_key);

-- ---------------------------------------------------------------------------------------------
-- iam.roles (bundles of permissions; state templates have district_id = null)
-- ---------------------------------------------------------------------------------------------
create table iam.roles (
  id            uuid primary key default gen_random_uuid(),
  key           text not null check (key ~ '^[a-z][a-z0-9_]*$'),
  district_id   uuid references core.districts (id),
  name_en       text not null,
  name_te       text,
  level         integer not null check (level between 0 and 100),
  is_system     boolean not null default false,
  record_status text not null default 'active' check (record_status in ('active', 'inactive')),
  created_at    timestamptz not null default now(),
  created_by    uuid references auth.users (id) on delete set null,
  updated_at    timestamptz not null default now(),
  updated_by    uuid references auth.users (id) on delete set null,
  row_version   integer not null default 1,
  deleted_at    timestamptz,
  constraint roles_key_district_uniq unique nulls not distinct (key, district_id)
);

comment on table iam.roles is 'Roles: named bundles of permissions (ROLE_PERMISSION_MATRIX §1). district_id null = state template; a district may hold its own roles. Role keys are data, never checked in code.';
comment on column iam.roles.id is 'Role id.';
comment on column iam.roles.key is 'Role key, e.g. project_director; unique per district (null = state template).';
comment on column iam.roles.district_id is 'District that owns the role; null = state template available to every district.';
comment on column iam.roles.name_en is 'Display name in English.';
comment on column iam.roles.name_te is 'Display name in Telugu; null until supplied (pending native-speaker review).';
comment on column iam.roles.level is 'Delegation level 0–100: a user may grant only roles with a lower level, within their own scope.';
comment on column iam.roles.is_system is 'Seeded template; editable only by the Super Admin.';
comment on column iam.roles.record_status is 'active | inactive; an inactive role grants nothing.';
comment on column iam.roles.created_at is 'When the row was created.';
comment on column iam.roles.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.roles.updated_at is 'When the row was last changed.';
comment on column iam.roles.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.roles.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.roles.deleted_at is 'Soft-delete time; a deleted role grants nothing.';

create index roles_district_idx on iam.roles (district_id);

-- ---------------------------------------------------------------------------------------------
-- iam.role_permissions
-- ---------------------------------------------------------------------------------------------
create table iam.role_permissions (
  role_id         uuid not null references iam.roles (id),
  permission_code text not null references iam.permissions (code),
  created_at      timestamptz not null default now(),
  created_by      uuid references auth.users (id) on delete set null,
  updated_at      timestamptz not null default now(),
  updated_by      uuid references auth.users (id) on delete set null,
  row_version     integer not null default 1,
  deleted_at      timestamptz,
  primary key (role_id, permission_code)
);

comment on table iam.role_permissions is 'Which permissions each role bundles. Removing a permission is a soft delete (deleted_at), never a hard delete.';
comment on column iam.role_permissions.role_id is 'Role (iam.roles.id).';
comment on column iam.role_permissions.permission_code is 'Permission (iam.permissions.code).';
comment on column iam.role_permissions.created_at is 'When the row was created.';
comment on column iam.role_permissions.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.role_permissions.updated_at is 'When the row was last changed.';
comment on column iam.role_permissions.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.role_permissions.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.role_permissions.deleted_at is 'When the permission was removed from the role; null = granted.';

create index role_permissions_permission_idx on iam.role_permissions (permission_code);

-- ---------------------------------------------------------------------------------------------
-- iam.profiles (one per auth.users row)
-- ---------------------------------------------------------------------------------------------
create table iam.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  full_name        text,
  email            text,
  preferred_locale text check (preferred_locale in ('te', 'en')),
  status           text not null default 'invited' check (status in ('invited', 'active', 'suspended')),
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table iam.profiles is 'Staff profile for each Supabase Auth user (created by trigger on auth.users). Restricted personal data: visible to the user and to admins whose scope covers the user''s assignments.';
comment on column iam.profiles.id is 'Same id as auth.users.id.';
comment on column iam.profiles.full_name is 'Display name.';
comment on column iam.profiles.email is 'Sign-in email copied from auth.users (restricted).';
comment on column iam.profiles.preferred_locale is 'Interface language chosen by the user: te | en; null = district default.';
comment on column iam.profiles.status is 'invited | active | suspended. A suspended user holds no scopes.';
comment on column iam.profiles.created_at is 'When the row was created.';
comment on column iam.profiles.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.profiles.updated_at is 'When the row was last changed.';
comment on column iam.profiles.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.profiles.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.profiles.deleted_at is 'Soft-delete time.';

-- ---------------------------------------------------------------------------------------------
-- iam.user_assignments (user + role, scoped to district, geography root, modules, validity)
-- ---------------------------------------------------------------------------------------------
create table iam.user_assignments (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references auth.users (id),
  role_id           uuid not null references iam.roles (id),
  district_id       uuid references core.districts (id),
  scope_geo_unit_id uuid references geo.geo_units (id),
  module_keys       text[],
  valid_from        date not null default current_date,
  valid_to          date,
  assigned_by       uuid references auth.users (id) on delete set null,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint user_assignments_state_has_no_geo check (district_id is not null or scope_geo_unit_id is null),
  constraint user_assignments_valid_range check (valid_to is null or valid_to >= valid_from)
);

comment on table iam.user_assignments is 'Grants a role to a user, scoped to a district (null = all districts, state users), a geography root (null = whole district), optional modules and a validity window (SECURITY_DESIGN §2.1). History: end-date instead of deleting.';
comment on column iam.user_assignments.id is 'Assignment id.';
comment on column iam.user_assignments.user_id is 'User receiving the role (auth.users.id).';
comment on column iam.user_assignments.role_id is 'Role granted (iam.roles.id).';
comment on column iam.user_assignments.district_id is 'District of the assignment; null = all districts (state-level).';
comment on column iam.user_assignments.scope_geo_unit_id is 'Geography root of the scope (geo.geo_units.id) in the same district; null = whole district.';
comment on column iam.user_assignments.module_keys is 'Limits the role to these modules (core.modules.key); null = every module the role allows.';
comment on column iam.user_assignments.valid_from is 'First day the assignment is valid (inclusive).';
comment on column iam.user_assignments.valid_to is 'Day the assignment ends (exclusive): access stops at the start of this date. Setting it to today revokes immediately.';
comment on column iam.user_assignments.assigned_by is 'auth.users id that granted the assignment (set by trigger).';
comment on column iam.user_assignments.created_at is 'When the row was created.';
comment on column iam.user_assignments.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.user_assignments.updated_at is 'When the row was last changed.';
comment on column iam.user_assignments.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.user_assignments.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.user_assignments.deleted_at is 'Soft-delete time; a deleted assignment grants nothing.';

create index user_assignments_user_idx on iam.user_assignments (user_id);
create index user_assignments_district_idx on iam.user_assignments (district_id);
create index user_assignments_role_idx on iam.user_assignments (role_id);
create index user_assignments_scope_idx on iam.user_assignments (scope_geo_unit_id);

-- Validation: the scope root and a district role must belong to the assignment's district; module keys
-- must exist. assigned_by always comes from the session.
create function iam.tg_user_assignments_validate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role_district uuid;
  v_unit_district uuid;
begin
  select r.district_id into v_role_district from iam.roles r where r.id = new.role_id;
  if v_role_district is not null and v_role_district is distinct from new.district_id then
    raise exception using errcode = '23514', message = 'assignment: a district role can only be assigned in its own district';
  end if;

  if new.scope_geo_unit_id is not null then
    select g.district_id into v_unit_district from geo.geo_units g where g.id = new.scope_geo_unit_id;
    if v_unit_district is distinct from new.district_id then
      raise exception using errcode = '23514', message = 'assignment: the geography scope belongs to a different district';
    end if;
  end if;

  if new.module_keys is not null and exists (
       select 1 from unnest(new.module_keys) k where not exists (select 1 from core.modules m where m.key = k)
     ) then
    raise exception using errcode = '23503', message = 'assignment: unknown module key';
  end if;

  if tg_op = 'INSERT' then
    new.assigned_by := auth.uid();
  else
    new.assigned_by := old.assigned_by;
  end if;
  return new;
end;
$$;

comment on function iam.tg_user_assignments_validate() is 'BEFORE INSERT/UPDATE on iam.user_assignments: same-district role and geography scope, known module keys, assigned_by from the session.';

-- ---------------------------------------------------------------------------------------------
-- Scope derivation: authz.user_scopes is rebuilt per user whenever an input changes.
-- ---------------------------------------------------------------------------------------------
create function authz.refresh_user_scopes(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from authz.user_scopes where user_id = p_user_id;

  insert into authz.user_scopes (assignment_id, permission_code, user_id, district_id, scope_path, valid_from, valid_to)
  select distinct a.id, rp.permission_code, a.user_id, a.district_id, g.path, a.valid_from, a.valid_to
    from iam.user_assignments a
    join iam.roles r             on r.id = a.role_id and r.deleted_at is null and r.record_status = 'active'
    join iam.role_permissions rp on rp.role_id = r.id and rp.deleted_at is null
    join iam.permissions p       on p.code = rp.permission_code and p.deleted_at is null
    left join geo.geo_units g    on g.id = a.scope_geo_unit_id
   where a.user_id = p_user_id
     and a.deleted_at is null
     and (a.module_keys is null or p.module_key = any (a.module_keys))
     and not exists (select 1 from iam.profiles pr where pr.id = a.user_id and pr.status = 'suspended');
end;
$$;

comment on function authz.refresh_user_scopes(uuid) is 'Rebuilds authz.user_scopes for one user from assignments, roles, role bundles and permissions. Called by triggers only.';

create function authz.refresh_scopes_for_geo_unit(p_geo_unit_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
begin
  for v_user in select distinct a.user_id from iam.user_assignments a where a.scope_geo_unit_id = p_geo_unit_id loop
    perform authz.refresh_user_scopes(v_user);
  end loop;
end;
$$;

comment on function authz.refresh_scopes_for_geo_unit(uuid) is 'Re-derives the scopes of every user whose assignment is rooted at the given geography unit.';

create function authz.tg_refresh_scopes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
begin
  if tg_table_schema = 'iam' and tg_table_name = 'user_assignments' then
    if tg_op in ('UPDATE', 'DELETE') then perform authz.refresh_user_scopes(old.user_id); end if;
    if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.user_id is distinct from old.user_id) then
      perform authz.refresh_user_scopes(new.user_id);
    end if;
  elsif tg_table_name = 'profiles' then
    perform authz.refresh_user_scopes(coalesce(new.id, old.id));
  elsif tg_table_name = 'roles' then
    for v_user in select distinct a.user_id from iam.user_assignments a where a.role_id = coalesce(new.id, old.id) loop
      perform authz.refresh_user_scopes(v_user);
    end loop;
  elsif tg_table_name = 'role_permissions' then
    for v_user in select distinct a.user_id from iam.user_assignments a
                   where a.role_id in (coalesce(new.role_id, old.role_id), coalesce(old.role_id, new.role_id)) loop
      perform authz.refresh_user_scopes(v_user);
    end loop;
  elsif tg_table_name = 'permissions' then
    for v_user in select distinct a.user_id
                    from iam.user_assignments a
                    join iam.role_permissions rp on rp.role_id = a.role_id
                   where rp.permission_code = coalesce(new.code, old.code) loop
      perform authz.refresh_user_scopes(v_user);
    end loop;
  end if;
  return null;
end;
$$;

comment on function authz.tg_refresh_scopes() is 'AFTER trigger on iam.user_assignments, profiles (status), roles, role_permissions and permissions: keeps authz.user_scopes in step.';

revoke execute on function authz.refresh_user_scopes(uuid) from public;
revoke execute on function authz.refresh_scopes_for_geo_unit(uuid) from public;
revoke execute on function authz.tg_refresh_scopes() from public;

-- Helper lookups used by policies (security definer so they read through RLS).
create function authz.geo_path_of(p_geo_unit_id uuid)
returns extensions.ltree
language sql
stable
security definer
set search_path = ''
as $$
  select g.path from geo.geo_units g where g.id = p_geo_unit_id;
$$;

comment on function authz.geo_path_of(uuid) is 'Path of a geography unit (null for null), for policies on tables that reference a scope unit.';

create function iam.role_keys_of(p_user_id uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct r.key order by r.key), '{}'::text[])
    from iam.user_assignments a
    join iam.roles r on r.id = a.role_id
   where a.user_id = p_user_id
     and a.deleted_at is null
     and a.valid_from <= current_date
     and (a.valid_to is null or a.valid_to > current_date);
$$;

comment on function iam.role_keys_of(uuid) is 'Role keys a user currently holds; recorded on audit events (never used for authorisation).';
revoke execute on function iam.role_keys_of(uuid) from public;

-- Profiles readable/updatable by admins whose scope covers one of the user's assignments.
create function authz.can_read_profile(p_user_id uuid)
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
       and authz.can('iam.user.read', a.district_id, authz.geo_path_of(a.scope_geo_unit_id))
  );
$$;

comment on function authz.can_read_profile(uuid) is 'True when the signed-in user may read the profile: iam.user.read over one of the target user''s assignments.';

-- ---------------------------------------------------------------------------------------------
-- Profile creation from Supabase Auth, and the profile guard
-- ---------------------------------------------------------------------------------------------
create function iam.tg_auth_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into iam.profiles (id, email, full_name)
  values (new.id, new.email, nullif(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return null;
end;
$$;

comment on function iam.tg_auth_user_created() is 'AFTER INSERT on auth.users: creates the iam.profiles row (invite-only accounts; SECURITY_DESIGN §3).';
revoke execute on function iam.tg_auth_user_created() from public;

create trigger on_auth_user_created_iam_profile
  after insert on auth.users
  for each row execute function iam.tg_auth_user_created();

-- A user may edit their own name and language, but status and email change only through an admin
-- (authz.can_update_profile, added with the grant rules) or a system process.
create function iam.tg_profiles_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (new.status, new.email) is distinct from (old.status, old.email)
     and auth.uid() is not null
     and not authz.can_update_profile(new.id)
  then
    raise exception using errcode = '42501', message = 'profile: status and email can be changed only by an authorised administrator';
  end if;
  return new;
end;
$$;

comment on function iam.tg_profiles_guard() is 'BEFORE UPDATE on iam.profiles: only authorised administrators change status or email.';

-- ---------------------------------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------------------------------
create trigger permissions_10_housekeeping before insert or update on iam.permissions
  for each row execute function core.tg_row_housekeeping();
create trigger permissions_80_scopes after update on iam.permissions
  for each row execute function authz.tg_refresh_scopes();
create trigger permissions_90_audit after insert or update or delete on iam.permissions
  for each row execute function audit.tg_row_change('code', '', '');

create trigger roles_10_housekeeping before insert or update on iam.roles
  for each row execute function core.tg_row_housekeeping();
create trigger roles_80_scopes after update on iam.roles
  for each row execute function authz.tg_refresh_scopes();
create trigger roles_90_audit after insert or update or delete on iam.roles
  for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger role_permissions_10_housekeeping before insert or update on iam.role_permissions
  for each row execute function core.tg_row_housekeeping();
create trigger role_permissions_80_scopes after insert or update or delete on iam.role_permissions
  for each row execute function authz.tg_refresh_scopes();
create trigger role_permissions_90_audit after insert or update or delete on iam.role_permissions
  for each row execute function audit.tg_row_change('role_id,permission_code', '', '');

create trigger profiles_05_guard before update on iam.profiles
  for each row execute function iam.tg_profiles_guard();
create trigger profiles_10_housekeeping before insert or update on iam.profiles
  for each row execute function core.tg_row_housekeeping();
create trigger profiles_80_scopes after update of status on iam.profiles
  for each row execute function authz.tg_refresh_scopes();
create trigger profiles_90_audit after insert or update or delete on iam.profiles
  for each row execute function audit.tg_row_change('id', '', '');

create trigger user_assignments_05_validate before insert or update on iam.user_assignments
  for each row execute function iam.tg_user_assignments_validate();
create trigger user_assignments_10_housekeeping before insert or update on iam.user_assignments
  for each row execute function core.tg_row_housekeeping();
create trigger user_assignments_80_scopes after insert or update or delete on iam.user_assignments
  for each row execute function authz.tg_refresh_scopes();
create trigger user_assignments_90_audit after insert or update or delete on iam.user_assignments
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- RLS (select policies here; write policies needing delegation are in 20261125100700_iam_grant_rules)
-- ---------------------------------------------------------------------------------------------
alter table iam.permissions enable row level security;
alter table iam.roles enable row level security;
alter table iam.role_permissions enable row level security;
alter table iam.profiles enable row level security;
alter table iam.user_assignments enable row level security;

create policy permissions_select on iam.permissions for select to authenticated
  using (authz.is_member());
create policy permissions_insert on iam.permissions for insert to authenticated
  with check (authz.can('platform.permission.manage', null, null));
create policy permissions_update on iam.permissions for update to authenticated
  using (authz.can('platform.permission.manage', null, null))
  with check (authz.can('platform.permission.manage', null, null));

create policy roles_select on iam.roles for select to authenticated
  using (authz.is_member() and (district_id is null or authz.can_reach('core.district.read', district_id, null)));

create function authz.can_see_role(p_role_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.is_member() and exists (
    select 1 from iam.roles r
     where r.id = p_role_id
       and (r.district_id is null or authz.can_reach('core.district.read', r.district_id, null))
  );
$$;

comment on function authz.can_see_role(uuid) is 'True when the signed-in user may see the role (state template, or a role of a district they can reach).';

create policy role_permissions_select on iam.role_permissions for select to authenticated
  using (authz.can_see_role(role_id));

create policy profiles_select on iam.profiles for select to authenticated
  using (id = (select auth.uid()) or authz.can_read_profile(id));
create policy profiles_insert on iam.profiles for insert to authenticated
  with check (authz.can('iam.user.invite', null, null));

create policy user_assignments_select on iam.user_assignments for select to authenticated
  using (user_id = (select auth.uid())
         or authz.can('iam.assignment.read', district_id, authz.geo_path_of(scope_geo_unit_id)));

grant usage on schema iam to authenticated, service_role;
grant select, insert, update on iam.permissions, iam.roles, iam.role_permissions, iam.profiles, iam.user_assignments to authenticated;
grant all on iam.permissions, iam.roles, iam.role_permissions, iam.profiles, iam.user_assignments to service_role;
revoke execute on function authz.geo_path_of(uuid), authz.can_read_profile(uuid), authz.can_see_role(uuid) from public;
grant execute on function authz.geo_path_of(uuid) to authenticated, service_role;
grant execute on function authz.can_read_profile(uuid) to authenticated, service_role;
grant execute on function authz.can_see_role(uuid) to authenticated, service_role;
