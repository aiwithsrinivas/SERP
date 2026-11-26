-- Module: portal · The portal's only data surface: SQL functions called as RPC (ADR-22; DATABASE_DESIGN §3.3).
-- Production calls them through supabase-js `.schema('portal').rpc(...)` with the user's session; the local
-- stand-in calls the same functions in PGlite with the same request.jwt.claims. Only the transport differs.
-- Rules: every function is SECURITY INVOKER (RLS decides every row) except
--   * portal.my_context()            SECURITY DEFINER, returns only the caller's own data (auth.uid());
--   * portal.invitation_preview(...) and portal.accept_invitation(...): SECURITY DEFINER, service_role only
--     (the server-only invitation job; SECURITY_DESIGN §2.4 "Service jobs").
-- The schema must be exposed through the API: supabase/config.toml [api].schemas includes "portal".

create schema if not exists portal;
comment on schema portal is 'Portal RPC surface (ADR-22): functions only, no tables. Exposed through the API; security invoker except my_context (own data) and the service-only invitation functions.';

revoke all on schema portal from public;
grant usage on schema portal to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- my_context(): who am I, what am I assigned, which districts and permissions count for this session.
-- ---------------------------------------------------------------------------------------------
create function portal.my_context()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select (select auth.uid()) as uid,
           coalesce((select auth.jwt() ->> 'aal'), 'aal1') as aal,
           (select authz.session_is_aal2()) as aal2
  ),
  prof as (
    select p.* from iam.profiles p, me where p.id = me.uid
  ),
  asg as (
    select a.id, a.district_id, a.scope_geo_unit_id, a.valid_from, a.valid_to,
           r.id as role_id, r.key as role_key, r.name_en as role_name_en, r.name_te as role_name_te,
           r.level as role_level, r.mfa_required, r.idle_timeout_minutes,
           d.code as district_code, d.name_en as district_name_en, d.name_te as district_name_te,
           g.level as scope_level, g.name_en as scope_name_en, g.name_te as scope_name_te,
           case
             when a.valid_from > current_date then 'future'
             when a.valid_to is not null and a.valid_to <= current_date then 'ended'
             when r.deleted_at is not null or r.record_status <> 'active' then 'ended'
             else 'active'
           end as state
      from iam.user_assignments a
      join iam.roles r on r.id = a.role_id
      left join core.districts d on d.id = a.district_id
      left join geo.geo_units g on g.id = a.scope_geo_unit_id
      join me on a.user_id = me.uid
     where a.deleted_at is null
  ),
  active as (
    select asg.* from asg
     where asg.state = 'active'
       and not exists (select 1 from prof where prof.status = 'suspended')
  ),
  scopes as (
    select s.permission_code, s.district_id, s.scope_path
      from authz.user_scopes s, me
     where s.user_id = me.uid
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
       and (not s.mfa_required or me.aal2)
  ),
  full_control as (
    select exists (select 1 from scopes
                    where permission_code = 'platform.full_control' and district_id is null and scope_path is null) as yes
  ),
  dists as (
    select d.id, d.code, d.name_en, d.name_te, d.status, d.default_locale,
           case when (select yes from full_control)
                then (select coalesce(jsonb_agg(p.code order by p.code), '[]'::jsonb) from iam.permissions p where p.deleted_at is null)
                else (select coalesce(jsonb_agg(distinct s.permission_code), '[]'::jsonb)
                        from scopes s where s.district_id is null or s.district_id = d.id)
           end as permissions
      from core.districts d
     where d.deleted_at is null
       and ((select yes from full_control)
            or exists (select 1 from scopes s where s.district_id is null or s.district_id = d.id))
  )
  select jsonb_build_object(
    'user', (select jsonb_build_object('id', p.id, 'email', p.email, 'full_name', p.full_name,
                                       'preferred_locale', p.preferred_locale, 'status', p.status) from prof p),
    'aal', (select aal from me),
    'has_active_assignment', exists (select 1 from active),
    'mfa_required', coalesce((select bool_or(mfa_required) from active), false),
    'idle_timeout_minutes', (select min(idle_timeout_minutes) from active),
    'preferences', jsonb_build_object(
      'sidebar_state', coalesce((select up.sidebar_state from iam.user_preferences up, me
                                  where up.user_id = me.uid and up.deleted_at is null), 'expanded')),
    'assignments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'state', x.state, 'role_id', x.role_id, 'role_key', x.role_key,
        'role_name_en', x.role_name_en, 'role_name_te', x.role_name_te, 'role_level', x.role_level,
        'mfa_required', x.mfa_required, 'district_id', x.district_id, 'district_code', x.district_code,
        'district_name_en', x.district_name_en, 'district_name_te', x.district_name_te,
        'scope_geo_unit_id', x.scope_geo_unit_id, 'scope_level', x.scope_level,
        'scope_name_en', x.scope_name_en, 'scope_name_te', x.scope_name_te,
        'valid_from', x.valid_from, 'valid_to', x.valid_to)
        order by x.state, x.role_level desc, x.district_name_en nulls first) from asg x), '[]'::jsonb),
    'districts', coalesce((select jsonb_agg(jsonb_build_object(
        'id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status,
        'default_locale', d.default_locale, 'permissions', d.permissions)
        order by (d.status in ('pilot', 'live')) desc, d.name_en) from dists d), '[]'::jsonb),
    'state_permissions', coalesce((select jsonb_agg(distinct s.permission_code) from scopes s where s.district_id is null), '[]'::jsonb)
  );
