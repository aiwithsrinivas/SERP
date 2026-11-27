-- Module: portal · Admin "Add user", password reset and deactivation (DATABASE_DESIGN §3.4; ADR-22; SECURITY_DESIGN §3).
-- The database decides every step:
--   * add_user_begin (security invoker, the administrator's session): records the request as an iam.invitations row
--     (source_system 'portal_add_user'), so the invitation RLS decides: iam.user.invite over the scope + delegated
--     user.manage + a grantable role (authz.can_invite). It returns the request id; no link token exists.
--   * the server-only job (secret key) then creates the Supabase Auth account with a temporary password and calls
--     add_user_complete (security definer, service_role only): activates the profile, flags the forced password
--     change, creates the assignment, re-checks the administrator, audits. On any failure the job deletes the Auth
--     account again and the request is withdrawn (no half-created account).
--   * reset_user_password / set_user_status (security invoker): authz.can_update_profile (iam.user.update in scope +
--     delegated user.manage + higher level than the user), never for one's own account; audited.
--   * password_changed (security definer, service_role only): clears the flag after the user set a new password.
-- No password value ever reaches the database through these functions.

-- ---------------------------------------------------------------------------------------------
-- my_context(): unchanged except user.must_change_password.
-- ---------------------------------------------------------------------------------------------
create or replace function portal.my_context()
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
                                       'preferred_locale', p.preferred_locale, 'status', p.status,
                                       'must_change_password', p.must_change_password) from prof p),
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

comment on function portal.my_context() is 'The signed-in user''s profile (with must_change_password), assignments (active/ended/future), effective permissions per district for THIS session (aal2 rule, ADR-23; none while a temporary password is in use), MFA requirement, idle timeout and preferences. Returns only the caller''s own data.';

-- ---------------------------------------------------------------------------------------------
-- district_invitations(): add-user requests are accounts, not invitations; they are not listed here.
-- ---------------------------------------------------------------------------------------------
create or replace function portal.district_invitations(p_district_code text)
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
     and i.source_system is distinct from 'portal_add_user'
   order by (i.status = 'pending') desc, i.created_at desc;
$$;

comment on function portal.district_invitations(text) is 'Invitation links of a district the caller may see (iam.user.read or iam.user.invite over the scope); add-user requests (source_system portal_add_user) are not listed. Pending invitations past expiry are reported as expired. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- add_user_begin(): the administrator's request, decided by the invitation RLS.
-- ---------------------------------------------------------------------------------------------
create function portal.add_user_begin(p_district_code text, p_email text, p_full_name text, p_role_id uuid,
                                      p_scope_geo_unit_id uuid)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_ttl      integer;
  v_email    text := lower(trim(p_email));
  v_id       uuid;
