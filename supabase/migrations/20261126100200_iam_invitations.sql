-- Module: identity · Invite-only accounts (SECURITY_DESIGN §3; DATABASE_DESIGN §3.3; ROLE_PERMISSION_MATRIX).
-- An invitation is district-owned and carries the intended role, district and geography scope. Only a SHA-256
-- hash of the link token is stored. Creating one needs iam.user.invite over the scope AND the delegated
-- capability user.manage AND a grantable role (lower level, own district, no platform.* bundle). Accepting it
-- (account + active profile + assignment) happens only through the server-only path portal.accept_invitation.

create table iam.invitations (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  email            text not null check (email = lower(email) and length(email) <= 254 and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  full_name        text check (full_name is null or length(full_name) between 1 and 200),
  role_id          uuid not null references iam.roles (id),
  token_hash       text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at       timestamptz not null,
  status           text not null default 'pending' check (status in ('pending', 'accepted', 'revoked', 'expired')),
  invited_by       uuid references auth.users (id) on delete set null,
  accepted_at      timestamptz,
  accepted_user_id uuid references auth.users (id) on delete set null,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'restricted',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint invitations_accepted_consistent check ((status = 'accepted') = (accepted_at is not null))
);

comment on table iam.invitations is 'Staff invitations (invite-only accounts, SECURITY_DESIGN §3): intended role, district and geography scope, an expiring link whose token is stored only as a SHA-256 hash. Accepted only through the server-only path portal.accept_invitation.';
comment on column iam.invitations.id is 'Invitation id.';
comment on column iam.invitations.district_id is 'District the invited user will work in (the assignment''s district).';
comment on column iam.invitations.geo_unit_id is 'Geography scope root of the future assignment (geo.geo_units.id) in the same district; null = whole district.';
comment on column iam.invitations.geo_path is 'Path of geo_unit_id (set by trigger); drives RLS. Null = district-level invitation.';
comment on column iam.invitations.email is 'Lower-case email the invitation was sent to; the account is created with this address (restricted).';
comment on column iam.invitations.full_name is 'Name entered by the inviter; the invitee may correct it when accepting (restricted).';
comment on column iam.invitations.role_id is 'Role the assignment will grant (iam.roles.id); must be grantable by the inviter.';
comment on column iam.invitations.token_hash is 'SHA-256 (hex) of the invitation link token. The token itself is never stored; authenticated users cannot read this column.';
comment on column iam.invitations.expires_at is 'When the link stops working (now + setting iam.invitation.ttl_hours at creation).';
comment on column iam.invitations.status is 'pending | accepted | revoked | expired. Users move pending to revoked or expired; accepted is set only by the acceptance path.';
comment on column iam.invitations.invited_by is 'auth.users id of the inviter (from the session).';
comment on column iam.invitations.accepted_at is 'When the invitation was accepted.';
comment on column iam.invitations.accepted_user_id is 'Account created on acceptance (auth.users.id).';
comment on column iam.invitations.record_status is 'active | inactive | merged | deleted.';
comment on column iam.invitations.trust_level is 'Trust level (ADR-08); invitations are reported data.';
comment on column iam.invitations.data_class is 'Data classification; restricted (contains an email address and name).';
comment on column iam.invitations.source_system is 'Origin of the row: portal.';
comment on column iam.invitations.source_record_id is 'Id in a source system, when imported.';
comment on column iam.invitations.import_batch_id is 'Data Exchange batch that loaded the row (FK added with the data-exchange module).';
comment on column iam.invitations.created_at is 'When the row was created.';
comment on column iam.invitations.created_by is 'auth.users id that created the row; null for system processes.';
comment on column iam.invitations.updated_at is 'When the row was last changed.';
comment on column iam.invitations.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column iam.invitations.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.invitations.deleted_at is 'Soft-delete time.';

create index invitations_district_idx on iam.invitations (district_id);
create index invitations_geo_path_gist on iam.invitations using gist (geo_path);
create index invitations_role_idx on iam.invitations (role_id);
create unique index invitations_source_idx on iam.invitations (source_system, source_record_id)
  where source_record_id is not null;
create unique index invitations_one_pending_idx on iam.invitations (district_id, email)
  where status = 'pending' and deleted_at is null;

-- Guard: normalised email, inviter from the session, fixed identity of an invitation, allowed status moves,
-- district roles only in their own district, never a role bundling platform.* permissions.
create function iam.tg_invitations_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid           uuid := auth.uid();
  v_role_district uuid;
begin
  if tg_op = 'INSERT' then
    new.email := lower(trim(new.email));
    if v_uid is not null then
      new.invited_by := v_uid;
      if new.status <> 'pending' or new.accepted_at is not null or new.accepted_user_id is not null then
        raise exception using errcode = '42501', message = 'invitation: a new invitation starts as pending';
      end if;
    end if;
    if new.expires_at <= now() then
      raise exception using errcode = '22023', message = 'invitation: the expiry must be in the future';
    end if;
  else
    if (new.token_hash, new.email, new.district_id, new.role_id, new.geo_unit_id, new.invited_by)
       is distinct from (old.token_hash, old.email, old.district_id, old.role_id, old.geo_unit_id, old.invited_by) then
      raise exception using errcode = '42501',
        message = 'invitation: token, email, district, role, scope and inviter are fixed; revoke it and invite again';
    end if;
    if v_uid is not null then
      if new.status is distinct from old.status
         and not (old.status = 'pending' and new.status in ('revoked', 'expired')) then
        raise exception using errcode = '42501', message = 'invitation: only a pending invitation can be revoked or expired';
      end if;
      if (new.accepted_at, new.accepted_user_id, new.expires_at)
         is distinct from (old.accepted_at, old.accepted_user_id, old.expires_at) then
        raise exception using errcode = '42501', message = 'invitation: acceptance and expiry are set by the system';
      end if;
    end if;
  end if;

  select r.district_id into v_role_district from iam.roles r where r.id = new.role_id;
  if v_role_district is not null and v_role_district is distinct from new.district_id then
    raise exception using errcode = '23514', message = 'invitation: a district role can only be used in its own district';
  end if;
  if exists (select 1 from iam.role_permissions rp
              where rp.role_id = new.role_id and rp.deleted_at is null and rp.permission_code like 'platform.%') then
    raise exception using errcode = '42501', message = 'invitation: platform roles are not granted by invitation';
  end if;
  return new;
end;
$$;

comment on function iam.tg_invitations_guard() is 'BEFORE INSERT/UPDATE on iam.invitations: lower-case email, inviter from the session, fixed token/email/district/role/scope/inviter, pending -> revoked/expired only for users, same-district roles, no platform roles.';
revoke execute on function iam.tg_invitations_guard() from public;

create trigger invitations_05_guard before insert or update on iam.invitations
  for each row execute function iam.tg_invitations_guard();
create trigger invitations_10_geo_path before insert or update on iam.invitations
  for each row execute function geo.tg_set_geo_path();
create trigger invitations_20_housekeeping before insert or update on iam.invitations
  for each row execute function core.tg_row_housekeeping();
create trigger invitations_90_audit after insert or update or delete on iam.invitations
  for each row execute function audit.tg_row_change('id', 'district_id', 'token_hash');

-- Invite rule: permission over the scope AND delegation AND a grantable role (ADR-21 grant rules).
create function authz.can_invite(p_district_id uuid, p_geo_path extensions.ltree, p_role_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.can('iam.user.invite', p_district_id, p_geo_path)
     and authz.delegated('user.manage', p_district_id)
     and authz.can_grant_role(p_role_id, p_district_id);
$$;

comment on function authz.can_invite(uuid, extensions.ltree, uuid) is 'True when the signed-in user may invite into this district/scope with this role: iam.user.invite over the scope, delegated user.manage, and a role they may grant (lower level, own district, no platform.*).';
revoke execute on function authz.can_invite(uuid, extensions.ltree, uuid) from public;
grant execute on function authz.can_invite(uuid, extensions.ltree, uuid) to authenticated, service_role;

alter table iam.invitations enable row level security;

create policy invitations_select on iam.invitations for select to authenticated
  using (authz.can('iam.user.read', district_id, geo_path) or authz.can('iam.user.invite', district_id, geo_path));
create policy invitations_insert on iam.invitations for insert to authenticated
  with check (authz.can_invite(district_id, geo_path, role_id));
create policy invitations_update on iam.invitations for update to authenticated
  using (authz.can_invite(district_id, geo_path, role_id))
  with check (authz.can_invite(district_id, geo_path, role_id));

-- Column grants: the token hash is never readable through the API.
grant select (id, district_id, geo_unit_id, geo_path, email, full_name, role_id, expires_at, status, invited_by,
              accepted_at, accepted_user_id, record_status, trust_level, data_class, source_system, source_record_id,
              import_batch_id, created_at, created_by, updated_at, updated_by, row_version, deleted_at)
  on iam.invitations to authenticated;
grant insert, update on iam.invitations to authenticated;
grant all on iam.invitations to service_role;
