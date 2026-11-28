-- Module: platform-control · The recycle bin (DATABASE_DESIGN §11.2; PLATFORM_CONTROL_INTEGRATIONS_AI §1.1 "Recycle bin";
-- ROLE_PERMISSION_MATRIX §3 "Platform control"; OPEN_DECISIONS #387-#393).
--
-- Design (as migrated): a REGISTRY plus functions, not a copy table. The soft-deleted row itself (deleted_at set) is the bin
-- entry, so there is one source of truth, the owning table's RLS decides who sees it, and rows soft-deleted before this
-- release appear without a backfill. core.recycle_bin (sketched in §13) is therefore not created (#387).
--   * config.recycle_bin_tables: which tables the bin lists, as DATA (CLAUDE.md principle 4): the table, the module, the
--     permission a restore needs on the row, the title / detail columns shown and the purge order. The Super Admin writes it;
--     a trigger checks every named table and column against the catalogue.
--   * portal.recycle_items / recycle_counts: security invoker; one UNION over the registered tables, so each table's own
--     select policy decides every row. Keyset pagination on (deleted_at, id).
--   * portal.recycle_restore: security invoker; needs core.recycle.restore in the district (with the delegated capability
--     recycle_bin.restore) AND the registry's restore permission on the row; clears deleted_at with an ordinary UPDATE, so
--     the owning table's update policy and its workflow / trust guards run as for any edit (an approved product stays
--     locked, a restored lot or CHC entry comes back unchecked). A linked record that is itself deleted, or a live record
--     with the same code, refuses the restore with a plain message. Audited ('recycle_restored', with the reason).
--   * core.recycle_purge (Super Admin only, typed confirmation) and core.recycle_purge_due (the daily job): hard delete
--     after core.settings recycle_bin.retention_days. A purge never cascades: while ANY row of any table still refers to the
--     record through a foreign key (whatever its ON DELETE rule), the purge is refused (manual) or the row is kept (job).
--   * portal.product_delete: "Delete" for a draft or withdrawn product (Website Manager), a soft delete into the bin.
-- Additive only: one new table, new functions, catalogue rows. No existing function or table changes.

-- ---------------------------------------------------------------------------------------------
-- 1. Registry of restorable tables
-- ---------------------------------------------------------------------------------------------
create table config.recycle_bin_tables (
  table_name         text primary key check (table_name ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$'),
  module_key         text not null check (module_key ~ '^[a-z][a-z0-9-]*$'),
  name_en            text not null check (length(btrim(name_en)) between 1 and 120),
  name_te            text check (name_te is null or length(name_te) <= 240),
  restore_permission text not null check (restore_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  title_column       text not null check (title_column ~ '^[a-z][a-z0-9_]*$'),
  title_te_column    text check (title_te_column is null or title_te_column ~ '^[a-z][a-z0-9_]*$'),
  detail_columns     text[] not null default '{}'::text[] check (cardinality(detail_columns) <= 6),
  purge_order        integer not null default 100 check (purge_order between 0 and 9999),
  enabled            boolean not null default true,
  sort_order         integer not null default 100,
  record_status      text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system      text not null default 'platform',
  source_record_id   text,
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz
);

comment on table config.recycle_bin_tables is 'Recycle bin registry (DATABASE_DESIGN §11.2): the tables whose soft-deleted rows the recycle bin lists, restores and purges, with the permission a restore needs and the columns shown. Configuration, not code. Platform table; members read, the Super Admin writes.';
comment on column config.recycle_bin_tables.table_name is 'schema.table of a district table with the standard columns (id, district_id, geo_path, deleted_at); checked against the catalogue by trigger.';
comment on column config.recycle_bin_tables.module_key is 'Module that owns the table (core.modules.key).';
comment on column config.recycle_bin_tables.name_en is 'What one row is, as shown in the recycle bin (English), e.g. Product.';
comment on column config.recycle_bin_tables.name_te is 'The same in Telugu (working translation pending review); null = the English name.';
comment on column config.recycle_bin_tables.restore_permission is 'Permission (iam.permissions.code) the restorer needs over the row (district and geography), in addition to core.recycle.restore; usually the module''s update permission.';
comment on column config.recycle_bin_tables.title_column is 'Column shown as the row''s title (English or the only title).';
comment on column config.recycle_bin_tables.title_te_column is 'Column with the Telugu title, when the table has one; null = none.';
comment on column config.recycle_bin_tables.detail_columns is 'Up to six further columns shown on the card (e.g. status, category). Never sensitive columns.';
comment on column config.recycle_bin_tables.purge_order is 'Order of the retention purge (lower first): children before their parents, so a parent is not kept only because its deleted children were purged later.';
comment on column config.recycle_bin_tables.enabled is 'False = the table''s deleted rows are neither listed nor purged (they stay soft-deleted).';
comment on column config.recycle_bin_tables.sort_order is 'Display order of the type filter.';
comment on column config.recycle_bin_tables.record_status is 'active | inactive | merged | deleted.';
comment on column config.recycle_bin_tables.source_system is 'Origin of the row: platform (migrations) unless added later.';
comment on column config.recycle_bin_tables.source_record_id is 'Id in the source, when imported.';
comment on column config.recycle_bin_tables.created_at is 'When the row was created.';
comment on column config.recycle_bin_tables.created_by is 'auth.users id that created the row; null for migrations and system processes.';
comment on column config.recycle_bin_tables.updated_at is 'When the row was last changed.';
comment on column config.recycle_bin_tables.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column config.recycle_bin_tables.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.recycle_bin_tables.deleted_at is 'Soft-delete time; a deleted registry row stops listing and purging that table.';

create unique index recycle_bin_tables_source_idx on config.recycle_bin_tables (source_system, source_record_id) where source_record_id is not null;

-- Every named table and column must exist (the functions below build SQL from these names with %I quoting).
create function config.tg_recycle_bin_table_check()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rel  regclass := to_regclass(new.table_name);
  v_col  text;
  v_need text[] := array['id', 'district_id', 'geo_path', 'deleted_at', new.title_column]
                   || case when new.title_te_column is null then '{}'::text[] else array[new.title_te_column] end
                   || new.detail_columns;
begin
  if v_rel is null or (select c.relkind from pg_catalog.pg_class c where c.oid = v_rel) not in ('r', 'p') then
    raise exception using errcode = '23514', message = 'recycle bin: ' || new.table_name || ' is not a table';
  end if;
  foreach v_col in array v_need loop
    if v_col !~ '^[a-z][a-z0-9_]*$' or not exists (
         select 1 from pg_catalog.pg_attribute a where a.attrelid = v_rel and a.attname = v_col and a.attnum > 0 and not a.attisdropped) then
      raise exception using errcode = '23514', message = 'recycle bin: ' || new.table_name || ' has no column ' || coalesce(v_col, '(null)');
    end if;
  end loop;
  if (select t.typname from pg_catalog.pg_attribute a join pg_catalog.pg_type t on t.oid = a.atttypid
       where a.attrelid = v_rel and a.attname = 'id') <> 'uuid' then
    raise exception using errcode = '23514', message = 'recycle bin: ' || new.table_name || '.id must be a uuid';
  end if;
  return new;
end;
$$;

comment on function config.tg_recycle_bin_table_check() is 'BEFORE INSERT/UPDATE on config.recycle_bin_tables: the table exists and has id (uuid), district_id, geo_path, deleted_at and every title / detail column named (23514 otherwise).';
revoke execute on function config.tg_recycle_bin_table_check() from public;

create trigger recycle_bin_tables_05_check before insert or update on config.recycle_bin_tables
  for each row execute function config.tg_recycle_bin_table_check();
create trigger recycle_bin_tables_10_housekeeping before insert or update on config.recycle_bin_tables
  for each row execute function core.tg_row_housekeeping();
create trigger recycle_bin_tables_90_audit after insert or update or delete on config.recycle_bin_tables
  for each row execute function audit.tg_row_change('table_name', '', '');

alter table config.recycle_bin_tables enable row level security;
create policy recycle_bin_tables_select on config.recycle_bin_tables for select to authenticated using (authz.is_member());
create policy recycle_bin_tables_insert on config.recycle_bin_tables for insert to authenticated with check (authz.has_full_control());
create policy recycle_bin_tables_update on config.recycle_bin_tables for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

grant select, insert, update on config.recycle_bin_tables to authenticated;
grant all on config.recycle_bin_tables to service_role;

-- The first registered tables: those whose module already soft-deletes from the portal (or does from this release on).
insert into config.recycle_bin_tables (table_name, module_key, name_en, name_te, restore_permission, title_column, title_te_column,
                                       detail_columns, purge_order, sort_order)
values
  ('content.products', 'content', 'Product', 'ఉత్పత్తి', 'content.page.update', 'name_en', 'name_te', array['status', 'category'], 100, 10),
  ('mkt.lots', 'market', 'Buyer lot', 'కొనుగోలుదారు లాట్', 'mkt.lot.update', 'code', null, array['status', 'variety', 'season_year'], 100, 20),
  ('chc.bookings', 'chc', 'CHC hire entry', 'CHC అద్దె నమోదు', 'chc.centre.update', 'hire_date', null, array['charge_unit', 'quantity', 'charges'], 10, 30),
  ('chc.equipment', 'chc', 'CHC equipment', 'CHC పరికరం', 'chc.centre.update', 'label', null, array['equipment_type', 'make', 'model'], 50, 40),
  ('ifc.achievements', 'ifc', 'IFC achievement', 'IFC సాధన', 'ifc.cluster.update', 'achieved_on', null, array['value', 'trust_level'], 10, 50)
on conflict (table_name) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 2. Settings catalogue entry and the delegable capability
-- ---------------------------------------------------------------------------------------------
insert into config.setting_definitions (key, module_key, sort_order, value_type, allowed_values, min_value, max_value, max_length,
  nullable, unit_en, unit_te, district_override, district_permission, editable_in_portal, label_en, label_te, help_en, help_te, source_note_en)
values ('recycle_bin.retention_days', 'platform-control', 10, 'integer', null, 7, 365, null, false, 'days', 'రోజులు',
        false, null, true,
        'Recycle bin: days before permanent deletion', 'రీసైకిల్ బిన్: శాశ్వత తొలగింపుకు ముందు రోజులు',
        'Days a deleted record stays in the recycle bin, where it can be restored, before the daily job deletes it permanently. A record other records still refer to is kept.',
        'తొలగించిన రికార్డ్ రీసైకిల్ బిన్‌లో ఎన్ని రోజులు ఉంటుంది (తిరిగి తీసుకురావచ్చు), ఆ తర్వాత రోజువారీ జాబ్ శాశ్వతంగా తొలగిస్తుంది. ఇతర రికార్డ్‌లు ఇంకా సూచిస్తున్న రికార్డ్ ఉంచబడుతుంది.',
        'PLATFORM_CONTROL_INTEGRATIONS_AI §1.1; DATABASE_DESIGN §11.2; OPEN_DECISIONS #390')
on conflict (key) do nothing;

insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en)
values ('recycle_bin.restore', 'platform-control', 30, 'Restore deleted records from the recycle bin', 'రీసైకిల్ బిన్ నుండి తొలగించిన రికార్డ్‌లను తిరిగి తీసుకురావడం',
        'With core.recycle.restore and the record''s own update permission: restore soft-deleted records of the district (DATABASE_DESIGN §11.2). Permanent deletion stays with the Super Admin.')
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- 3. Helpers (schemas core / config; not exposed)
-- ---------------------------------------------------------------------------------------------
create function core.recycle_retention_days(p_district_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select greatest(coalesce(
    case when jsonb_typeof(core.setting('recycle_bin.retention_days', p_district_id)) = 'number'
         then (core.setting('recycle_bin.retention_days', p_district_id) #>> '{}')::numeric::integer end, 30), 1);
$$;

comment on function core.recycle_retention_days(uuid) is 'Days a deleted record stays restorable (core.settings recycle_bin.retention_days for the district, else the platform default; 30 when unset).';

-- The SQL of the bin: one SELECT per registered table, glued with UNION ALL. Names come from the checked registry and are
-- quoted with %I / %L; values are bound by the caller ($1 = district id).
create function core.recycle_union_sql(p_table text)
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  r       config.recycle_bin_tables%rowtype;
  v_parts text[] := '{}'::text[];
  v_det   text;
begin
  for r in
    select * from config.recycle_bin_tables x
     where x.enabled and x.deleted_at is null and x.record_status = 'active' and (p_table is null or x.table_name = p_table)
     order by x.sort_order, x.table_name
  loop
    select coalesce('jsonb_build_object(' || string_agg(format('%L, t.%I::text', c, c), ', ' order by o) || ')', '''{}''::jsonb')
      into v_det from unnest(r.detail_columns) with ordinality as u(c, o);
    v_parts := v_parts || format(
      'select %L::text as table_name, t.id, t.district_id, t.geo_path, t.%I::text as title, %s as title_te, %s as details, '
      || 't.deleted_at, t.updated_by as deleted_by, authz.can(%L, t.district_id, t.geo_path) as may_restore '
      || 'from %I.%I t where t.district_id = $1 and t.deleted_at is not null',
      r.table_name, r.title_column,
      case when r.title_te_column is null then 'null::text' else format('t.%I::text', r.title_te_column) end,
      v_det, r.restore_permission, split_part(r.table_name, '.', 1), split_part(r.table_name, '.', 2));
  end loop;
  if cardinality(v_parts) = 0 then
    return null;
  end if;
  return array_to_string(v_parts, ' union all ');
end;
$$;

comment on function core.recycle_union_sql(text) is 'The UNION ALL of one SELECT per enabled registered table (or one table) over its soft-deleted rows of district $1: table, id, district, geo_path, title, Telugu title, detail columns as jsonb, deleted_at, deleted_by (updated_by of the deleting update) and whether the caller holds the restore permission over the row. Security invoker: run by the security-invoker portal functions, so every table''s RLS applies. Identifiers from the checked registry, quoted.';

-- A row that an import rollback removed belongs to that batch's history: restoring it would contradict the batch (rolled back).
create function core.recycle_rolled_back_import(p_table text, p_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_rel regclass := to_regclass(p_table);
  v_hit boolean;
begin
  if v_rel is null or not exists (select 1 from pg_catalog.pg_attribute a
                                   where a.attrelid = v_rel and a.attname = 'import_batch_id' and a.attnum > 0 and not a.attisdropped) then
    return false;
  end if;
  execute format('select exists (select 1 from %s t join exchange.import_batches b on b.id = t.import_batch_id '
                 || 'where t.id = $1 and b.status = ''rolled_back'')', v_rel)
    into v_hit using p_id;
  return coalesce(v_hit, false);
end;
$$;

comment on function core.recycle_rolled_back_import(text, uuid) is 'True when the row was loaded by an import batch that has since been rolled back (exchange.import_batches.status rolled_back): such a row is not restored from the recycle bin (import it again instead). Security definer (the batch may be outside the caller''s view).';

-- A linked record (foreign key from this row) that is itself soft-deleted: restoring would make a live row point at a deleted one.
create function core.recycle_deleted_parent(p_table text, p_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_rel regclass := to_regclass(p_table);
  fk    record;
  v_hit boolean;
begin
  if v_rel is null then
    return null;
  end if;
  for fk in
    select c.confrelid::regclass as parent, a.attname as col, pa.attname as parent_col
      from pg_catalog.pg_constraint c
      join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      join pg_catalog.pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = c.confkey[1]
     where c.contype = 'f' and c.conrelid = v_rel and cardinality(c.conkey) = 1
       and a.attname not in ('created_by', 'updated_by', 'import_batch_id')
       and exists (select 1 from pg_catalog.pg_attribute d where d.attrelid = c.confrelid and d.attname = 'deleted_at' and not d.attisdropped)
  loop
    execute format('select exists (select 1 from %s c join %s p on p.%I = c.%I where c.id = $1 and p.deleted_at is not null)',
                   v_rel, fk.parent, fk.parent_col, fk.col)
      into v_hit using p_id;
    if v_hit then
      return fk.parent::text;
    end if;
  end loop;
  return null;
end;
$$;

comment on function core.recycle_deleted_parent(text, uuid) is 'The first table a row refers to (single-column foreign key, not the created_by / updated_by / import_batch_id stamps) whose referenced row is soft-deleted; null when none. Security definer (the linked row may be outside the caller''s view; only its table name is returned).';

-- Hard delete of one soft-deleted row, refusing while anything refers to it. Internal: callers check who may purge.
create function core.recycle_purge_row(p_table text, p_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_rel     regclass;
  v_found   boolean;
  v_deleted timestamptz;
  fk        record;
  v_n       bigint;
begin
  if not exists (select 1 from config.recycle_bin_tables r where r.table_name = p_table and r.deleted_at is null) then
    return 'unregistered';
  end if;
  v_rel := to_regclass(p_table);
  execute format('select true, t.deleted_at from %s t where t.id = $1 for update', v_rel) into v_found, v_deleted using p_id;
  if v_found is null then
    return 'missing';
  end if;
  if v_deleted is null then
    return 'live';
  end if;
  for fk in
    select c.conrelid::regclass as child, a.attname as col
      from pg_catalog.pg_constraint c
      join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
     where c.contype = 'f' and c.confrelid = v_rel and cardinality(c.conkey) = 1
     order by c.conrelid::regclass::text, a.attname
  loop
    execute format('select count(*) from %s x where x.%I = $1', fk.child, fk.col) into v_n using p_id;
    if v_n > 0 then
      return 'blocked:' || fk.child::text || ':' || v_n::text;
    end if;
  end loop;
  execute format('delete from %s t where t.id = $1 and t.deleted_at is not null', v_rel) using p_id;
  return 'purged';
end;
$$;

comment on function core.recycle_purge_row(text, uuid) is 'Internal (no user grant): permanently deletes one soft-deleted row of a registered table. Returns purged, missing, live (not deleted), unregistered, or blocked:<table>:<n> while n rows of <table> refer to it through any single-column foreign key (never cascades, whatever the ON DELETE rule). The audit trigger keeps the full row of the delete.';

-- ---------------------------------------------------------------------------------------------
-- 4. Purge: by the Super Admin (typed confirmation) and by the daily job
-- ---------------------------------------------------------------------------------------------
create function core.recycle_purge(p_district_id uuid, p_table text, p_id uuid, p_confirm text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_result   text;
  v_district uuid;
  v_parts    text[];
begin
  if not authz.has_full_control() then
    raise exception using errcode = '42501', message = 'recycle: only the Super Admin deletes records permanently';
  end if;
  if p_id is null or btrim(coalesce(p_confirm, '')) <> left(p_id::text, 8) then
    raise exception using errcode = '22023', message = 'recycle: type the record code shown to confirm the permanent deletion';
  end if;
  if not exists (select 1 from config.recycle_bin_tables r where r.table_name = p_table and r.deleted_at is null) then
    raise exception using errcode = '22023', message = 'recycle: records of this type are not in the recycle bin';
  end if;
  execute format('select t.district_id from %s t where t.id = $1', to_regclass(p_table)) into v_district using p_id;
  if v_district is null or v_district <> p_district_id then
    raise exception using errcode = 'P0002', message = 'recycle: record not found in this district';
  end if;
  v_result := core.recycle_purge_row(p_table, p_id);
  if v_result = 'live' then
    raise exception using errcode = '22023', message = 'recycle: the record is not in the recycle bin';
  elsif v_result in ('missing', 'unregistered') then
    raise exception using errcode = 'P0002', message = 'recycle: record not found in this district';
  elsif v_result like 'blocked:%' then
    v_parts := string_to_array(v_result, ':');
    raise exception using errcode = '23503',
      message = 'recycle: ' || v_parts[3] || ' record(s) in ' || v_parts[2] || ' still refer to this record; remove or re-link them first',
      detail = v_parts[2];
  end if;
  perform audit.log_event('recycle_purged', p_table, p_id::text, p_district_id, jsonb_build_object('mode', 'manual'));
  return v_result;
end;
$$;

comment on function core.recycle_purge(uuid, text, uuid, text) is 'Super Admin only (42501): permanently deletes one soft-deleted row of a registered table in the district, after the typed confirmation (the first 8 characters of its id, 22023). Refused with 23503 while other rows refer to it (never cascades); 22023 when not deleted; P0002 when not found. Audited (recycle_purged) besides the delete row event.';

create function core.recycle_purge_due(p_now timestamptz default now())
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  r        config.recycle_bin_tables%rowtype;
  v_id     uuid;
  v_status text;
  v_pass   integer := 0;
  v_round  integer;
  v_purged integer := 0;
  v_kept   jsonb := '{}'::jsonb;
  v_result jsonb;
begin
  if auth.uid() is not null and not authz.has_full_control() then
    raise exception using errcode = '42501', message = 'recycle: the purge job runs as the scheduler or the Super Admin';
  end if;
  if p_now is null then
    raise exception using errcode = '22023', message = 'recycle: the purge job needs a time';
  end if;
  -- Children first (purge_order); repeat while a pass still purges, so a parent whose last deleted child went in this run
  -- goes too. Bounded: at most five passes.
  loop
    v_pass := v_pass + 1;
    v_round := 0;
    v_kept := '{}'::jsonb;
    for r in
      select * from config.recycle_bin_tables x
       where x.enabled and x.deleted_at is null and x.record_status = 'active'
       order by x.purge_order, x.table_name
    loop
      for v_id in execute format(
          'select t.id from %s t where t.deleted_at is not null '
          || 'and t.deleted_at < $1 - make_interval(days => core.recycle_retention_days(t.district_id)) order by t.deleted_at, t.id',
          to_regclass(r.table_name)) using p_now
      loop
        v_status := core.recycle_purge_row(r.table_name, v_id);
        if v_status = 'purged' then
          v_round := v_round + 1;
        elsif v_status like 'blocked:%' then
          v_kept := jsonb_set(v_kept, array[r.table_name], to_jsonb(coalesce((v_kept ->> r.table_name)::integer, 0) + 1));
        end if;
      end loop;
    end loop;
    v_purged := v_purged + v_round;
    exit when v_round = 0 or v_pass >= 5;
  end loop;
  v_result := jsonb_build_object('at', p_now, 'purged', v_purged, 'kept', v_kept, 'passes', v_pass);
  if v_purged > 0 or v_kept <> '{}'::jsonb then
    insert into audit.events (actor_user_id, actor_role_keys, district_id, action, entity_type, entity_id, after)
    values (auth.uid(), case when auth.uid() is null then null else iam.role_keys_of(auth.uid()) end, null,
            'recycle_purge_run', 'config.recycle_bin_tables', null, v_result);
  end if;
  return v_result;
end;
$$;

comment on function core.recycle_purge_due(timestamptz) is 'The daily retention job (DATABASE_DESIGN §11.2): permanently deletes every soft-deleted row of the enabled registered tables whose deleted_at is older than recycle_bin.retention_days at p_now, children first; rows other rows still refer to are kept and counted. Idempotent (a second run with the same p_now purges nothing new). Runs with no signed-in user (pg_cron as the owner, service jobs) or as the Super Admin; 42501 otherwise. Writes one recycle_purge_run audit event when it did anything.';

-- ---------------------------------------------------------------------------------------------
-- 5. Portal functions (security invoker)
-- ---------------------------------------------------------------------------------------------
create function portal.recycle_scope(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'restore', coalesce(authz.can_reach('core.recycle.restore', d.id, null) and authz.delegated('recycle_bin.restore', d.id), false),
    'purge', authz.has_full_control(),
    'retention_days', core.recycle_retention_days(d.id))
    from (select portal.audit_district(p_district_code) as id) d;
$$;

comment on function portal.recycle_scope(text) is 'What the caller may do in the recycle bin of a district: restore (core.recycle.restore with the delegated recycle_bin.restore), purge (Super Admin) and the retention in days. Security invoker.';

create function portal.recycle_tables()
returns table (table_name text, module_key text, name_en text, name_te text, sort_order integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.table_name, r.module_key, r.name_en, r.name_te, r.sort_order
    from config.recycle_bin_tables r
   where r.enabled and r.deleted_at is null and r.record_status = 'active'
   order by r.sort_order, r.table_name;
$$;

comment on function portal.recycle_tables() is 'The record types the recycle bin lists (enabled registry rows), in display order. Security invoker (members read the registry).';

create function portal.recycle_items(p_district_code text, p_table text, p_before_at timestamptz, p_before_id uuid, p_limit integer)
returns table (table_name text, id uuid, title text, title_te text, details jsonb, deleted_at timestamptz, deleted_by_name text,
               purge_after timestamptz, can_restore boolean)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.audit_district(p_district_code);
  v_sql      text;
  v_restore  boolean;
  v_days     integer;
begin
  if v_district is null or not authz.can_reach('core.recycle.restore', v_district, null) then
    raise exception using errcode = '42501', message = 'recycle: the recycle bin needs core.recycle.restore for this district';
  end if;
  if (p_before_at is null) <> (p_before_id is null) then
    raise exception using errcode = '22023', message = 'recycle: the page cursor needs both its time and id';
  end if;
  v_sql := core.recycle_union_sql(nullif(btrim(p_table), ''));
  if v_sql is null then
    return;
  end if;
  v_restore := authz.delegated('recycle_bin.restore', v_district);
  v_days := core.recycle_retention_days(v_district);
  return query execute
    'select x.table_name, x.id, x.title, x.title_te, x.details, x.deleted_at, p.full_name, '
    || 'x.deleted_at + make_interval(days => $5), (x.may_restore and $6 and authz.can(''core.recycle.restore'', x.district_id, x.geo_path)) '
    || 'from (' || v_sql || ') x left join iam.profiles p on p.id = x.deleted_by '
    || 'where ($2::timestamptz is null or (x.deleted_at, x.id) < ($2::timestamptz, $3::uuid)) '
    || 'order by x.deleted_at desc, x.id desc limit $4'
    using v_district, p_before_at, p_before_id, least(greatest(coalesce(p_limit, 30), 1), 100), v_days, v_restore;
end;
$$;

comment on function portal.recycle_items(text, text, timestamptz, uuid, integer) is 'One page (at most 100, default 30) of the district''s recycle bin, newest deletion first, keyset after (p_before_at, p_before_id): soft-deleted rows of the registered tables (or one table) that the caller can read under each table''s own RLS, with title, details, who deleted (when the profile is visible), when the retention purge is due and whether the caller may restore it. 42501 without core.recycle.restore. Security invoker.';

create function portal.recycle_counts(p_district_code text)
returns table (table_name text, n bigint)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.audit_district(p_district_code);
  v_sql      text;
begin
  if v_district is null or not authz.can_reach('core.recycle.restore', v_district, null) then
    raise exception using errcode = '42501', message = 'recycle: the recycle bin needs core.recycle.restore for this district';
  end if;
  v_sql := core.recycle_union_sql(null);
  if v_sql is null then
    return;
  end if;
  return query execute 'select x.table_name, count(*) from (' || v_sql || ') x group by x.table_name order by x.table_name'
    using v_district;
end;
$$;

comment on function portal.recycle_counts(text) is 'Number of deleted rows per registered table in the district''s recycle bin that the caller can read (each table''s RLS). Security invoker.';

create function portal.recycle_restore(p_district_code text, p_table text, p_id uuid, p_reason text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := portal.audit_district(p_district_code);
  v_reg      config.recycle_bin_tables%rowtype;
  v_reason   text := nullif(btrim(p_reason), '');
  v_rel      regclass;
  v_row_d    uuid;
  v_row_geo  extensions.ltree;
  v_row_del  timestamptz;
  v_parent   text;
  v_status   boolean;
  v_done     integer;
begin
  if v_district is null then
    raise exception using errcode = 'P0002', message = 'recycle: record not found in your scope';
  end if;
  if v_reason is not null and length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'recycle: the reason is longer than 500 characters';
  end if;
  select * into v_reg from config.recycle_bin_tables r
   where r.table_name = p_table and r.enabled and r.deleted_at is null and r.record_status = 'active';
  if not found then
    raise exception using errcode = '22023', message = 'recycle: records of this type cannot be restored here';
  end if;
  if not (authz.can_reach('core.recycle.restore', v_district, null) and authz.delegated('recycle_bin.restore', v_district)) then
    raise exception using errcode = '42501', message = 'recycle: restoring needs core.recycle.restore, delegated for this district';
  end if;
  v_rel := to_regclass(v_reg.table_name);
  execute format('select t.district_id, t.geo_path, t.deleted_at from %s t where t.id = $1', v_rel) into v_row_d, v_row_geo, v_row_del using p_id;
  if v_row_d is null or v_row_d <> v_district then
    raise exception using errcode = 'P0002', message = 'recycle: record not found in your scope';
  end if;
  if v_row_del is null then
    raise exception using errcode = '22023', message = 'recycle: the record is not in the recycle bin';
  end if;
  if not (authz.can('core.recycle.restore', v_row_d, v_row_geo)
          and authz.can(v_reg.restore_permission, v_row_d, v_row_geo)) then
    raise exception using errcode = '42501', message = 'recycle: restoring this record needs ' || v_reg.restore_permission;
  end if;
  if core.recycle_rolled_back_import(v_reg.table_name, p_id) then
    raise exception using errcode = '22023', message = 'recycle: the record was removed by rolling back its import; import it again instead';
  end if;
  v_parent := core.recycle_deleted_parent(v_reg.table_name, p_id);
  if v_parent is not null then
    raise exception using errcode = '22023', message = 'recycle: a linked record in ' || v_parent || ' is deleted; restore it first',
      detail = v_parent;
  end if;
  v_status := exists (select 1 from pg_catalog.pg_attribute a
                       where a.attrelid = v_rel and a.attname = 'record_status' and a.attnum > 0 and not a.attisdropped);
  begin
    -- An ordinary update: the table's update policy and its workflow / trust guards decide, as for any edit.
    execute format('update %s t set deleted_at = null%s where t.id = $1 and t.deleted_at is not null', v_rel,
                   case when v_status then ', record_status = case when t.record_status = ''deleted'' then ''active'' else t.record_status end'
                        else '' end)
      using p_id;
    get diagnostics v_done = row_count;
  exception when unique_violation then
    raise exception using errcode = '23505', message = 'recycle: a live record already uses the same name or code; change that record first';
  end;
  if v_done = 0 then
    raise exception using errcode = '42501', message = 'recycle: you cannot restore this record';
  end if;
  perform audit.log_event('recycle_restored', v_reg.table_name, p_id::text, v_district, jsonb_build_object('reason', v_reason));
  return v_reg.table_name;
end;
$$;

comment on function portal.recycle_restore(text, text, uuid, text) is 'Restores one soft-deleted row of a registered table (DATABASE_DESIGN §11.2): core.recycle.restore in the district with the delegated recycle_bin.restore (42501), the registry''s restore permission over the row (42501), the row deleted (22023), not removed by an import rollback (22023), no linked record deleted (22023), then an ordinary UPDATE clearing deleted_at (record_status deleted -> active): the table''s RLS and workflow / trust guards decide (their refusal propagates); a live duplicate code = 23505. Writes recycle_restored with the optional reason. Security invoker. Returns the table name.';

create function portal.recycle_purge(p_district_code text, p_table text, p_id uuid, p_confirm text)
returns text
language sql
volatile
security invoker
set search_path = ''
as $$
  select core.recycle_purge(portal.audit_district(p_district_code), p_table, p_id, p_confirm);
$$;

comment on function portal.recycle_purge(text, text, uuid, text) is '"Delete permanently" in the recycle bin: Super Admin only, typed confirmation, refused while other records refer to the row (core.recycle_purge). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- 6. Delete a product (Website Manager): a draft or withdrawn product goes to the recycle bin
-- ---------------------------------------------------------------------------------------------
create function portal.product_delete(p_district_code text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
  v_row      record;
  v_done     integer;
begin
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'website: give a reason (up to 500 characters)';
  end if;
  select x.status, x.district_id, x.geo_path into v_row from content.products x where x.id = p_id and x.deleted_at is null;
  if not found or v_row.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;
  if not authz.can('content.page.update', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'website: you are not allowed to delete this item';
  end if;
  if v_row.status not in ('draft', 'withdrawn') then
    raise exception using errcode = '22023', message = 'website: only a draft or withdrawn item can be deleted';
  end if;
  update content.products x set deleted_at = now() where x.id = p_id and x.deleted_at is null and x.status = v_row.status;
  get diagnostics v_done = row_count;
  if v_done = 0 then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
  perform audit.log_event('content_deleted', 'content.products', p_id::text, v_row.district_id, jsonb_build_object('reason', v_reason));
  return true;
end;
$$;

comment on function portal.product_delete(text, uuid, text) is 'Soft-deletes a draft or withdrawn product into the recycle bin (content.page.update over the row, 42501; other statuses 22023), with a reason written to the audit log (content_deleted). Restored from the recycle bin. Security invoker; the workflow guard applies.';

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  core.recycle_retention_days(uuid), core.recycle_union_sql(text), core.recycle_deleted_parent(text, uuid), core.recycle_rolled_back_import(text, uuid),
  core.recycle_purge_row(text, uuid), core.recycle_purge(uuid, text, uuid, text), core.recycle_purge_due(timestamptz),
  portal.recycle_scope(text), portal.recycle_tables(), portal.recycle_items(text, text, timestamptz, uuid, integer),
  portal.recycle_counts(text), portal.recycle_restore(text, text, uuid, text), portal.recycle_purge(text, text, uuid, text),
  portal.product_delete(text, uuid, text)
  from public;
grant execute on function
  core.recycle_retention_days(uuid), core.recycle_union_sql(text), core.recycle_deleted_parent(text, uuid), core.recycle_rolled_back_import(text, uuid),
  core.recycle_purge(uuid, text, uuid, text), core.recycle_purge_due(timestamptz),
  portal.recycle_scope(text), portal.recycle_tables(), portal.recycle_items(text, text, timestamptz, uuid, integer),
  portal.recycle_counts(text), portal.recycle_restore(text, text, uuid, text), portal.recycle_purge(text, text, uuid, text),
  portal.product_delete(text, uuid, text)
  to authenticated, service_role;
grant execute on function core.recycle_purge_row(text, uuid) to service_role;