begin
  select d.id into v_district from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_district is null then
    raise exception using errcode = '42501', message = 'add user: district not found in your scope';
  end if;
  if nullif(trim(p_full_name), '') is null then
    raise exception using errcode = '22023', message = 'add user: the full name is required';
  end if;
  v_ttl := (core.setting('iam.invitation.ttl_hours', v_district) #>> '{}')::integer;
  if v_ttl is null or v_ttl < 1 then
    raise exception using errcode = '22023', message = 'add user: setting iam.invitation.ttl_hours is missing';
  end if;

  -- Adding the person directly replaces a pending invitation link for the same address (RLS: only where the
  -- administrator may revoke it; otherwise the unique index below refuses the request).
  update iam.invitations i set status = case when i.expires_at <= now() then 'expired' else 'revoked' end
   where i.district_id = v_district and i.email = v_email and i.status = 'pending';

  -- The token hash column is required and unique; no link is ever sent for this row, so it is a random value.
  insert into iam.invitations as i (district_id, geo_unit_id, email, full_name, role_id, token_hash, expires_at, source_system)
  values (v_district, p_scope_geo_unit_id, v_email, trim(p_full_name), p_role_id,
          encode(sha256(convert_to(gen_random_uuid()::text || clock_timestamp()::text || gen_random_uuid()::text, 'UTF8')), 'hex'),
          now() + make_interval(hours => v_ttl), 'portal_add_user')
  returning i.id into v_id;
  return v_id;
end;
$$;

comment on function portal.add_user_begin(text, text, text, uuid, uuid) is 'Records an administrator''s Add user request as an iam.invitations row (source_system portal_add_user). Security invoker: the invitation RLS requires authz.can_invite (iam.user.invite over the scope, delegated user.manage, a grantable role). Replaces a pending invitation link for the same email. Returns the request id for the server-only completion.';

-- ---------------------------------------------------------------------------------------------
-- add_user_complete(): server-only completion after the Auth account exists.
-- ---------------------------------------------------------------------------------------------
create function portal.add_user_complete(p_request_id uuid, p_user_id uuid, p_full_name text, p_office_phone text)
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
   where i.id = p_request_id and i.source_system = 'portal_add_user' and i.deleted_at is null
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'add user: request not found';
  end if;
  if v_inv.status <> 'pending' then
    raise exception using errcode = '22023', message = 'add user: request already ' || v_inv.status;
  end if;
  if v_inv.expires_at <= now() then
    raise exception using errcode = '22023', message = 'add user: request expired';
  end if;

  select lower(u.email) into v_user_email from auth.users u where u.id = p_user_id;
  if v_user_email is null or v_user_email <> v_inv.email then
    raise exception using errcode = '22023', message = 'add user: the account email does not match the request';
  end if;

  if not authz.inviter_may_invite(v_inv.invited_by, v_inv.district_id, v_inv.geo_path) then
    raise exception using errcode = '42501', message = 'add user: the administrator is no longer authorised to add users here';
  end if;

  -- The flag first: the assignment below then derives no scopes until the user sets their own password.
  update iam.profiles
     set status = 'active',
         full_name = coalesce(nullif(trim(p_full_name), ''), v_inv.full_name, full_name),
         office_phone = nullif(trim(p_office_phone), ''),
         must_change_password = true,
         temporary_password_at = now()
   where id = p_user_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'add user: profile not found for the new account';
  end if;

  insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id, valid_from, assigned_by)
  values (p_user_id, v_inv.role_id, v_inv.district_id, v_inv.geo_unit_id, current_date, v_inv.invited_by)
  returning id into v_assignment;

  update iam.invitations
     set status = 'accepted', accepted_at = now(), accepted_user_id = p_user_id
   where id = v_inv.id;

  -- App-level event with the administrator as actor (the session here is the server job). No password value.
  insert into audit.events (actor_user_id, actor_role_keys, district_id, action, entity_type, entity_id, after)
  values (v_inv.invited_by, iam.role_keys_of(v_inv.invited_by), v_inv.district_id, 'user_create', 'iam.profiles', p_user_id::text,
          jsonb_build_object('request_id', v_inv.id, 'assignment_id', v_assignment, 'role_id', v_inv.role_id,
                             'scope_geo_unit_id', v_inv.geo_unit_id, 'temporary_password', true));
  return v_assignment;
end;
$$;

comment on function portal.add_user_complete(uuid, uuid, text, text) is 'Service-only: completes a pending Add user request for the new Auth account with the same email: activates the profile with the forced password change, sets the office phone, creates the assignment, marks the request accepted, re-checks the administrator and writes audit event user_create. All or nothing.';

-- ---------------------------------------------------------------------------------------------
-- reset_user_password(): issue a temporary password (the server-only job sets it in Supabase Auth).
-- ---------------------------------------------------------------------------------------------
create function portal.reset_user_password(p_district_code text, p_user_id uuid)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_status   text;
begin
  select d.id into v_district from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_district is null or not exists (
       select 1 from iam.user_assignments a where a.user_id = p_user_id and a.district_id = v_district and a.deleted_at is null) then
    raise exception using errcode = '42501', message = 'reset password: user not found in your scope';
  end if;
  if p_user_id = (select auth.uid()) or not authz.can_update_profile(p_user_id) then
    raise exception using errcode = '42501', message = 'reset password: not allowed for this user';
  end if;
  select p.status into v_status from iam.profiles p where p.id = p_user_id;
  if v_status is distinct from 'active' then
    raise exception using errcode = '22023', message = 'reset password: only an active account can get a temporary password';
  end if;

  update iam.profiles set must_change_password = true, temporary_password_at = now() where id = p_user_id;
  perform audit.log_event('password_reset', 'iam.profiles', p_user_id::text, v_district,
                          jsonb_build_object('temporary_password', true));
  return true;
end;
$$;

comment on function portal.reset_user_password(text, uuid) is 'Flags an active user of the district for a forced password change before the server-only job sets a new temporary password. Security invoker: authz.can_update_profile (iam.user.update in scope + delegated user.manage + higher level), never for oneself. Audit event password_reset (no password value).';

