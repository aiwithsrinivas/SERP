-- Module: identity (authz) · Derived scope table and the core permission checks used by every RLS policy.
-- SECURITY_DESIGN §2; DATABASE_DESIGN §3.1 "Derived scope table", §3.2.
-- authz is not exposed through the API. Policies call these functions; users cannot call them as RPCs.

create table authz.user_scopes (
  assignment_id   uuid not null,
  permission_code text not null,
  user_id         uuid not null references auth.users (id) on delete cascade,
  district_id     uuid,
  scope_path      extensions.ltree,
  valid_from      date,
  valid_to        date,
  refreshed_at    timestamptz not null default now(),
  primary key (assignment_id, permission_code)
);

comment on table authz.user_scopes is 'Derived, never edited by hand: one row per (assignment, permission) materialised from iam.user_assignments, iam.roles, iam.role_permissions and iam.permissions by trigger. Read only by authz.* functions (DATABASE_DESIGN §3.1).';
comment on column authz.user_scopes.assignment_id is 'iam.user_assignments.id the scope comes from.';
comment on column authz.user_scopes.permission_code is 'Permission code granted (iam.permissions.code).';
comment on column authz.user_scopes.user_id is 'User holding the scope (auth.users.id).';
comment on column authz.user_scopes.district_id is 'District of the assignment; null = all districts (state-level assignment).';
comment on column authz.user_scopes.scope_path is 'geo.geo_units.path of the assignment scope root; null = the whole district.';
comment on column authz.user_scopes.valid_from is 'First day the assignment is valid (inclusive); null = no start limit.';
comment on column authz.user_scopes.valid_to is 'Day the assignment ends (exclusive): access stops at the start of this date; null = open-ended.';
comment on column authz.user_scopes.refreshed_at is 'When this row was last derived.';

create index user_scopes_user_perm_idx on authz.user_scopes (user_id, permission_code);
create index user_scopes_user_district_idx on authz.user_scopes (user_id, district_id);

alter table authz.user_scopes enable row level security;
revoke all on authz.user_scopes from public;

-- True when the signed-in user holds the reserved permission platform.full_control at state level
-- (CLAUDE.md principle 9, DATABASE_DESIGN §7.2 rule 1). A permission code, never a role name.
create function authz.has_full_control()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from authz.user_scopes s
     where s.user_id = (select auth.uid())
       and s.permission_code = 'platform.full_control'
       and s.district_id is null
       and s.scope_path is null
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
  );
$$;

comment on function authz.has_full_control() is 'True when the signed-in user holds platform.full_control at state level (Platform Super Admin; CLAUDE.md principle 9).';

-- The core check (SECURITY_DESIGN §2.2). A row at p_geo_path is in scope when the user holds the
-- permission in that district (or state-wide) and the row lies at or below the scope root.
-- p_geo_path = null means a district-level object: only district-wide (or state) scopes match.
create function authz.can(p_permission text, p_district_id uuid, p_geo_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1
      from authz.user_scopes s
     where s.user_id = (select auth.uid())
       and s.permission_code = p_permission
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
       and (s.district_id is null or s.district_id = p_district_id)
       and (s.scope_path is null
            or (p_geo_path is not null and p_geo_path operator(extensions.<@) s.scope_path))
  );
$$;

comment on function authz.can(text, uuid, extensions.ltree) is 'authz.can(permission, district_id, geo_path): true when the signed-in user holds the permission for that district and the path lies within an assigned scope root (SECURITY_DESIGN §2.2). Used by every RLS policy.';

-- Navigation check for geography and district rows: a node is reachable when it lies within a scope
-- root OR is an ancestor of one (an APM sees their mandal, its villages and the district node above it).
-- p_geo_path = null means the district itself: any scope inside that district reaches it.
create function authz.can_reach(p_permission text, p_district_id uuid, p_geo_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1
      from authz.user_scopes s
     where s.user_id = (select auth.uid())
       and s.permission_code = p_permission
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
       and (s.district_id is null or s.district_id = p_district_id)
       and (s.scope_path is null
            or p_geo_path is null
            or p_geo_path operator(extensions.<@) s.scope_path
            or s.scope_path operator(extensions.<@) p_geo_path)
  );
$$;

comment on function authz.can_reach(text, uuid, extensions.ltree) is 'Like authz.can but also true for ancestors of the user''s scope roots. Used only for reading geography and district rows (drill-down needs the parents).';

-- True when the user holds the permission anywhere (any district, any scope).
create function authz.can_anywhere(p_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or exists (
    select 1
      from authz.user_scopes s
     where s.user_id = (select auth.uid())
       and s.permission_code = p_permission
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
  );
$$;

comment on function authz.can_anywhere(text) is 'True when the signed-in user holds the permission in any district or scope.';

-- True when the signed-in user holds at least one currently valid permission (an active staff member).
-- Used for platform catalogues (modules, permissions, role templates) that every staff member may read.
create function authz.is_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from authz.user_scopes s
     where s.user_id = (select auth.uid())
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
  );
$$;

comment on function authz.is_member() is 'True when the signed-in user has at least one currently valid scope. Platform catalogues are readable by members only.';

revoke all on schema authz from public;
grant usage on schema authz to anon, authenticated, service_role;
revoke execute on all functions in schema authz from public;
grant execute on function authz.has_full_control() to anon, authenticated, service_role;
grant execute on function authz.can(text, uuid, extensions.ltree) to anon, authenticated, service_role;
grant execute on function authz.can_reach(text, uuid, extensions.ltree) to anon, authenticated, service_role;
grant execute on function authz.can_anywhere(text) to anon, authenticated, service_role;
grant execute on function authz.is_member() to anon, authenticated, service_role;
