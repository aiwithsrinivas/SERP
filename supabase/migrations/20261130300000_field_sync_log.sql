-- Module: fieldapp · Field app slice 1 (DATABASE_DESIGN §8; MOBILE_ARCHITECTURE §3, §6.2-§6.4; ADR-09; OPEN_DECISIONS #260-#279).
-- The installable field app (PWA inside the portal) keeps an offline outbox on the phone and replays it through the
-- portal's sync route (POST /f/api/sync), which calls the existing security-invoker portal.* functions with the user's
-- own session. Every replay is idempotent on the item's client_uuid. This migration adds the server's record of what the
-- phones sent:
--   field.sync_log   append-only log per device: one row per item received (applied / duplicate / conflict / rejected /
--                    received = not processed yet, the phone retries) and one 'sync_run' row per sync with the phone's
--                    own counts (pushed, failed, still waiting, needing attention).
-- RLS: a user sees their own rows; holders of fieldapp.sync.monitor see the rows inside their geography (APM: own mandal;
-- PD, DPM, District Admin: the district; State Admin and Super Admin: any district). Rows are written only as the signed-in
-- user (user_id and received_at are stamped from the session) and never changed. The schema `field` is shared with the
-- field visits / reports / evidence slice (created there or here, whichever runs first) and is NOT exposed through the
-- API: staff and phones reach it only through portal.fieldapp_* functions (next migration).

create schema if not exists field;
do $$
begin
  if obj_description('field'::regnamespace, 'pg_namespace') is null then
    comment on schema field is 'Field operations (DATABASE_DESIGN §8): visits, field reports, evidence and the device sync log. Not exposed through the API: reached through portal.* functions.';
  end if;
end $$;
grant usage on schema field to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- field.sync_log
-- ---------------------------------------------------------------------------------------------
create table field.sync_log (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  user_id          uuid not null references auth.users (id),
  device_id        uuid not null,
  app_version      text check (app_version is null or app_version ~ '^[0-9A-Za-z.+-]{1,40}$'),
  kind             text not null check (kind ~ '^[a-z][a-z0-9_]{0,39}$'),
  client_uuid      uuid,
  status           text not null check (status in ('received', 'applied', 'duplicate', 'conflict', 'rejected')),
  server_message   text check (server_message is null or length(server_message) <= 500),
  result_ref       uuid,
  queued_at_device timestamptz,
  attempts         integer check (attempts is null or attempts between 0 and 10000),
  details          jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  received_at      timestamptz not null default now(),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'field_app',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint sync_log_item_has_uuid check (kind = 'sync_run' or client_uuid is not null),
  constraint sync_log_run_has_no_uuid check (kind <> 'sync_run' or client_uuid is null)
);

comment on table field.sync_log is 'Device sync history of the field app (DATABASE_DESIGN §8; MOBILE_ARCHITECTURE §3, §6.2-§6.3). Append-only: one row per outbox item the sync route received (status applied | duplicate | conflict | rejected | received) and one kind = sync_run row per sync with the phone''s own counts. Written only as the signed-in user through portal.fieldapp_log_sync; read by the user (own rows) and by holders of fieldapp.sync.monitor inside their geography (the Sync monitor).';
comment on column field.sync_log.geo_unit_id is 'Working place of the user in this district at the time of the sync (the scope of their fieldapp.use assignment, deepest first; the district unit for district-wide users). Drives who may see the row.';
comment on column field.sync_log.user_id is 'auth.users id of the phone''s signed-in user; always the session user (stamped by field.tg_sync_log_guard).';
comment on column field.sync_log.device_id is 'Random id of one installation of the field app (generated on the phone at first start; not a hardware id, no device data is collected).';
comment on column field.sync_log.app_version is 'Field app version the phone reported.';
comment on column field.sync_log.kind is 'Outbox kind of the item (e.g. proj_event; later field_visit, field_report, task_done) or sync_run for the summary row of one sync.';
comment on column field.sync_log.client_uuid is 'Id the phone gave the item when it was saved (offline idempotency key of the target function, e.g. proj.events.client_uuid). Null only on sync_run rows. Not unique here: every attempt is logged.';
comment on column field.sync_log.status is 'received (got it, not processed: the phone retries) | applied (created now) | duplicate (already received earlier: the existing row was returned, nothing new) | conflict (refused because the record changed meanwhile, e.g. the stage moved; kept on the phone as needs attention) | rejected (refused: no permission, not found or invalid; kept on the phone as needs attention).';
comment on column field.sync_log.server_message is 'The server''s message for a refused or unprocessed item (as shown to the user on the phone).';
comment on column field.sync_log.result_ref is 'Id of the row the item created or matched (e.g. proj.events.id), when applied or duplicate.';
comment on column field.sync_log.queued_at_device is 'When the item was saved on the phone, by the phone''s clock (informational only; server timestamps are authoritative, MOBILE_ARCHITECTURE §3).';
comment on column field.sync_log.attempts is 'How many times the phone had tried to send the item before this attempt.';
comment on column field.sync_log.details is 'sync_run rows: the phone''s counts as numbers (pushed, failed, pending = still waiting after the sync, attention = needing attention on the phone). Empty for item rows.';
comment on column field.sync_log.received_at is 'When the server received the item (server clock; stamped by field.tg_sync_log_guard).';

create index sync_log_district_idx on field.sync_log (district_id);
create index sync_log_geo_path_gist on field.sync_log using gist (geo_path);
create index sync_log_device_idx on field.sync_log (district_id, user_id, device_id, received_at desc);
create index sync_log_client_uuid_idx on field.sync_log (client_uuid) where client_uuid is not null;
create unique index sync_log_source_idx on field.sync_log (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Helpers (narrow security definer functions; they read only the caller's own assignments, or people the caller may monitor)
-- ---------------------------------------------------------------------------------------------
create function field.sync_district_id(p_district_code text)
returns uuid
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select d.id into v_id from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_id is null then
    raise exception using errcode = '42501', message = 'fieldapp: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function field.sync_district_id(text) is 'District id of a district code visible to the caller (42501 otherwise). Security invoker.';

create function field.sync_scope_unit(p_district_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.scope_geo_unit_id
       from authz.user_scopes s
       join iam.user_assignments a on a.id = s.assignment_id
       join geo.geo_units g on g.id = a.scope_geo_unit_id
      where s.user_id = (select auth.uid())
        and s.permission_code = 'fieldapp.use'
        and s.district_id = p_district_id
        and (s.valid_from is null or s.valid_from <= current_date)
        and (s.valid_to is null or s.valid_to > current_date)
        and a.deleted_at is null
      order by extensions.nlevel(g.path) desc, a.scope_geo_unit_id
      limit 1),
    (select g.id from geo.geo_units g
      where g.district_id = p_district_id and g.level = 'district' and g.valid_to is null and g.deleted_at is null
      limit 1));
$$;

comment on function field.sync_scope_unit(uuid) is 'The caller''s own working place in a district for the sync log: the scope unit of their fieldapp.use assignment (deepest first), or the district unit for district-wide and state users. Reads only the caller''s assignments. Security definer.';

create function field.sync_stale_hours(p_district_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case when v #>> '{}' in ('12', '24', '48', '72', '168') then (v #>> '{}')::integer else 24 end
    from (select core.setting('field.sync.stale_hours', p_district_id) as v) s;
$$;

comment on function field.sync_stale_hours(uuid) is 'Effective stale-sync threshold in hours for a district (MOBILE_ARCHITECTURE §6.4): the district override of core.settings key field.sync.stale_hours, else the platform default; 24 when unset or not an allowed value (12, 24, 48, 72, 168).';

create function field.sync_people(p_district_id uuid)
returns table (user_id uuid, full_name text, roles_en text, roles_te text, geo_unit_id uuid, place_name_en text, place_name_te text,
               field_staff boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with holders as (
    select a.id as assignment_id, a.user_id, a.role_id, coalesce(a.scope_geo_unit_id, du.id) as unit_id,
           not exists (select 1 from authz.user_scopes m where m.assignment_id = a.id and m.permission_code = 'fieldapp.sync.monitor') as field_only
      from authz.user_scopes s
      join iam.user_assignments a on a.id = s.assignment_id
      join iam.profiles p on p.id = a.user_id and p.status <> 'suspended' and p.deleted_at is null
      left join geo.geo_units du on du.district_id = a.district_id and du.level = 'district' and du.valid_to is null and du.deleted_at is null
     where s.permission_code = 'fieldapp.use'
       and a.district_id = p_district_id
       and a.deleted_at is null
       and (s.valid_from is null or s.valid_from <= current_date)
       and (s.valid_to is null or s.valid_to > current_date)
  ),
  visible as (
    select h.*, g.path, g.name_en, g.name_te
      from holders h
      join geo.geo_units g on g.id = h.unit_id
     where authz.can('fieldapp.sync.monitor', p_district_id, g.path)
  )
  select v.user_id,
         max(p.full_name),
         string_agg(distinct r.name_en, ', '),
         string_agg(distinct coalesce(r.name_te, r.name_en), ', '),
         (array_agg(v.unit_id order by extensions.nlevel(v.path) desc))[1],
         (array_agg(v.name_en order by extensions.nlevel(v.path) desc))[1],
         (array_agg(v.name_te order by extensions.nlevel(v.path) desc))[1],
         bool_or(v.field_only)
    from visible v
    join iam.profiles p on p.id = v.user_id
    join iam.roles r on r.id = v.role_id
   group by v.user_id;
$$;

comment on function field.sync_people(uuid) is 'People of a district who hold fieldapp.use (profile not suspended, current assignment) and whose working place the CALLER may monitor (authz.can fieldapp.sync.monitor over that place): name, role names, deepest working place, and field_staff = holds it through an assignment that does not also carry fieldapp.sync.monitor (the phones the Sync monitor expects; supervisors who only preview the app are not listed as "never synced"). Returns nothing to a caller without the monitor right. Security definer.';

revoke execute on function field.sync_district_id(text), field.sync_scope_unit(uuid), field.sync_stale_hours(uuid), field.sync_people(uuid)
  from public;
grant execute on function field.sync_district_id(text), field.sync_scope_unit(uuid), field.sync_stale_hours(uuid), field.sync_people(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Guard: append-only, identity and time from the session
-- ---------------------------------------------------------------------------------------------
create function field.tg_sync_log_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if auth.uid() is not null then
      raise exception using errcode = '42501', message = 'fieldapp: the sync log is append-only';
    end if;
    return new;
  end if;
  if auth.uid() is not null then
    new.user_id := auth.uid();
    new.received_at := now();
    new.trust_level := 'reported';
    new.source_system := 'field_app';
    new.deleted_at := null;
    new.record_status := 'active';
  end if;
  return new;
end;
$$;

comment on function field.tg_sync_log_guard() is 'BEFORE INSERT/UPDATE on field.sync_log: rows are stamped with the session user and the server time on insert and are never changed by a signed-in user (append-only). No session user = the database owner (maintenance), not restricted.';
revoke execute on function field.tg_sync_log_guard() from public;

create trigger sync_log_05_geo_path before insert or update on field.sync_log for each row execute function geo.tg_set_geo_path();
create trigger sync_log_10_guard before insert or update on field.sync_log for each row execute function field.tg_sync_log_guard();
create trigger sync_log_20_housekeeping before insert or update on field.sync_log for each row execute function core.tg_row_housekeeping();
create trigger sync_log_90_audit after insert or update or delete on field.sync_log for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. Insert own rows with fieldapp.use; read own rows or with fieldapp.sync.monitor over the place.
-- No update or delete policy and no such grant (append-only; soft delete only by the owner in an approved purge).
-- ---------------------------------------------------------------------------------------------
alter table field.sync_log enable row level security;

create policy sync_log_select on field.sync_log for select to authenticated
  using (authz.is_self(user_id) or authz.can('fieldapp.sync.monitor', district_id, geo_path));
create policy sync_log_insert on field.sync_log for insert to authenticated
  with check (authz.is_self(user_id) and authz.can('fieldapp.use', district_id, geo_path));

grant select, insert on field.sync_log to authenticated;
grant all on field.sync_log to service_role;

-- Standard column comments (DATABASE_DESIGN §2).
do $$
declare
  v_col record;
begin
  for v_col in
    select c.column_name, v.txt
      from information_schema.columns c
      join (values
        ('id', 'Row id.'),
        ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
        ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
        ('record_status', 'active | inactive | merged | deleted.'),
        ('trust_level', 'Trust ladder (ADR-08): a sync log row is always reported.'),
        ('data_class', 'Data classification (internal: who synced when, no content of the items).'),
        ('source_system', 'Origin of the row: field_app.'),
        ('source_record_id', 'Id in a source system (not used: rows come only from the field app).'),
        ('import_batch_id', 'Data Exchange batch (not used: the log is never imported).'),
        ('created_at', 'When the row was created.'),
        ('created_by', 'auth.users id that created the row; null for system processes.'),
        ('updated_at', 'When the row was last changed (rows are not changed after insert).'),
        ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
        ('row_version', 'Optimistic-locking counter, incremented on every update.'),
        ('deleted_at', 'Soft-delete time; only an approved purge (retention) removes log rows.')
      ) as v(col, txt) on v.col = c.column_name
     where c.table_schema = 'field' and c.table_name = 'sync_log'
       and col_description('field.sync_log'::regclass, c.ordinal_position::int) is null
  loop
    execute format('comment on column field.sync_log.%I is %L', v_col.column_name, v_col.txt);
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------
-- The stale-sync threshold is a setting (MOBILE_ARCHITECTURE §6.4, DATABASE_DESIGN §7.1): allowed values only. Expand-only
-- check on core.settings for this key (the platform default is seeded from supabase/seed/data/settings.json).
-- ---------------------------------------------------------------------------------------------
alter table core.settings
  add constraint settings_field_sync_stale_hours
  check (key <> 'field.sync.stale_hours' or (jsonb_typeof(value) = 'number' and value #>> '{}' in ('12', '24', '48', '72', '168')));