-- ---------------------------------------------------------------------------------------------
-- set_user_status(): deactivate (suspended) or reactivate (active).
-- ---------------------------------------------------------------------------------------------
create function portal.set_user_status(p_district_code text, p_user_id uuid, p_status text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_old      text;
begin
  if p_status not in ('active', 'suspended') then
    raise exception using errcode = '22023', message = 'user status: active or suspended';
  end if;
  select d.id into v_district from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_district is null or not exists (
       select 1 from iam.user_assignments a where a.user_id = p_user_id and a.district_id = v_district and a.deleted_at is null) then
    raise exception using errcode = '42501', message = 'user status: user not found in your scope';
  end if;
  if p_user_id = (select auth.uid()) or not authz.can_update_profile(p_user_id) then
    raise exception using errcode = '42501', message = 'user status: not allowed for this user';
  end if;
  select p.status into v_old from iam.profiles p where p.id = p_user_id;
  if v_old not in ('active', 'suspended') then
    raise exception using errcode = '22023', message = 'user status: the account has not been set up yet';
  end if;
  if v_old = p_status then
    return false;
  end if;

  update iam.profiles set status = p_status where id = p_user_id;
  perform audit.log_event(case when p_status = 'suspended' then 'user_deactivate' else 'user_reactivate' end,
                          'iam.profiles', p_user_id::text, v_district, jsonb_build_object('from', v_old, 'to', p_status));
  return true;
end;
$$;

comment on function portal.set_user_status(text, uuid, text) is 'Deactivates (suspended: no scopes, no access) or reactivates a user of the district. Security invoker: authz.can_update_profile, never for oneself. Audit events user_deactivate / user_reactivate. Returns false when the status was already the requested one.';

-- ---------------------------------------------------------------------------------------------
-- Reads for the screens (security invoker).
-- ---------------------------------------------------------------------------------------------
create function portal.district_user(p_district_code text, p_user_id uuid)
returns table (user_id uuid, full_name text, email text, office_phone text, status text, must_change_password boolean,
               temporary_password_at timestamptz, can_manage boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.full_name, p.email, p.office_phone, p.status, p.must_change_password, p.temporary_password_at,
         (p.id <> (select auth.uid()) and authz.can_update_profile(p.id))
    from iam.profiles p
   where p.id = p_user_id and p.deleted_at is null
     and exists (select 1 from iam.user_assignments a join core.districts d on d.id = a.district_id
                  where a.user_id = p.id and d.code = p_district_code and a.deleted_at is null);
$$;

comment on function portal.district_user(text, uuid) is 'One user with an assignment in the district, if the caller may read the profile (RLS), with can_manage = authz.can_update_profile and not the caller. Security invoker.';

create function portal.district_user_controls(p_district_code text)
returns table (user_id uuid, can_manage boolean, must_change_password boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select distinct a.user_id,
         (a.user_id <> (select auth.uid()) and authz.can_update_profile(a.user_id)),
         coalesce(p.must_change_password, false)
    from iam.user_assignments a
    join core.districts d on d.id = a.district_id
    left join iam.profiles p on p.id = a.user_id
   where d.code = p_district_code and a.deleted_at is null;
$$;

comment on function portal.district_user_controls(text) is 'For each visible user with an assignment in the district: whether the caller may manage the account (authz.can_update_profile, not oneself) and whether a temporary password is still in use (visible profiles only). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- password_changed(): server-only, after the user set their own password.
-- ---------------------------------------------------------------------------------------------
create function portal.password_changed(p_user_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_district uuid;
begin
  update iam.profiles set must_change_password = false, temporary_password_at = null
   where id = p_user_id and must_change_password;
  if not found then
    return false;
  end if;
  select a.district_id into v_district from iam.user_assignments a
   where a.user_id = p_user_id and a.deleted_at is null order by a.created_at desc limit 1;
  insert into audit.events (actor_user_id, actor_role_keys, district_id, action, entity_type, entity_id, after)
  values (p_user_id, iam.role_keys_of(p_user_id), v_district, 'password_change', 'iam.profiles', p_user_id::text,
          jsonb_build_object('temporary_password_replaced', true));
  return true;
end;
$$;

comment on function portal.password_changed(uuid) is 'Service-only: ends the forced password change once the user has set their own password (scopes are derived again). Audit event password_change (no password value). Returns false when no change was pending.';

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke execute on function portal.add_user_begin(text, text, text, uuid, uuid), portal.add_user_complete(uuid, uuid, text, text),
  portal.reset_user_password(text, uuid), portal.set_user_status(text, uuid, text), portal.district_user(text, uuid),
  portal.district_user_controls(text), portal.password_changed(uuid) from public;
grant execute on function portal.add_user_begin(text, text, text, uuid, uuid), portal.reset_user_password(text, uuid),
  portal.set_user_status(text, uuid, text), portal.district_user(text, uuid), portal.district_user_controls(text)
  to authenticated, service_role;
grant execute on function portal.add_user_complete(uuid, uuid, text, text), portal.password_changed(uuid) to service_role;
