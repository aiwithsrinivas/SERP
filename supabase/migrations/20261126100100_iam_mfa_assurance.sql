-- Module: identity (authz) · Two-step verification and idle timeout as role configuration; MFA enforced in the
-- database (SECURITY_DESIGN §3; DATABASE_DESIGN §3.3; ADR-23).
--   * iam.roles.mfa_required / idle_timeout_minutes are data (seeded per template), never a role-name check.
--   * A scope derived from a role with mfa_required counts in authz.can / can_reach / can_anywhere /
--     has_full_control / is_member ONLY when the request JWT carries aal = 'aal2' (Supabase Auth sets aal1 after
--     a password sign-in and aal2 after a verified TOTP challenge).
-- Expand-only: two columns with defaults, one derived column; functions are replaced with the same signatures.

alter table iam.roles
  add column mfa_required boolean not null default false,
  add column idle_timeout_minutes integer not null default 120
    check (idle_timeout_minutes between 5 and 1440);

comment on column iam.roles.mfa_required is 'Holders must complete two-step verification (TOTP, JWT aal2) before the role''s permissions apply. Configuration, never checked by role name (SECURITY_DESIGN §3).';
comment on column iam.roles.idle_timeout_minutes is 'Portal idle timeout for holders of this role, in minutes (5–1440). A user''s effective timeout is the lowest among their active assignments.';

alter table authz.user_scopes
  add column mfa_required boolean not null default false;

comment on column authz.user_scopes.mfa_required is 'Copied from iam.roles.mfa_required: the scope counts only for sessions with aal = aal2.';

-- True when the request was authenticated with two-step verification (Supabase Auth JWT claim aal = aal2).
create function authz.session_is_aal2()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2';
$$;

comment on function authz.session_is_aal2() is 'True when the request JWT has aal = aal2 (password + verified TOTP). Scopes of roles with mfa_required count only then (ADR-23).';

revoke execute on function authz.session_is_aal2() from public;
grant execute on function authz.session_is_aal2() to anon, authenticated, service_role;

-- Scope derivation now carries the role's mfa_required flag.
create or replace function authz.refresh_user_scopes(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from authz.user_scopes where user_id = p_user_id;

  insert into authz.user_scopes (assignment_id, permission_code, user_id, district_id, scope_path, valid_from, valid_to, mfa_required)
  select distinct a.id, rp.permission_code, a.user_id, a.district_id, g.path, a.valid_from, a.valid_to, r.mfa_required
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

create or replace function authz.has_full_control()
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
       and (not s.mfa_required or (select authz.session_is_aal2()))
  );
$$;

create or replace function authz.can(p_permission text, p_district_id uuid, p_geo_path extensions.ltree)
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
       and (not s.mfa_required or (select authz.session_is_aal2()))
       and (s.district_id is null or s.district_id = p_district_id)
       and (s.scope_path is null
            or (p_geo_path is not null and p_geo_path operator(extensions.<@) s.scope_path))
  );
$$;

create or replace function authz.can_reach(p_permission text, p_district_id uuid, p_geo_path extensions.ltree)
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
       and (not s.mfa_required or (select authz.session_is_aal2()))
       and (s.district_id is null or s.district_id = p_district_id)
       and (s.scope_path is null
            or p_geo_path is null
            or p_geo_path operator(extensions.<@) s.scope_path
            or s.scope_path operator(extensions.<@) p_geo_path)
  );
$$;

create or replace function authz.can_anywhere(p_permission text)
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
       and (not s.mfa_required or (select authz.session_is_aal2()))
  );
$$;

create or replace function authz.is_member()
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
       and (not s.mfa_required or (select authz.session_is_aal2()))
  );
$$;

comment on function authz.has_full_control() is 'True when the signed-in user holds platform.full_control at state level (Platform Super Admin; CLAUDE.md principle 9) and, the role requiring it, the session is aal2.';
comment on function authz.can(text, uuid, extensions.ltree) is 'authz.can(permission, district_id, geo_path): true when the signed-in user holds the permission for that district and the path lies within an assigned scope root (SECURITY_DESIGN §2.2). Scopes of MFA-required roles count only for aal2 sessions (ADR-23). Used by every RLS policy.';
comment on function authz.can_reach(text, uuid, extensions.ltree) is 'Like authz.can but also true for ancestors of the user''s scope roots. Used only for reading geography and district rows. Same aal2 rule as authz.can.';
comment on function authz.can_anywhere(text) is 'True when the signed-in user holds the permission in any district or scope (aal2 rule as authz.can).';
comment on function authz.is_member() is 'True when the signed-in user has at least one currently valid scope that counts for this session (aal2 rule as authz.can). Platform catalogues are readable by members only.';

-- Server-only paths (invitation acceptance) run without a session user and record who granted the role.
-- With a session user, assigned_by always comes from the session as before; without one, a provided value is kept.
create or replace function iam.tg_user_assignments_validate()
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
    if auth.uid() is not null then
      new.assigned_by := auth.uid();
    end if;
  else
    new.assigned_by := old.assigned_by;
  end if;
  return new;
end;
$$;

comment on function iam.tg_user_assignments_validate() is 'BEFORE INSERT/UPDATE on iam.user_assignments: same-district role and geography scope, known module keys; assigned_by from the session (a system process without a session, such as invitation acceptance, supplies it).';

-- Re-derive every existing user's scopes so the new column is filled.
do $$
declare
  v_user uuid;
begin
  for v_user in select distinct a.user_id from iam.user_assignments a loop
    perform authz.refresh_user_scopes(v_user);
  end loop;
end $$;