$$;

comment on function portal.my_context() is 'The signed-in user''s profile, assignments (active/ended/future), effective permissions per district for THIS session (aal2 rule, ADR-23), MFA requirement, idle timeout and preferences. Returns only the caller''s own data.';

-- ---------------------------------------------------------------------------------------------
-- Geography (security invoker: geo.geo_units RLS = authz.can_reach('geo.unit.read', ...)).
-- ---------------------------------------------------------------------------------------------
create function portal.district_geo(p_district_code text, p_parent_id uuid default null)
returns table (id uuid, level text, code text, lgd_code text, name_en text, name_te text, parent_id uuid, child_count bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  with dist as (
    select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null
  ),
  parent as (
    select g.id
      from geo.geo_units g
      join dist on g.district_id = dist.id
     where g.valid_to is null and g.deleted_at is null
       and ((p_parent_id is null and g.level = 'district') or g.id = p_parent_id)
  )
  select c.id, c.level, c.code, c.lgd_code, c.name_en, c.name_te, c.parent_id,
         (select count(*) from geo.geo_units k
           where k.parent_id = c.id and k.valid_to is null and k.deleted_at is null) as child_count
    from geo.geo_units c
    join parent on c.parent_id = parent.id
   where c.valid_to is null and c.deleted_at is null
   order by c.name_en, c.code;
$$;

comment on function portal.district_geo(text, uuid) is 'Children of a geography unit of a district (parent null = the district node, i.e. its mandals), with visible child counts. Security invoker: only units the caller can reach are returned.';

create function portal.geo_unit(p_district_code text, p_id uuid)
returns table (id uuid, level text, code text, lgd_code text, name_en text, name_te text, parent_id uuid)
language sql
stable
security invoker
set search_path = ''
as $$
  select g.id, g.level, g.code, g.lgd_code, g.name_en, g.name_te, g.parent_id
    from geo.geo_units g
    join core.districts d on d.id = g.district_id
   where d.code = p_district_code and g.id = p_id and g.deleted_at is null;
$$;

comment on function portal.geo_unit(text, uuid) is 'One geography unit of a district if the caller can reach it (security invoker); no row = not in scope.';

-- ---------------------------------------------------------------------------------------------
-- Staff & users (security invoker: user_assignments, profiles, roles, geo_units and invitations RLS).
-- ---------------------------------------------------------------------------------------------
create function portal.district_staff(p_district_code text)
returns table (assignment_id uuid, user_id uuid, full_name text, email text, profile_status text,
               role_name_en text, role_name_te text, role_level integer,
               scope_level text, scope_name_en text, scope_name_te text,
               valid_from date, valid_to date, state text)
language sql
stable
security invoker
set search_path = ''
as $$
  select a.id, a.user_id, p.full_name, p.email, p.status,
         r.name_en, r.name_te, r.level,
         g.level, g.name_en, g.name_te,
         a.valid_from, a.valid_to,
         case
           when a.valid_from > current_date then 'future'
           when a.valid_to is not null and a.valid_to <= current_date then 'ended'
           else 'active'
         end
    from iam.user_assignments a
    join core.districts d on d.id = a.district_id
    left join iam.profiles p on p.id = a.user_id
    left join iam.roles r on r.id = a.role_id
    left join geo.geo_units g on g.id = a.scope_geo_unit_id
   where d.code = p_district_code and a.deleted_at is null
   order by (a.valid_to is null or a.valid_to > current_date) desc, r.level desc nulls last, p.full_name nulls last;
$$;

comment on function portal.district_staff(text) is 'Role assignments of a district the caller may see (own + iam.assignment.read over the scope), with profile and role names where visible. Security invoker.';

create function portal.district_invitations(p_district_code text)
returns table (id uuid, email text, full_name text, role_name_en text, role_name_te text,
               scope_name_en text, scope_name_te text, status text, expires_at timestamptz, created_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select i.id, i.email, i.full_name, r.name_en, r.name_te, g.name_en, g.name_te,
         case when i.status = 'pending' and i.expires_at <= now() then 'expired' else i.status end,
         i.expires_at, i.created_at
    from iam.invitations i
    join core.districts d on d.id = i.district_id
    left join iam.roles r on r.id = i.role_id
    left join geo.geo_units g on g.id = i.geo_unit_id
   where d.code = p_district_code and i.deleted_at is null
   order by (i.status = 'pending') desc, i.created_at desc;
$$;

comment on function portal.district_invitations(text) is 'Invitations of a district the caller may see (iam.user.read or iam.user.invite over the scope). Pending invitations past expiry are reported as expired. Security invoker.';

create function portal.invite_roles(p_district_code text)
returns table (id uuid, key text, name_en text, name_te text, level integer, mfa_required boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.id, r.key, r.name_en, r.name_te, r.level, r.mfa_required
    from iam.roles r
    join core.districts d on d.code = p_district_code and d.deleted_at is null
   where (r.district_id is null or r.district_id = d.id)
     and r.deleted_at is null and r.record_status = 'active'
     and not exists (select 1 from iam.role_permissions rp
                      where rp.role_id = r.id and rp.deleted_at is null and rp.permission_code like 'platform.%')
     and authz.can_invite(d.id, null, r.id)
   order by r.level desc, r.name_en;
$$;

comment on function portal.invite_roles(text) is 'Roles the caller may put on a district-wide invitation in the district (authz.can_invite: iam.user.invite + delegated user.manage + grantable role; never platform roles). Security invoker.';

create function portal.create_invitation(p_district_code text, p_email text, p_full_name text, p_role_id uuid,
                                         p_scope_geo_unit_id uuid, p_token_hash text)
returns table (id uuid, expires_at timestamptz)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_district uuid;
  v_ttl      integer;
  v_email    text := lower(trim(p_email));
begin
  select d.id into v_district from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_district is null then
    raise exception using errcode = '42501', message = 'invitation: district not found in your scope';
  end if;
  v_ttl := (core.setting('iam.invitation.ttl_hours', v_district) #>> '{}')::integer;
  if v_ttl is null or v_ttl < 1 then
    raise exception using errcode = '22023', message = 'invitation: setting iam.invitation.ttl_hours is missing';
  end if;

  -- A lapsed pending invitation no longer blocks a new one for the same address.
  update iam.invitations i set status = 'expired'
   where i.district_id = v_district and i.email = v_email and i.status = 'pending' and i.expires_at <= now();

  return query
    insert into iam.invitations as i (district_id, geo_unit_id, email, full_name, role_id, token_hash, expires_at)
    values (v_district, p_scope_geo_unit_id, v_email, nullif(trim(p_full_name), ''), p_role_id, p_token_hash,
            now() + make_interval(hours => v_ttl))
    returning i.id, i.expires_at;
end;
$$;

comment on function portal.create_invitation(text, text, text, uuid, uuid, text) is 'Creates a pending invitation (security invoker: RLS requires authz.can_invite). Expiry = now + setting iam.invitation.ttl_hours. The caller supplies only the SHA-256 hash of the link token.';

create function portal.revoke_invitation(p_invitation_id uuid)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
begin
  update iam.invitations set status = 'revoked' where id = p_invitation_id and status = 'pending';
  return found;
end;
$$;

comment on function portal.revoke_invitation(uuid) is 'Revokes a pending invitation (security invoker: RLS requires authz.can_invite). Returns false when nothing was revoked.';

-- ---------------------------------------------------------------------------------------------
-- Own preferences (security invoker: own-row RLS).
-- ---------------------------------------------------------------------------------------------
create function portal.set_my_preferences(p_sidebar_state text)
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  insert into iam.user_preferences (user_id, sidebar_state)
  values ((select auth.uid()), p_sidebar_state)
  on conflict (user_id) do update set sidebar_state = excluded.sidebar_state, deleted_at = null;
$$;

comment on function portal.set_my_preferences(text) is 'Saves the caller''s sidebar state (expanded | rail). Security invoker; own row only.';

create function portal.set_my_locale(p_locale text)
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  update iam.profiles set preferred_locale = p_locale where id = (select auth.uid());
$$;

comment on function portal.set_my_locale(text) is 'Saves the caller''s interface language (te | en) on their profile. Security invoker; own row only.';

-- ---------------------------------------------------------------------------------------------
-- Server-only invitation job (service_role only).
-- ---------------------------------------------------------------------------------------------
create function portal.invitation_preview(p_token_hash text)
returns table (status text, email text, full_name text, district_code text, district_name_en text, district_name_te text,
               role_name_en text, role_name_te text, scope_name_en text, scope_name_te text, expires_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select case when i.status = 'pending' and i.expires_at <= now() then 'expired' else i.status end,
         i.email, i.full_name, d.code, d.name_en, d.name_te, r.name_en, r.name_te, g.name_en, g.name_te, i.expires_at
    from iam.invitations i
    join core.districts d on d.id = i.district_id
    join iam.roles r on r.id = i.role_id
    left join geo.geo_units g on g.id = i.geo_unit_id
   where i.token_hash = p_token_hash and i.deleted_at is null;
$$;

comment on function portal.invitation_preview(text) is 'Service-only: what an invitation link offers (district, role, scope, status). No row = unknown token.';

create function portal.accept_invitation(p_token_hash text, p_user_id uuid, p_full_name text default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_inv        iam.invitations%rowtype;
  v_user_email text;
  v_assignment uuid;
begin
  select * into v_inv from iam.invitations i
   where i.token_hash = p_token_hash and i.deleted_at is null
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'invitation: not found';
  end if;
  if v_inv.status <> 'pending' then
    raise exception using errcode = '22023', message = 'invitation: already ' || v_inv.status;
  end if;
  if v_inv.expires_at <= now() then
    update iam.invitations set status = 'expired' where id = v_inv.id;
    raise exception using errcode = '22023', message = 'invitation: expired';
  end if;

  select lower(u.email) into v_user_email from auth.users u where u.id = p_user_id;
  if v_user_email is null or v_user_email <> v_inv.email then
    raise exception using errcode = '22023', message = 'invitation: the account email does not match the invitation';
  end if;

  -- The inviter must still be allowed to invite into this scope (re-checked now; the inviter is not present,
  -- so the session aal rule does not apply here).
  if v_inv.invited_by is null or not exists (
       select 1 from authz.user_scopes s
        where s.user_id = v_inv.invited_by
          and (s.valid_from is null or s.valid_from <= current_date)
          and (s.valid_to is null or s.valid_to > current_date)
          and (
               (s.permission_code = 'platform.full_control' and s.district_id is null and s.scope_path is null)
            or (s.permission_code = 'iam.user.invite'
                and (s.district_id is null or s.district_id = v_inv.district_id)
                and (s.scope_path is null
                     or (v_inv.geo_path is not null and v_inv.geo_path operator(extensions.<@) s.scope_path)))
          )
     ) then
    raise exception using errcode = '42501', message = 'invitation: the inviter is no longer authorised to invite';
  end if;

  update iam.profiles
     set status = 'active',
         full_name = coalesce(nullif(trim(p_full_name), ''), v_inv.full_name, full_name)
   where id = p_user_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'invitation: profile not found for the new account';
  end if;

  insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id, valid_from, assigned_by)
  values (p_user_id, v_inv.role_id, v_inv.district_id, v_inv.geo_unit_id, current_date, v_inv.invited_by)
  returning id into v_assignment;

  update iam.invitations
     set status = 'accepted', accepted_at = now(), accepted_user_id = p_user_id
   where id = v_inv.id;

  return v_assignment;
end;
$$;

comment on function portal.accept_invitation(text, uuid, text) is 'Service-only: accepts a pending, unexpired invitation for the new account with the same email: activates the profile, creates the assignment (assigned_by = inviter, re-checked) and marks the invitation accepted. All or nothing.';

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke execute on all functions in schema portal from public;
grant execute on function portal.my_context(), portal.district_geo(text, uuid), portal.geo_unit(text, uuid),
  portal.district_staff(text), portal.district_invitations(text), portal.invite_roles(text),
  portal.create_invitation(text, text, text, uuid, uuid, text), portal.revoke_invitation(uuid),
  portal.set_my_preferences(text), portal.set_my_locale(text)
  to authenticated, service_role;
grant execute on function portal.invitation_preview(text), portal.accept_invitation(text, uuid, text) to service_role;
