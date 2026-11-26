-- Module: core · Modules enabled per district (ARCHITECTURE §5.2, PLATFORM_CONTROL_INTEGRATIONS_AI §1.2).
-- Enabling is a delegated capability (module.enable): permission core.module.enable AND a delegation row.

create table core.district_modules (
  id          uuid primary key default gen_random_uuid(),
  district_id uuid not null references core.districts (id),
  module_key  text not null references core.modules (key),
  status      text not null default 'enabled' check (status in ('enabled', 'disabled', 'archived')),
  settings    jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  created_at  timestamptz not null default now(),
  created_by  uuid references auth.users (id) on delete set null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id) on delete set null,
  row_version integer not null default 1,
  deleted_at  timestamptz,
  constraint district_modules_uniq unique (district_id, module_key)
);

comment on table core.district_modules is 'Module lifecycle per district: enabled | disabled (hidden, data kept) | archived (read-only). Core modules are always on and need no row.';
comment on column core.district_modules.id is 'Row id.';
comment on column core.district_modules.district_id is 'District (core.districts.id).';
comment on column core.district_modules.module_key is 'Module (core.modules.key).';
comment on column core.district_modules.status is 'enabled | disabled | archived.';
comment on column core.district_modules.settings is 'Module-specific district options declared by the manifest (thresholds live in core.settings).';
comment on column core.district_modules.created_at is 'When the row was created.';
comment on column core.district_modules.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.district_modules.updated_at is 'When the row was last changed.';
comment on column core.district_modules.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.district_modules.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.district_modules.deleted_at is 'Soft-delete time.';

create index district_modules_district_idx on core.district_modules (district_id);

create trigger district_modules_10_housekeeping before insert or update on core.district_modules
  for each row execute function core.tg_row_housekeeping();
create trigger district_modules_90_audit after insert or update or delete on core.district_modules
  for each row execute function audit.tg_row_change('id', 'district_id', '');

alter table core.district_modules enable row level security;

create policy district_modules_select on core.district_modules for select to authenticated
  using (authz.can_reach('core.district.read', district_id, null));
create policy district_modules_insert on core.district_modules for insert to authenticated
  with check (authz.can('core.module.enable', district_id, null) and authz.delegated('module.enable', district_id));
create policy district_modules_update on core.district_modules for update to authenticated
  using (authz.can('core.module.enable', district_id, null) and authz.delegated('module.enable', district_id))
  with check (authz.can('core.module.enable', district_id, null) and authz.delegated('module.enable', district_id));

grant select, insert, update on core.district_modules to authenticated;
grant all on core.district_modules to service_role;
