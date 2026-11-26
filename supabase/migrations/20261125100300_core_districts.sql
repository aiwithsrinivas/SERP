-- Module: core · District registry, district domains and the module registry.
-- DATABASE_DESIGN §3 (ERD), §3.2 (Phase 1 columns); ARCHITECTURE §4.2–4.3.
-- Districts are configuration, never code: every district is a row here (GOVERNMENT_COMPLIANCE §4).

-- ---------------------------------------------------------------------------------------------
-- core.districts
-- ---------------------------------------------------------------------------------------------
create table core.districts (
  id               uuid primary key default gen_random_uuid(),
  code             text not null unique check (code ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name_en          text not null,
  name_te          text,
  lgd_code         text not null unique check (lgd_code ~ '^[0-9]+$'),
  status           text not null default 'planned'
                   check (status in ('planned', 'onboarding', 'pilot', 'live', 'suspended')),
  branding         jsonb not null default '{}'::jsonb check (jsonb_typeof(branding) = 'object'),
  contact          jsonb not null default '{}'::jsonb check (jsonb_typeof(contact) = 'object'),
  default_locale   text not null default 'te' check (default_locale in ('te', 'en')),
  source_system    text,
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table core.districts is 'District registry: one row per district (tenant). Names and LGD codes come from LGD; status, branding, contact and locale are configuration (ARCHITECTURE §4.2).';
comment on column core.districts.id is 'District id; the district_id carried by every district-owned row.';
comment on column core.districts.code is 'Stable URL-safe code used in portal URLs (/d/{code}) and configuration, e.g. derived from the LGD name.';
comment on column core.districts.name_en is 'District name in English (LGD spelling is authoritative; display aliases are configuration).';
comment on column core.districts.name_te is 'District name in Telugu; null until supplied by the district (LGD has no Telugu name).';
comment on column core.districts.lgd_code is 'Official LGD district code.';
comment on column core.districts.status is 'Lifecycle: planned | onboarding | pilot | live | suspended. Public sites resolve only pilot and live districts.';
comment on column core.districts.branding is 'Branding tokens for the public site (logo, hero, accent token). Placeholders until approved (OPEN_DECISIONS #8).';
comment on column core.districts.contact is 'Contact block shown on the public site (office address, phone, email), approved by the district.';
comment on column core.districts.default_locale is 'Default interface language for the district: te | en (OPEN_DECISIONS #7: Telugu default).';
comment on column core.districts.source_system is 'Where the row came from, e.g. lgd.';
comment on column core.districts.source_record_id is 'Id of the row in the source system, e.g. district:521.';
comment on column core.districts.created_at is 'When the row was created.';
comment on column core.districts.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.districts.updated_at is 'When the row was last changed.';
comment on column core.districts.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.districts.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.districts.deleted_at is 'Soft-delete time; hard delete only via an approved purge.';

create unique index districts_source_idx on core.districts (source_system, source_record_id)
  where source_record_id is not null;

create trigger districts_10_housekeeping
  before insert or update on core.districts
  for each row execute function core.tg_row_housekeeping();
create trigger districts_90_audit
  after insert or update or delete on core.districts
  for each row execute function audit.tg_row_change('id', 'id', '');

alter table core.districts enable row level security;

create policy districts_select on core.districts for select to authenticated
  using (authz.can_reach('core.district.read', id, null));
create policy districts_insert on core.districts for insert to authenticated
  with check (authz.can('core.district.create', null, null));
create policy districts_update on core.districts for update to authenticated
  using (authz.can('core.district.update', id, null))
  with check (authz.can('core.district.update', id, null));
-- Public sites (publishable key) resolve only pilot and live districts, and only the display columns.
create policy districts_public_select on core.districts for select to anon
  using (status in ('pilot', 'live') and deleted_at is null);

-- ---------------------------------------------------------------------------------------------
-- core.district_domains
-- ---------------------------------------------------------------------------------------------
create table core.district_domains (
  hostname    text primary key check (hostname = lower(hostname) and hostname ~ '^[a-z0-9.-]+$'),
  district_id uuid not null references core.districts (id),
  is_primary  boolean not null default false,
  status      text not null default 'pending' check (status in ('pending', 'active', 'disabled')),
  created_at  timestamptz not null default now(),
  created_by  uuid references auth.users (id) on delete set null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id) on delete set null,
  row_version integer not null default 1,
  deleted_at  timestamptz
);

comment on table core.district_domains is 'Hostnames served by the public-web project, each mapped to one district (ARCHITECTURE §4.3). Unknown or inactive hosts get a 404, never a default district.';
comment on column core.district_domains.hostname is 'Lower-case hostname, e.g. <district>.<approved domain>.';
comment on column core.district_domains.district_id is 'District served at this hostname.';
comment on column core.district_domains.is_primary is 'Primary hostname of the district (canonical URLs).';
comment on column core.district_domains.status is 'pending | active | disabled. Only active hostnames resolve.';
comment on column core.district_domains.created_at is 'When the row was created.';
comment on column core.district_domains.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.district_domains.updated_at is 'When the row was last changed.';
comment on column core.district_domains.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.district_domains.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.district_domains.deleted_at is 'Soft-delete time.';

create index district_domains_district_idx on core.district_domains (district_id);
create unique index district_domains_one_primary_idx on core.district_domains (district_id)
  where is_primary and deleted_at is null;

create trigger district_domains_10_housekeeping
  before insert or update on core.district_domains
  for each row execute function core.tg_row_housekeeping();
create trigger district_domains_90_audit
  after insert or update or delete on core.district_domains
  for each row execute function audit.tg_row_change('hostname', 'district_id', '');

alter table core.district_domains enable row level security;

create policy district_domains_select on core.district_domains for select to authenticated
  using (authz.can_reach('core.district.read', district_id, null));
create policy district_domains_insert on core.district_domains for insert to authenticated
  with check (authz.can('core.domain.manage', district_id, null));
create policy district_domains_update on core.district_domains for update to authenticated
  using (authz.can('core.domain.manage', district_id, null))
  with check (authz.can('core.domain.manage', district_id, null));
create policy district_domains_public_select on core.district_domains for select to anon
  using (
    status = 'active' and deleted_at is null
    and exists (select 1 from core.districts d where d.id = district_id) -- anon sees only pilot/live districts
  );

-- ---------------------------------------------------------------------------------------------
-- core.modules (platform registry; filled from module manifests)
-- ---------------------------------------------------------------------------------------------
create table core.modules (
  key          text primary key check (key ~ '^[a-z][a-z0-9-]*$'),
  name_en      text not null,
  name_te      text,
  kind         text not null check (kind in ('platform', 'domain', 'operations', 'public')),
  is_core      boolean not null default false,
  depends_on   text[] not null default '{}'::text[],
  version      text not null default '0.0.0',
  record_status text not null default 'active' check (record_status in ('active', 'inactive')),
  created_at   timestamptz not null default now(),
  created_by   uuid references auth.users (id) on delete set null,
  updated_at   timestamptz not null default now(),
  updated_by   uuid references auth.users (id) on delete set null,
  row_version  integer not null default 1,
  deleted_at   timestamptz
);

comment on table core.modules is 'Module registry (ARCHITECTURE §5.2, §6). One row per module manifest; enabled per district in core.district_modules.';
comment on column core.modules.key is 'Module key from its manifest, e.g. core, geography, identity.';
comment on column core.modules.name_en is 'Module name in English.';
comment on column core.modules.name_te is 'Module name in Telugu; null until supplied.';
comment on column core.modules.kind is 'platform | domain | operations | public (ARCHITECTURE §6 "Kind").';
comment on column core.modules.is_core is 'Core platform modules are always on and cannot be disabled per district.';
comment on column core.modules.depends_on is 'Module keys this module depends on (manifest dependsOn).';
comment on column core.modules.version is 'Manifest version.';
comment on column core.modules.record_status is 'active | inactive.';
comment on column core.modules.created_at is 'When the row was created.';
comment on column core.modules.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.modules.updated_at is 'When the row was last changed.';
comment on column core.modules.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.modules.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.modules.deleted_at is 'Soft-delete time.';

create trigger modules_10_housekeeping
  before insert or update on core.modules
  for each row execute function core.tg_row_housekeeping();
create trigger modules_90_audit
  after insert or update or delete on core.modules
  for each row execute function audit.tg_row_change('key', '', '');

alter table core.modules enable row level security;

create policy modules_select on core.modules for select to authenticated
  using (authz.is_member());
create policy modules_insert on core.modules for insert to authenticated
  with check (authz.can('platform.module.manage', null, null));
create policy modules_update on core.modules for update to authenticated
  using (authz.can('platform.module.manage', null, null))
  with check (authz.can('platform.module.manage', null, null));

-- ---------------------------------------------------------------------------------------------
-- Grants (no delete grants: soft delete via update; SECURITY_DESIGN §2.3)
-- ---------------------------------------------------------------------------------------------
grant usage on schema core to anon, authenticated, service_role;
grant select, insert, update on core.districts, core.district_domains, core.modules to authenticated;
grant select (id, code, name_en, name_te, lgd_code, status, branding, contact, default_locale)
  on core.districts to anon;
grant select (hostname, district_id, is_primary, status) on core.district_domains to anon;
grant all on core.districts, core.district_domains, core.modules to service_role;
