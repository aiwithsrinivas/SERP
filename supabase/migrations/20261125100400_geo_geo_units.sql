-- Module: geography · Geography master (geo.geo_units) and the generic geo_path trigger.
-- DATABASE_DESIGN §3, §3.1, §3.2; ADR-06 (ltree, RLS by path prefix).
-- One hierarchy per district: district -> mandal -> (cluster) -> village -> habitation.
-- path = parent.path || code, maintained by trigger; codes are short and stable (LGD-based for LGD units).

create table geo.geo_units (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  level            text not null check (level in ('district', 'mandal', 'cluster', 'village', 'habitation')),
  parent_id        uuid references geo.geo_units (id),
  path             extensions.ltree not null,
  code             text not null check (code ~ '^[a-z][a-z0-9_]*$'),
  lgd_code         text check (lgd_code ~ '^[0-9]+$'),
  name_en          text not null,
  name_te          text,
  valid_from       date,
  valid_to         date,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text,
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint geo_units_valid_range check (valid_to is null or valid_from is null or valid_to >= valid_from),
  constraint geo_units_district_root check ((level = 'district') = (parent_id is null))
);

comment on table geo.geo_units is 'Geography master: every district, mandal, cluster, village and habitation as one row with an ltree path (DATABASE_DESIGN §3.1). LGD units are locked; changes come through the LGD sync or a correction request.';
comment on column geo.geo_units.id is 'Geography unit id (referenced as geo_unit_id by business tables).';
comment on column geo.geo_units.district_id is 'District the unit belongs to. A unit and its parent are always in the same district.';
comment on column geo.geo_units.level is 'district | mandal | cluster | village | habitation (SERP operational hierarchy).';
comment on column geo.geo_units.parent_id is 'Parent unit; null only for the district-level unit.';
comment on column geo.geo_units.path is 'ltree path of short stable codes (district code . mandal code . ...); set by trigger, drives RLS. This is the unit''s geo_path.';
comment on column geo.geo_units.code is 'Short stable code used as the path label (LGD units: level letter + LGD code, e.g. m4820).';
comment on column geo.geo_units.lgd_code is 'Official LGD code (district, sub-district or village code); null for SERP clusters and habitations.';
comment on column geo.geo_units.name_en is 'Name in English (LGD spelling for LGD units).';
comment on column geo.geo_units.name_te is 'Name in Telugu; LGD local name where present, otherwise supplied by the district.';
comment on column geo.geo_units.valid_from is 'First day the unit is valid; null = valid since before records began.';
comment on column geo.geo_units.valid_to is 'Day the unit was closed (exclusive); null = current. Reorganisations close units and open new ones.';
comment on column geo.geo_units.record_status is 'active | inactive | merged | deleted.';
comment on column geo.geo_units.trust_level is 'Trust level (ADR-08). LGD mirror data is reference until cross-checked with an official download.';
comment on column geo.geo_units.data_class is 'Data classification; geography is public.';
comment on column geo.geo_units.source_system is 'Origin of the unit: lgd | serp | manual.';
comment on column geo.geo_units.source_record_id is 'Id in the source system, e.g. village:580814 for LGD.';
comment on column geo.geo_units.import_batch_id is 'Data Exchange batch that loaded the row (FK to exchange.import_batches added with the data-exchange module).';
comment on column geo.geo_units.created_at is 'When the row was created.';
comment on column geo.geo_units.created_by is 'auth.users id that created the row; null for system processes.';
comment on column geo.geo_units.updated_at is 'When the row was last changed.';
comment on column geo.geo_units.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column geo.geo_units.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column geo.geo_units.deleted_at is 'Soft-delete time.';

create index geo_units_district_idx on geo.geo_units (district_id);
create index geo_units_parent_idx on geo.geo_units (parent_id);
create index geo_units_path_gist on geo.geo_units using gist (path);
create unique index geo_units_current_path_idx on geo.geo_units (path)
  where valid_to is null and deleted_at is null;
create unique index geo_units_current_lgd_idx on geo.geo_units (level, lgd_code)
  where lgd_code is not null and valid_to is null and deleted_at is null;
create unique index geo_units_source_idx on geo.geo_units (source_system, source_record_id)
  where source_record_id is not null;

-- Path maintenance and hierarchy validation.
create function geo.tg_geo_units_path()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_parent_path     extensions.ltree;
  v_parent_level    text;
  v_parent_district uuid;
begin
  if new.code is null or new.code !~ '^[a-z][a-z0-9_]*$' then
    raise exception using errcode = '23514',
      message = 'geography: code must be a short lower-case label (a-z, 0-9, _), starting with a letter';
  end if;

  if new.level = 'district' then
    if new.parent_id is not null then
      raise exception using errcode = '23514', message = 'geography: a district-level unit has no parent';
    end if;
    new.path := extensions.text2ltree(new.code);
    return new;
  end if;

  if new.parent_id is null then
    raise exception using errcode = '23514', message = format('geography: a %s needs a parent unit', new.level);
  end if;

  select p.path, p.level, p.district_id
    into v_parent_path, v_parent_level, v_parent_district
    from geo.geo_units p
   where p.id = new.parent_id;

  if not found then
    raise exception using errcode = '23503', message = 'geography: parent unit not found';
  end if;
  if v_parent_district is distinct from new.district_id then
    raise exception using errcode = '23514', message = 'geography: parent unit belongs to a different district';
  end if;
  if not (
       (new.level = 'mandal'     and v_parent_level = 'district')
    or (new.level = 'cluster'    and v_parent_level = 'mandal')
    or (new.level = 'village'    and v_parent_level in ('mandal', 'cluster'))
    or (new.level = 'habitation' and v_parent_level = 'village')
  ) then
    raise exception using errcode = '23514',
      message = format('geography: a %s cannot sit under a %s', new.level, v_parent_level);
  end if;

  new.path := v_parent_path operator(extensions.||) extensions.text2ltree(new.code);
  return new;
