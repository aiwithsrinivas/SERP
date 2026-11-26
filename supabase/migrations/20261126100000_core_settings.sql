-- Module: core · Settings and thresholds (DATABASE_DESIGN §7.1, §3.3).
-- Simple values that change behaviour without code (CLAUDE.md principle 4). A platform table with an optional
-- district: district_id null = platform default, a value = that district's override. No geo_path.
-- Writes: Super Admin only in this slice; per-key write permissions arrive with the settings registry in the
-- module manifests (DATABASE_DESIGN §7.1 "Who can write").

create table core.settings (
  id          uuid primary key default gen_random_uuid(),
  key         text not null check (key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  district_id uuid references core.districts (id),
  value       jsonb not null,
  description text,
  created_at  timestamptz not null default now(),
  created_by  uuid references auth.users (id) on delete set null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id) on delete set null,
  row_version integer not null default 1,
  deleted_at  timestamptz,
  constraint settings_key_district_uniq unique nulls not distinct (key, district_id)
);

comment on table core.settings is 'Settings and thresholds (DATABASE_DESIGN §7.1): one platform default per key (district_id null) and optional district overrides. Read the effective value with core.setting(key, district_id).';
comment on column core.settings.id is 'Row id.';
comment on column core.settings.key is 'Dotted setting name owned by a module manifest, e.g. iam.invitation.ttl_hours.';
comment on column core.settings.district_id is 'null = platform default; a value = that district''s override (wins over the default).';
comment on column core.settings.value is 'Setting value (jsonb), validated against the key''s schema declared by its module.';
comment on column core.settings.description is 'What the setting controls and its allowed values (English).';
comment on column core.settings.created_at is 'When the row was created.';
comment on column core.settings.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.settings.updated_at is 'When the row was last changed.';
comment on column core.settings.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.settings.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.settings.deleted_at is 'Soft-delete time; a deleted district row falls back to the platform default.';

create index settings_district_idx on core.settings (district_id);

create trigger settings_10_housekeeping before insert or update on core.settings
  for each row execute function core.tg_row_housekeeping();
create trigger settings_90_audit after insert or update or delete on core.settings
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- Read rule: platform defaults for every member; district overrides only inside a reachable district.
create function authz.can_read_setting(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when p_district_id is null then authz.is_member()
           else authz.can_reach('core.district.read', p_district_id, null)
         end;
$$;

comment on function authz.can_read_setting(uuid) is 'Read rule for core.settings: platform rows for members, district rows within a reachable district.';

-- Write rule: the Super Admin. Per-key permissions (e.g. field.sync.configure) are added with the registry.
create function authz.can_write_setting(p_key text, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control();
$$;

comment on function authz.can_write_setting(text, uuid) is 'Write rule for core.settings: Super Admin only until per-key permissions are declared by module manifests (DATABASE_DESIGN §7.1).';

-- Effective value: the district row when present, otherwise the platform default. Settings carry no personal
-- data, so the function is callable by signed-in users and service jobs (not anon).
create function core.setting(p_key text, p_district_id uuid default null)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select s.value from core.settings s
      where s.key = p_key and s.district_id = p_district_id and p_district_id is not null and s.deleted_at is null),
    (select s.value from core.settings s
      where s.key = p_key and s.district_id is null and s.deleted_at is null)
  );
$$;

comment on function core.setting(text, uuid) is 'Effective value of a setting for a district: the district override if present, else the platform default (DATABASE_DESIGN §7.1).';

revoke execute on function authz.can_read_setting(uuid), authz.can_write_setting(text, uuid), core.setting(text, uuid) from public;
grant execute on function authz.can_read_setting(uuid), authz.can_write_setting(text, uuid) to authenticated, service_role;
grant execute on function core.setting(text, uuid) to authenticated, service_role;

alter table core.settings enable row level security;

create policy settings_select on core.settings for select to authenticated
  using (authz.can_read_setting(district_id));
create policy settings_insert on core.settings for insert to authenticated
  with check (authz.can_write_setting(key, district_id));
create policy settings_update on core.settings for update to authenticated
  using (authz.can_write_setting(key, district_id))
  with check (authz.can_write_setting(key, district_id));

grant select, insert, update on core.settings to authenticated;
grant all on core.settings to service_role;
