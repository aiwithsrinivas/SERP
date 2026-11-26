-- Module: exchange · Data Exchange framework (DATABASE_DESIGN §9, §9.1; PORTAL_SCREEN_INVENTORY #18).
-- A generic import pipeline: upload -> map -> validate -> match -> preview -> commit -> (rollback while untouched).
-- The framework owns batches and staged rows and validates values against a template's column dictionary. Each target
-- module registers templates (exchange.templates) with three functions of its own: stage (target validation + matching),
-- commit and rollback. A new target (CHC, IFC, ...) adds template rows and functions; the framework does not change.
-- Schema exchange is NOT exposed through the API: staff reach it only through the portal.exchange_* functions (ADR-22).
-- Never silently overwrite: replacing an existing value is a conflict that needs an explicit decision (§9).

create schema if not exists exchange;
comment on schema exchange is 'Data Exchange: external systems, import templates (column dictionaries), batches and staged rows (DATABASE_DESIGN §9.1). Not exposed through the API; staff use portal.exchange_* functions.';

-- ---------------------------------------------------------------------------------------------
-- Platform configuration: external systems and templates (no district; Super Admin writes)
-- ---------------------------------------------------------------------------------------------
create table exchange.external_systems (
  code           text primary key check (code ~ '^[a-z][a-z0-9_]*$' and length(code) <= 60),
  name_en        text not null check (length(name_en) between 1 and 200),
  name_te        text check (name_te is null or length(name_te) <= 200),
  exchange_mode  text not null default 'file_upload' check (exchange_mode in ('file_upload', 'api', 'manual')),
  description_en text check (description_en is null or length(description_en) <= 1000),
  description_te text check (description_te is null or length(description_te) <= 1000),
  sort_order     integer not null default 100,
  record_status  text not null default 'active' check (record_status in ('active', 'inactive')),
  created_at     timestamptz not null default now(),
  created_by     uuid references auth.users (id) on delete set null,
  updated_at     timestamptz not null default now(),
  updated_by     uuid references auth.users (id) on delete set null,
  row_version    integer not null default 1,
  deleted_at     timestamptz
);

comment on table exchange.external_systems is 'Registry of the systems or registers an import file comes from (DATABASE_DESIGN §9). Platform configuration, written by the Super Admin. Recorded on every batch and, as source_system, on every record an import creates.';
comment on column exchange.external_systems.code is 'Stable code, stored as source_system on imported records.';
comment on column exchange.external_systems.name_en is 'Name shown in the import wizard (English).';
comment on column exchange.external_systems.name_te is 'Name shown in the import wizard (Telugu).';
comment on column exchange.external_systems.exchange_mode is 'file_upload (an approved export file uploaded by staff) | api (an approved connector, not built) | manual.';
comment on column exchange.external_systems.description_en is 'What the source is and who supplies it (English).';
comment on column exchange.external_systems.description_te is 'What the source is and who supplies it (Telugu).';
comment on column exchange.external_systems.sort_order is 'Display order (lower first).';
comment on column exchange.external_systems.record_status is 'active | inactive (inactive sources cannot be chosen for new batches).';

create function exchange.valid_columns(p_columns jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select jsonb_typeof(p_columns) = 'array'
     and jsonb_array_length(p_columns) between 1 and 100
     and not exists (
       select 1 from jsonb_array_elements(p_columns) c
        where jsonb_typeof(c) <> 'object'
           or coalesce(c ->> 'key', '') !~ '^[a-z][a-z0-9_]*$'
           or coalesce(c ->> 'label_en', '') = ''
           or coalesce(c ->> 'type', '') not in ('text', 'code', 'date', 'integer', 'decimal', 'choice', 'geo_mandal', 'geo_village', 'parent_code')
           or (c ->> 'type' = 'choice' and jsonb_typeof(c -> 'choices') is distinct from 'array'))
     and (select count(distinct c ->> 'key') from jsonb_array_elements(p_columns) c) = jsonb_array_length(p_columns);
$$;

comment on function exchange.valid_columns(jsonb) is 'Check of a template column dictionary: 1-100 objects with a unique key, an English label and a known type (choice columns list their choices).';

create table exchange.templates (
  code              text primary key check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(code) <= 80),
  module_key        text not null check (module_key ~ '^[a-z][a-z0-9-]*$'),
  target            text not null check (target ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$'),
  name_en           text not null check (length(name_en) between 1 and 200),
  name_te           text check (name_te is null or length(name_te) <= 200),
  description_en    text check (description_en is null or length(description_en) <= 2000),
  description_te    text check (description_te is null or length(description_te) <= 2000),
  columns           jsonb not null check (exchange.valid_columns(columns)),
  params            jsonb not null default '{}'::jsonb check (jsonb_typeof(params) = 'object'),
  read_permission   text not null check (read_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  stage_function    regprocedure not null,
  commit_function   regprocedure not null,
  rollback_function regprocedure not null,
  sort_order        integer not null default 100,
  record_status     text not null default 'active' check (record_status in ('active', 'inactive')),
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz
);

comment on table exchange.templates is 'Import templates (DATABASE_DESIGN §9.1): one per target entity and kind, with its column dictionary and the target module''s stage, commit and rollback functions. Platform configuration written by the Super Admin; modules register their templates in their own migrations.';
comment on column exchange.templates.code is 'Template code, <module>.<entity> (e.g. inst.shg).';
comment on column exchange.templates.module_key is 'Module that owns the template (core.modules.key).';
comment on column exchange.templates.target is 'schema.table the template loads (informational; the commit function does the writing).';
comment on column exchange.templates.name_en is 'Template name (English).';
comment on column exchange.templates.name_te is 'Template name (Telugu).';
comment on column exchange.templates.description_en is 'What the template loads and in which order to import (English).';
comment on column exchange.templates.description_te is 'What the template loads and in which order to import (Telugu).';
comment on column exchange.templates.columns is 'Column dictionary: [{key, label_en, label_te, type (text|code|date|integer|decimal|choice|geo_mandal|geo_village|parent_code), required, max, min, choices, aliases, help_en, help_te}].';
comment on column exchange.templates.params is 'Parameters passed to the target functions through the batch (e.g. {"type_code": "shg"}).';
comment on column exchange.templates.read_permission is 'Permission on the target data a user needs to see and use the template (e.g. inst.institution.read).';
comment on column exchange.templates.stage_function is 'Target function (batch_id uuid) returns jsonb: validates mapped rows against target data, resolves geography and matches existing records; sets each row''s action.';
comment on column exchange.templates.commit_function is 'Target function (batch_id uuid) returns jsonb: writes the decided rows and records what to undo.';
comment on column exchange.templates.rollback_function is 'Target function (batch_id uuid) returns jsonb: undoes a committed batch only while no record it wrote has changed since.';
comment on column exchange.templates.sort_order is 'Display order (lower first).';
comment on column exchange.templates.record_status is 'active | inactive (inactive templates cannot start new batches).';

-- ---------------------------------------------------------------------------------------------
-- District data: batches and staged rows
-- ---------------------------------------------------------------------------------------------
create table exchange.import_batches (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  template_code    text not null references exchange.templates (code),
  external_system  text not null references exchange.external_systems (code),
  file_name        text not null check (length(file_name) between 1 and 255 and file_name !~ '[[:cntrl:]/\\]'),
  file_kind        text not null check (file_kind in ('xlsx', 'csv')),
  file_sha256      text not null check (file_sha256 ~ '^[0-9a-f]{64}$'),
  file_bytes       integer not null check (file_bytes > 0),
  sheet_name       text check (sheet_name is null or length(sheet_name) <= 120),
  headers          jsonb not null check (jsonb_typeof(headers) = 'array' and jsonb_array_length(headers) between 1 and 100),
  mapping          jsonb not null default '{}'::jsonb check (jsonb_typeof(mapping) = 'object'),
  status           text not null default 'uploaded' check (status in ('uploaded', 'validated', 'committed', 'rolled_back', 'discarded')),
  row_count        integer not null default 0 check (row_count >= 0),
  counts           jsonb not null default '{}'::jsonb check (jsonb_typeof(counts) = 'object'),
  staged_at        timestamptz,
  staged_by        uuid references auth.users (id) on delete set null,
  committed_at     timestamptz,
  committed_by     uuid references auth.users (id) on delete set null,
  rolled_back_at   timestamptz,
  rolled_back_by   uuid references auth.users (id) on delete set null,
  rollback_reason  text check (rollback_reason is null or length(rollback_reason) <= 500),
  discarded_at     timestamptz,
  discarded_by     uuid references auth.users (id) on delete set null,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table exchange.import_batches is 'One uploaded file and its life: uploaded -> validated -> committed -> rolled_back, or discarded (DATABASE_DESIGN §9.1). District-owned; district level (no geography). Status changes and their stamps are enforced by exchange.tg_batch_guard.';
comment on column exchange.import_batches.template_code is 'Template the file is imported with (fixed after upload).';
comment on column exchange.import_batches.external_system is 'Where the file comes from (exchange.external_systems.code); becomes source_system of the records it creates.';
comment on column exchange.import_batches.file_name is 'Original file name (no path).';
comment on column exchange.import_batches.file_kind is 'xlsx | csv.';
comment on column exchange.import_batches.file_sha256 is 'SHA-256 of the uploaded file (hex), so a re-upload of the same file is recognisable.';
comment on column exchange.import_batches.file_bytes is 'Size of the uploaded file in bytes.';
comment on column exchange.import_batches.sheet_name is 'Worksheet read from an xlsx file (the first one); null for csv.';
comment on column exchange.import_batches.headers is 'Column headers found in the file, in order.';
comment on column exchange.import_batches.mapping is 'Template column key -> file header chosen in the Map step.';
comment on column exchange.import_batches.status is 'uploaded | validated | committed | rolled_back | discarded.';
comment on column exchange.import_batches.row_count is 'Number of data rows staged from the file.';
comment on column exchange.import_batches.counts is 'Rows per action after validation (insert, update, unchanged, conflict, error) and, after commit, per result (inserted, updated, skipped).';
comment on column exchange.import_batches.staged_at is 'When the rows were last validated and matched (set by trigger).';
comment on column exchange.import_batches.staged_by is 'Who last validated the rows (set by trigger from the session).';
comment on column exchange.import_batches.committed_at is 'When the batch was committed (set by trigger).';
comment on column exchange.import_batches.committed_by is 'Who committed the batch (set by trigger from the session).';
comment on column exchange.import_batches.rolled_back_at is 'When the batch was rolled back (set by trigger).';
comment on column exchange.import_batches.rolled_back_by is 'Who rolled the batch back (set by trigger from the session).';
comment on column exchange.import_batches.rollback_reason is 'Why the batch was rolled back (required).';
comment on column exchange.import_batches.discarded_at is 'When the batch was discarded without committing (set by trigger).';
comment on column exchange.import_batches.discarded_by is 'Who discarded the batch (set by trigger from the session).';

create index import_batches_district_idx on exchange.import_batches (district_id, created_at desc);
create index import_batches_geo_path_gist on exchange.import_batches using gist (geo_path);
create unique index import_batches_source_idx on exchange.import_batches (source_system, source_record_id) where source_record_id is not null;

create table exchange.import_rows (
  id                 uuid primary key default gen_random_uuid(),
  batch_id           uuid not null references exchange.import_batches (id),
  district_id        uuid not null references core.districts (id),
  geo_unit_id        uuid references geo.geo_units (id),
  geo_path           extensions.ltree,
  row_no             integer not null check (row_no >= 1),
  raw                jsonb not null check (jsonb_typeof(raw) = 'object'),
  mapped             jsonb not null default '{}'::jsonb check (jsonb_typeof(mapped) = 'object'),
  errors             jsonb not null default '[]'::jsonb check (jsonb_typeof(errors) = 'array'),
  match_kind         text check (match_kind is null or match_kind in ('none', 'official_code', 'name_geo', 'ambiguous')),
  match_target_id    uuid,
  match_row_version  integer,
  match_label        text check (match_label is null or length(match_label) <= 300),
  candidates         jsonb not null default '[]'::jsonb check (jsonb_typeof(candidates) = 'array'),
  changes            jsonb not null default '[]'::jsonb check (jsonb_typeof(changes) = 'array'),
  action             text check (action is null or action in ('insert', 'update', 'unchanged', 'conflict', 'error')),
  decision           text check (decision is null or decision in ('update', 'skip', 'insert')),
  committed_action   text check (committed_action is null or committed_action in ('inserted', 'updated', 'skipped')),
  target_id          uuid,
  target_row_version integer,
  undo               jsonb,
  record_status      text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level        core.trust_level not null default 'reported',
  data_class         core.data_class not null default 'internal',
  source_system      text not null default 'portal',
  source_record_id   text,
  import_batch_id    uuid,
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz
);

comment on table exchange.import_rows is 'Staged rows of a batch (DATABASE_DESIGN §9.1): the raw cells, the mapped and normalised values, validation errors, the match against existing records, the proposed action, the user''s decision on conflicts and, after commit, what was written and how to undo it. District and batch are fixed; geography is the row''s resolved place.';
comment on column exchange.import_rows.batch_id is 'Batch the row belongs to (fixed).';
comment on column exchange.import_rows.district_id is 'District of the batch (copied by trigger).';
comment on column exchange.import_rows.geo_unit_id is 'Geography the row resolved to (set by the target stage function); null until resolved.';
comment on column exchange.import_rows.row_no is 'Data row number in the file (1 = first row under the header).';
comment on column exchange.import_rows.raw is 'File header -> cell text, as read from the file.';
comment on column exchange.import_rows.mapped is 'Template column key -> normalised value (dates as YYYY-MM-DD, numbers without separators, choice codes).';
comment on column exchange.import_rows.errors is 'Validation errors: [{column, code}] (codes are i18n keys exchange.errors.*). A row with errors is never committed.';
comment on column exchange.import_rows.match_kind is 'How the row matched an existing record: none | official_code | name_geo | ambiguous.';
comment on column exchange.import_rows.match_target_id is 'Existing record the row matched (target table id).';
comment on column exchange.import_rows.match_row_version is 'row_version of the matched record at validation; a later change makes commit refuse until validated again.';
comment on column exchange.import_rows.match_label is 'Display label of the matched record (name and code), written by the target stage function.';
comment on column exchange.import_rows.candidates is 'Ids and labels of every candidate when the match is ambiguous.';
comment on column exchange.import_rows.changes is 'Field changes the row would make: [{field, from, to, kind (fill|replace)}].';
comment on column exchange.import_rows.action is 'Proposed action: insert | update (fills empty fields only) | unchanged | conflict (would replace a value, or ambiguous, or a verified record) | error.';
comment on column exchange.import_rows.decision is 'Explicit decision on a conflict: update (use the file values) | skip (keep the record) | insert (a new record although similar ones exist).';
comment on column exchange.import_rows.committed_action is 'What the commit did: inserted | updated | skipped.';
comment on column exchange.import_rows.target_id is 'Record written by the commit.';
comment on column exchange.import_rows.target_row_version is 'row_version of the written record right after the commit (rollback needs it unchanged).';
comment on column exchange.import_rows.undo is 'What rollback restores (previous values and ids of linked rows the commit created or closed), written by the target commit function.';

create index import_rows_district_idx on exchange.import_rows (district_id);
create index import_rows_geo_path_gist on exchange.import_rows using gist (geo_path);
create unique index import_rows_batch_row_idx on exchange.import_rows (batch_id, row_no);
create index import_rows_target_idx on exchange.import_rows (target_id) where target_id is not null;
create unique index import_rows_source_idx on exchange.import_rows (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Guards
-- ---------------------------------------------------------------------------------------------
-- Security invoker on purpose: current_user is the role that ran the statement. Statements from API roles
-- (authenticated) are checked here; statements inside the target modules' security-definer import functions run as
-- the function owner and are checked by those functions.
create function exchange.tg_batch_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_api boolean := current_user in ('authenticated', 'anon');
begin
  if tg_op = 'INSERT' then
    if new.status <> 'uploaded' then
      raise exception using errcode = '22023', message = 'exchange: a new batch starts as uploaded';
    end if;
    new.staged_at := null; new.staged_by := null; new.committed_at := null; new.committed_by := null;
    new.rolled_back_at := null; new.rolled_back_by := null; new.discarded_at := null; new.discarded_by := null;
    new.geo_unit_id := null;
    if not exists (select 1 from exchange.templates t where t.code = new.template_code and t.record_status = 'active' and t.deleted_at is null) then
      raise exception using errcode = '22023', message = 'exchange: the template is not available';
    end if;
    if not exists (select 1 from exchange.external_systems x where x.code = new.external_system and x.record_status = 'active' and x.deleted_at is null) then
      raise exception using errcode = '22023', message = 'exchange: the source is not available';
    end if;
    return new;
  end if;

  if new.district_id is distinct from old.district_id or new.template_code is distinct from old.template_code
     or new.external_system is distinct from old.external_system or new.file_sha256 is distinct from old.file_sha256
     or new.file_name is distinct from old.file_name or new.file_bytes is distinct from old.file_bytes
     or new.file_kind is distinct from old.file_kind or new.headers is distinct from old.headers
     or new.geo_unit_id is distinct from old.geo_unit_id then
    raise exception using errcode = '42501', message = 'exchange: the file, template, source and district of a batch are fixed';
  end if;

  if new.status is distinct from old.status then
    if not (
         (old.status = 'uploaded' and new.status in ('validated', 'discarded'))
      or (old.status = 'validated' and new.status in ('uploaded', 'committed', 'discarded'))
      or (old.status = 'committed' and new.status = 'rolled_back')) then
      raise exception using errcode = '22023', message = format('exchange: a %s batch cannot become %s', old.status, new.status);
    end if;
    if v_api and new.status in ('committed', 'rolled_back')
       and not authz.can('exchange.import.commit', new.district_id, null) then
      raise exception using errcode = '42501', message = 'exchange: committing or rolling back needs exchange.import.commit';
    end if;
    if v_api and new.status in ('validated', 'uploaded', 'discarded')
       and not authz.can('exchange.import.run', new.district_id, null) then
      raise exception using errcode = '42501', message = 'exchange: working on a batch needs exchange.import.run';
    end if;
    if new.status = 'rolled_back' and coalesce(btrim(new.rollback_reason), '') = '' then
      raise exception using errcode = '22023', message = 'exchange: a rollback needs a reason';
    end if;
  end if;

  -- Stamps come from the session only.
  new.staged_at := old.staged_at; new.staged_by := old.staged_by;
  new.committed_at := old.committed_at; new.committed_by := old.committed_by;
  new.rolled_back_at := old.rolled_back_at; new.rolled_back_by := old.rolled_back_by;
  new.discarded_at := old.discarded_at; new.discarded_by := old.discarded_by;
  if new.status = 'validated' and (old.status <> 'validated' or new.counts is distinct from old.counts) then
    new.staged_at := now(); new.staged_by := v_uid;
  elsif new.status = 'committed' and old.status <> 'committed' then
    new.committed_at := now(); new.committed_by := v_uid;
  elsif new.status = 'rolled_back' and old.status <> 'rolled_back' then
    new.rolled_back_at := now(); new.rolled_back_by := v_uid;
  elsif new.status = 'discarded' and old.status <> 'discarded' then
    new.discarded_at := now(); new.discarded_by := v_uid;
  end if;
  if new.status <> 'rolled_back' then new.rollback_reason := old.rollback_reason; end if;
  return new;
end;
$$;

comment on function exchange.tg_batch_guard() is 'BEFORE INSERT/UPDATE on exchange.import_batches: a batch starts uploaded with an active template and source; file, template, source and district are fixed; status moves uploaded -> validated (-> uploaded) -> committed -> rolled_back, or to discarded; commit and rollback need exchange.import.commit, other steps exchange.import.run (API roles); a rollback needs a reason; stamps are set from the session only.';

create function exchange.tg_row_inherit()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_status   text;
begin
  if tg_op = 'UPDATE' and (new.batch_id is distinct from old.batch_id or new.row_no is distinct from old.row_no
                           or new.raw is distinct from old.raw) then
    raise exception using errcode = '42501', message = 'exchange: the batch, number and cells of a staged row are fixed';
  end if;
  select b.district_id, b.status into v_district, v_status from exchange.import_batches b where b.id = new.batch_id;
  if not found then
    raise exception using errcode = '23503', message = 'exchange: batch not found';
  end if;
  if tg_op = 'INSERT' and v_status <> 'uploaded' then
    raise exception using errcode = '22023', message = 'exchange: rows are added only while the batch is uploaded';
  end if;
  if v_status in ('committed', 'rolled_back', 'discarded') and current_user in ('authenticated', 'anon') then
    raise exception using errcode = '42501', message = 'exchange: the rows of a closed batch are fixed';
  end if;
  new.district_id := v_district;
  return new;
end;
$$;

comment on function exchange.tg_row_inherit() is 'BEFORE INSERT/UPDATE on exchange.import_rows: district from the batch; batch, row number and raw cells fixed; rows are added only to an uploaded batch; API roles cannot change rows of a committed, rolled back or discarded batch (the target commit and rollback functions record their results as the function owner).';

revoke execute on function exchange.tg_batch_guard(), exchange.tg_row_inherit() from public;

-- Triggers (BEFORE order: rules, geography, housekeeping; audit after). Staged rows (work data) carry no audit trigger:
-- every change to registry records is audited on the target table and every batch step on exchange.import_batches.
create trigger external_systems_20_housekeeping before insert or update on exchange.external_systems for each row execute function core.tg_row_housekeeping();
create trigger external_systems_90_audit after insert or update or delete on exchange.external_systems for each row execute function audit.tg_row_change('code', '', '');
create trigger templates_20_housekeeping before insert or update on exchange.templates for each row execute function core.tg_row_housekeeping();
create trigger templates_90_audit after insert or update or delete on exchange.templates for each row execute function audit.tg_row_change('code', '', '');

create trigger import_batches_03_guard before insert or update on exchange.import_batches for each row execute function exchange.tg_batch_guard();
create trigger import_batches_05_geo_path before insert or update on exchange.import_batches for each row execute function geo.tg_set_geo_path();
create trigger import_batches_20_housekeeping before insert or update on exchange.import_batches for each row execute function core.tg_row_housekeeping();
create trigger import_batches_90_audit after insert or update or delete on exchange.import_batches for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger import_rows_03_inherit before insert or update on exchange.import_rows for each row execute function exchange.tg_row_inherit();
create trigger import_rows_05_geo_path before insert or update on exchange.import_rows for each row execute function geo.tg_set_geo_path();
create trigger import_rows_20_housekeeping before insert or update on exchange.import_rows for each row execute function core.tg_row_housekeeping();

-- ---------------------------------------------------------------------------------------------
-- Row level security (no delete policy: batches are discarded or rolled back, never deleted)
-- ---------------------------------------------------------------------------------------------
alter table exchange.external_systems enable row level security;
alter table exchange.templates enable row level security;
alter table exchange.import_batches enable row level security;
alter table exchange.import_rows enable row level security;

create policy external_systems_select on exchange.external_systems for select to authenticated using (authz.is_member());
create policy external_systems_insert on exchange.external_systems for insert to authenticated with check (authz.has_full_control());
create policy external_systems_update on exchange.external_systems for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy templates_select on exchange.templates for select to authenticated using (authz.is_member());
create policy templates_insert on exchange.templates for insert to authenticated with check (authz.has_full_control());
create policy templates_update on exchange.templates for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy import_batches_select on exchange.import_batches for select to authenticated
  using (authz.can('exchange.import.read', district_id, geo_path) or authz.can('exchange.import.run', district_id, geo_path)
         or authz.can('exchange.import.commit', district_id, geo_path));
create policy import_batches_insert on exchange.import_batches for insert to authenticated
  with check (authz.can('exchange.import.run', district_id, geo_path));
create policy import_batches_update on exchange.import_batches for update to authenticated
  using (authz.can('exchange.import.run', district_id, geo_path) or authz.can('exchange.import.commit', district_id, geo_path))
  with check (authz.can('exchange.import.run', district_id, geo_path) or authz.can('exchange.import.commit', district_id, geo_path));

-- Rows are district-wide work data of the batch: the check uses the district (null geography = district-wide scopes).
create policy import_rows_select on exchange.import_rows for select to authenticated
  using (authz.can('exchange.import.read', district_id, null) or authz.can('exchange.import.run', district_id, null)
         or authz.can('exchange.import.commit', district_id, null));
create policy import_rows_insert on exchange.import_rows for insert to authenticated
  with check (authz.can('exchange.import.run', district_id, null));
create policy import_rows_update on exchange.import_rows for update to authenticated
  using (authz.can('exchange.import.run', district_id, null) or authz.can('exchange.import.commit', district_id, null))
  with check (authz.can('exchange.import.run', district_id, null) or authz.can('exchange.import.commit', district_id, null));

grant usage on schema exchange to authenticated, service_role;
grant select, insert, update on exchange.external_systems, exchange.templates, exchange.import_batches, exchange.import_rows to authenticated;
grant all on exchange.external_systems, exchange.templates, exchange.import_batches, exchange.import_rows to service_role;

-- ---------------------------------------------------------------------------------------------
-- Value parsing shared by every template (pure; executable by signed-in users)
-- ---------------------------------------------------------------------------------------------
create function exchange.clean(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$ select nullif(btrim(regexp_replace(coalesce(p_text, ''), '[[:cntrl:]]+', ' ', 'g')), '') $$;

comment on function exchange.clean(text) is 'Cell text without control characters, trimmed; empty becomes null.';

create function exchange.norm_name(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$ select nullif(regexp_replace(lower(coalesce(p_text, '')), '[[:space:].,;:''"`()\[\]{}/\\_&+-]+', '', 'g'), '') $$;

comment on function exchange.norm_name(text) is 'Matching key of a name: lower case without spaces and punctuation ("Sri Lakshmi S.H.G." = "sri lakshmi shg"). The portal mirrors it (apps/portal/src/lib/exchange-file.ts normName) for in-file checks.';

create function exchange.parse_date(p_text text)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := exchange.clean(p_text);
  m text[];
begin
  if v is null then return null; end if;
  m := regexp_match(v, '^(\d{4})-(\d{1,2})-(\d{1,2})$');
  if m is not null then
    return make_date(m[1]::int, m[2]::int, m[3]::int);
  end if;
  m := regexp_match(v, '^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$');
  if m is not null then
    return make_date(m[3]::int, m[2]::int, m[1]::int);
  end if;
  return null;
exception when others then
  return null;
end;
$$;

comment on function exchange.parse_date(text) is 'Date from YYYY-MM-DD or DD/MM/YYYY (also DD-MM-YYYY, DD.MM.YYYY: Indian day-first order); null when empty or not a real date.';

create function exchange.parse_int(p_text text)
returns bigint
language sql
immutable
set search_path = ''
as $$
  select case when v ~ '^[0-9]{1,12}$' then v::bigint end
    from (select regexp_replace(coalesce(exchange.clean(p_text), ''), '[ ,]', '', 'g') as v) x;
$$;

comment on function exchange.parse_int(text) is 'Whole number >= 0 from cell text (spaces and thousands separators ignored); null when not a whole number.';

create function exchange.parse_decimal(p_text text)
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case when v ~ '^[0-9]{1,14}(\.[0-9]{1,4})?$' then v::numeric end
    from (select regexp_replace(coalesce(exchange.clean(p_text), ''), '[ ,]', '', 'g') as v) x;
$$;

comment on function exchange.parse_decimal(text) is 'Number >= 0 with up to 4 decimals from cell text (spaces and thousands separators ignored); null otherwise.';

-- Applies the batch mapping to every row: mapped values normalised by column type, and generic errors
-- (required, too_long, date, integer, decimal, choice, range). Target functions add their own checks.
create function exchange.apply_mapping(p_batch_id uuid)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype;
  v_cols  jsonb;
begin
  select * into v_batch from exchange.import_batches b where b.id = p_batch_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  select t.columns into v_cols from exchange.templates t where t.code = v_batch.template_code;

  update exchange.import_rows r
     set mapped = m.mapped, errors = m.errors, match_kind = null, match_target_id = null, match_row_version = null,
         match_label = null, candidates = '[]'::jsonb, changes = '[]'::jsonb, action = null, decision = null,
         geo_unit_id = null
    from (
      select r2.id,
             coalesce(jsonb_object_agg(c.key, c.val) filter (where c.val is not null), '{}'::jsonb) as mapped,
             coalesce(jsonb_agg(jsonb_build_object('column', c.key, 'code', c.err) order by c.ord) filter (where c.err is not null), '[]'::jsonb) as errors
        from exchange.import_rows r2
        cross join lateral (
          select col ->> 'key' as key, ord,
                 case when cell is null then null
                      when col ->> 'type' = 'date' then exchange.parse_date(cell)::text
                      when col ->> 'type' = 'integer' then exchange.parse_int(cell)::text
                      when col ->> 'type' = 'decimal' then exchange.parse_decimal(cell)::text
                      when col ->> 'type' = 'choice' then (
                        select ch from jsonb_array_elements_text(col -> 'choices') ch
                         where lower(ch) = lower(replace(cell, ' ', '_')) limit 1)
                      else cell end as val,
                 case when cell is null and coalesce((col ->> 'required')::boolean, false) then 'required'
                      when cell is null then null
                      when length(cell) > coalesce((col ->> 'max')::int, 200) then 'too_long'
                      when col ->> 'type' = 'date' and exchange.parse_date(cell) is null then 'date'
                      when col ->> 'type' = 'integer' and exchange.parse_int(cell) is null then 'integer'
                      when col ->> 'type' = 'integer' and col ? 'max_value' and exchange.parse_int(cell) > (col ->> 'max_value')::bigint then 'range'
                      when col ->> 'type' = 'decimal' and exchange.parse_decimal(cell) is null then 'decimal'
                      when col ->> 'type' = 'choice' and not exists (
                        select 1 from jsonb_array_elements_text(col -> 'choices') ch where lower(ch) = lower(replace(cell, ' ', '_'))) then 'choice'
                  end as err
            from jsonb_array_elements(v_cols) with ordinality as cols(col, ord)
            cross join lateral (
              select exchange.clean(r2.raw ->> (v_batch.mapping ->> (col ->> 'key'))) as cell
            ) x
        ) c
       where r2.batch_id = p_batch_id
       group by r2.id
    ) m
   where r.id = m.id;
end;
$$;

comment on function exchange.apply_mapping(uuid) is 'Security invoker. Maps every staged row of a batch through its mapping (template column -> file header), normalises values by column type (dates YYYY-MM-DD, numbers without separators, choice codes) and records generic errors: required, too_long, date, integer, range, decimal, choice. Resets matches, actions and decisions.';

revoke execute on function exchange.valid_columns(jsonb), exchange.clean(text), exchange.norm_name(text), exchange.parse_date(text),
  exchange.parse_int(text), exchange.parse_decimal(text), exchange.apply_mapping(uuid) from public;
grant execute on function exchange.valid_columns(jsonb), exchange.clean(text), exchange.norm_name(text), exchange.parse_date(text),
  exchange.parse_int(text), exchange.parse_decimal(text), exchange.apply_mapping(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- External systems (platform configuration; labels only, no claim about their content)
-- ---------------------------------------------------------------------------------------------
insert into exchange.external_systems (code, name_en, name_te, exchange_mode, description_en, description_te, sort_order) values
  ('serp_mis_export', 'SERP MIS export', 'సెర్ప్ MIS ఎగుమతి', 'file_upload',
   'A spreadsheet exported from the SERP MIS and supplied by SERP for this district. Upload it as it was received.',
   'సెర్ప్ ఈ జిల్లా కోసం అందించిన, సెర్ప్ MIS నుండి ఎగుమతి చేసిన స్ప్రెడ్‌షీట్. వచ్చినట్లే అప్‌లోడ్ చేయండి.', 10),
  ('district_register', 'District register', 'జిల్లా రిజిస్టర్', 'file_upload',
   'A register kept by the DRDA (for example a mandal-wise spreadsheet).',
   'డీఆర్‌డీఏ నిర్వహించే రిజిస్టర్ (ఉదాహరణకు మండలాల వారీ స్ప్రెడ్‌షీట్).', 20)
on conflict (code) do nothing;

-- Standard column comments of the district tables (DATABASE_DESIGN §2).
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['exchange.external_systems', 'exchange.templates', 'exchange.import_batches', 'exchange.import_rows'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id.'),
          ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
          ('geo_unit_id', 'Lowest applicable geography (geo.geo_units.id) in the same district; null = district level.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS. Null = district level.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08). Work data of the import pipeline stays reported.'),
          ('data_class', 'Data classification (internal: staff only).'),
          ('source_system', 'Origin of the row: portal.'),
          ('source_record_id', 'Id in the source system, when imported.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (not used for the pipeline''s own rows).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for system processes.'),
          ('updated_at', 'When the row was last changed.'),
          ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
          ('row_version', 'Optimistic-locking counter, incremented on every update.'),
          ('deleted_at', 'Soft-delete time; hard delete only via an approved purge.')
        ) as v(col, txt) on v.col = c.column_name
       where c.table_schema = split_part(v_table, '.', 1)
         and c.table_name = split_part(v_table, '.', 2)
         and col_description(format('%I.%I', split_part(v_table, '.', 1), split_part(v_table, '.', 2))::regclass, c.ordinal_position::int) is null
    loop
      execute format('comment on column %I.%I.%I is %L',
                     split_part(v_table, '.', 1), split_part(v_table, '.', 2), v_col.column_name, v_col.txt);
    end loop;
  end loop;
end $$;