end;
$$;

comment on function geo.tg_geo_units_path() is 'BEFORE INSERT/UPDATE on geo.geo_units: computes path from the parent and rejects cross-district parents and invalid level nesting.';

-- LGD units are locked: names, codes and placement change only through the LGD sync (system, no
-- session user) or the Super Admin. Districts raise correction requests instead (DATABASE_DESIGN §3.1).
create function geo.tg_geo_units_lgd_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.source_system = 'lgd'
     and (new.name_en, new.code, new.lgd_code, new.parent_id, new.level, new.district_id, new.source_system)
         is distinct from
         (old.name_en, old.code, old.lgd_code, old.parent_id, old.level, old.district_id, old.source_system)
     and auth.uid() is not null
     and not authz.has_full_control()
  then
    raise exception using errcode = '42501',
      message = 'geography: LGD-sourced names, codes and placement are locked; raise a correction request';
  end if;
  return new;
end;
$$;

comment on function geo.tg_geo_units_lgd_lock() is 'BEFORE UPDATE on geo.geo_units: blocks portal edits of LGD-sourced names, codes and placement (system LGD sync and Super Admin excepted).';

-- When a unit's path changes, re-derive its children (recursively) and the scopes rooted at it.
create function geo.tg_geo_units_cascade()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.path::text is distinct from old.path::text then -- text compare: ltree operators live in schema extensions
    update geo.geo_units set path = path where parent_id = new.id;
    perform authz.refresh_scopes_for_geo_unit(new.id);
  end if;
  return null;
end;
$$;

comment on function geo.tg_geo_units_cascade() is 'AFTER UPDATE on geo.geo_units: when a path changes, recomputes child paths and the authz scopes rooted at the unit.';

create trigger geo_units_10_lgd_lock
  before update on geo.geo_units
  for each row execute function geo.tg_geo_units_lgd_lock();
create trigger geo_units_20_path
  before insert or update on geo.geo_units
  for each row execute function geo.tg_geo_units_path();
create trigger geo_units_30_housekeeping
  before insert or update on geo.geo_units
  for each row execute function core.tg_row_housekeeping();
create trigger geo_units_80_cascade
  after update on geo.geo_units
  for each row execute function geo.tg_geo_units_cascade();
create trigger geo_units_90_audit
  after insert or update or delete on geo.geo_units
  for each row execute function audit.tg_row_change('id', 'district_id', '');

alter table geo.geo_units enable row level security;

create policy geo_units_select on geo.geo_units for select to authenticated
  using (authz.can_reach('geo.unit.read', district_id, path));
create policy geo_units_insert on geo.geo_units for insert to authenticated
  with check (authz.can('geo.unit.create', district_id, path));
create policy geo_units_update on geo.geo_units for update to authenticated
  using (authz.can('geo.unit.update', district_id, path))
  with check (authz.can('geo.unit.update', district_id, path));

-- ---------------------------------------------------------------------------------------------
-- Generic geo_path trigger for every district-owned business table (DATABASE_DESIGN §2, §3.1):
-- geo_path is denormalised from geo_unit_id, and a record cannot point at another district's geography.
-- Attach as: before insert or update on <table> for each row execute function geo.tg_set_geo_path();
-- ---------------------------------------------------------------------------------------------
create function geo.tg_set_geo_path()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_path     extensions.ltree;
  v_district uuid;
begin
  if new.geo_unit_id is null then
    new.geo_path := null;
    return new;
  end if;

  select g.path, g.district_id into v_path, v_district
    from geo.geo_units g
   where g.id = new.geo_unit_id
     and g.deleted_at is null;

  if not found then
    raise exception using errcode = '23503', message = 'geo_unit_id does not reference a current geography unit';
  end if;
  if v_district is distinct from new.district_id then
    raise exception using errcode = '23514',
      message = 'geography unit belongs to a different district than the record';
  end if;

  new.geo_path := v_path;
  return new;
end;
$$;

comment on function geo.tg_set_geo_path() is 'BEFORE INSERT/UPDATE trigger for district tables: sets geo_path from geo_unit_id and rejects geography from another district (DATABASE_DESIGN §3.1).';

revoke execute on function geo.tg_geo_units_path() from public;
revoke execute on function geo.tg_geo_units_cascade() from public;
revoke execute on function geo.tg_set_geo_path() from public;

grant usage on schema geo to authenticated, service_role;
grant select, insert, update on geo.geo_units to authenticated;
grant all on geo.geo_units to service_role;
