-- Module: identity · Admin "Add user": temporary passwords and the forced password change (DATABASE_DESIGN §3.4;
-- SECURITY_DESIGN §3; ROLE_PERMISSION_MATRIX §1.3; OPEN_DECISIONS #190–#199).
-- Expand only: three nullable/defaulted columns on iam.profiles, a stricter profile guard, scope derivation that
-- withholds every permission while a temporary password is still in use, and one helper shared by the add-user
-- completion. No column is dropped, renamed or narrowed.

-- ---------------------------------------------------------------------------------------------
-- iam.profiles: forced change, when the temporary password was issued, office phone
-- ---------------------------------------------------------------------------------------------
alter table iam.profiles
  add column must_change_password  boolean not null default false,
  add column temporary_password_at timestamptz,
  add column office_phone          text check (office_phone is null or office_phone ~ '^\+?[0-9][0-9 ()-]{5,19}$');

comment on column iam.profiles.must_change_password is 'True while the account signs in with a temporary password issued by an administrator (Add user, Reset password). The user holds no permission (authz.user_scopes is empty) and the portal shows only the change-password screen until the user sets their own password. Set only by an authorised administrator; cleared only by the server-only password-change job (portal.password_changed).';
comment on column iam.profiles.temporary_password_at is 'When an administrator last issued a temporary password (the password itself is never stored here; Supabase Auth keeps only its hash). Null once the user has set their own password.';
comment on column iam.profiles.office_phone is 'Office phone entered by the administrator who added the user (optional, restricted). Digits, spaces, brackets and hyphens, optional leading +; 6–20 characters.';

-- ---------------------------------------------------------------------------------------------
-- Guard: status and email (as before) and now the temporary-password columns.
-- ---------------------------------------------------------------------------------------------
create or replace function iam.tg_profiles_guard()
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

  if (new.must_change_password, new.temporary_password_at) is distinct from (old.must_change_password, old.temporary_password_at)
     and auth.uid() is not null
  then
    if new.id = auth.uid() or not authz.can_update_profile(new.id) then
      raise exception using errcode = '42501', message = 'profile: only an authorised administrator issues a temporary password, never for their own account';
    end if;
    if not new.must_change_password then
      raise exception using errcode = '42501', message = 'profile: the forced password change ends only when the user sets a new password';
    end if;
  end if;
  return new;
end;
$$;

comment on function iam.tg_profiles_guard() is 'BEFORE UPDATE on iam.profiles: only authorised administrators change status or email, or issue a temporary password (never for themselves); the forced password change is cleared only by the server-only password-change job (no session user).';

-- ---------------------------------------------------------------------------------------------
-- Scope derivation: a suspended user (as before) and a user on a temporary password hold no scopes.
-- ---------------------------------------------------------------------------------------------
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
     and not exists (select 1 from iam.profiles pr
                      where pr.id = a.user_id and (pr.status = 'suspended' or pr.must_change_password));
end;
$$;

comment on function authz.refresh_user_scopes(uuid) is 'Rebuilds authz.user_scopes for one user from assignments, roles, role bundles and permissions (with the role''s mfa_required flag). A suspended user, or a user who must still replace a temporary password, gets no scopes. Called by triggers only.';
revoke execute on function authz.refresh_user_scopes(uuid) from public;

create trigger profiles_81_scopes_password after update of must_change_password on iam.profiles
  for each row execute function authz.tg_refresh_scopes();

-- ---------------------------------------------------------------------------------------------
-- Inviter re-check shared by the add-user completion (the same rule portal.accept_invitation applies inline).
-- ---------------------------------------------------------------------------------------------
create function authz.inviter_may_invite(p_inviter uuid, p_district_id uuid, p_geo_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_inviter is not null and exists (
    select 1 from authz.user_scopes s
     where s.user_id = p_inviter
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
       and (
            (s.permission_code = 'platform.full_control' and s.district_id is null and s.scope_path is null)
         or (s.permission_code = 'iam.user.invite'
             and (s.district_id is null or s.district_id = p_district_id)
             and (s.scope_path is null
                  or (p_geo_path is not null and p_geo_path operator(extensions.<@) s.scope_path)))
       )
  );
$$;

comment on function authz.inviter_may_invite(uuid, uuid, extensions.ltree) is 'True when the given user (not the session) still holds iam.user.invite over the district and scope, or full control. Used by service-only completion steps where the administrator is not the session user.';
revoke execute on function authz.inviter_may_invite(uuid, uuid, extensions.ltree) from public;
grant execute on function authz.inviter_may_invite(uuid, uuid, extensions.ltree) to service_role;
