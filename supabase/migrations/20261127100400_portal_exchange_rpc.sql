-- Module: exchange · Staff functions of the Data Exchange Centre (DATABASE_DESIGN §9.1; PORTAL_SCREEN_INVENTORY #18).
-- Every portal.exchange_* function is SECURITY INVOKER (RLS on exchange.* and the batch guard decide). The target work
-- (stage, commit, rollback) is dispatched to the functions the template registers; those check their own permission.
-- The portal parses the file on the server (size and row limits, Zod) and sends the header row and cells as JSON text;
-- nothing in SQL is built from input except the registered function reference (a regprocedure from exchange.templates,
-- which only the Super Admin can write).

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema exchange; not exposed)
-- ---------------------------------------------------------------------------------------------
create function exchange.limit_of(p_key text, p_district_id uuid, p_default integer)
returns integer
language sql
stable
security invoker
set search_path = ''
as $$ select coalesce((core.setting(p_key, p_district_id) #>> '{}')::integer, p_default) $$;

comment on function exchange.limit_of(text, uuid, integer) is 'Integer setting for the import pipeline (exchange.import.max_rows, exchange.import.max_bytes, exchange.commit.self_max_rows): district override, else platform default, else the given default.';

create function exchange.batch_of(p_district_code text, p_batch_id uuid)
returns exchange.import_batches
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v exchange.import_batches%rowtype;
begin
  select b.* into v from exchange.import_batches b join core.districts d on d.id = b.district_id
   where d.code = p_district_code and b.id = p_batch_id and b.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  return v;
end;
$$;

comment on function exchange.batch_of(text, uuid) is 'The batch of a district the caller can see (security invoker: exchange.import_batches RLS); P0002 otherwise.';

create function exchange.dispatch(p_function regprocedure, p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  execute format('select %s($1)', p_function::regproc) into v_result using p_batch_id;
  return coalesce(v_result, '{}'::jsonb);
end;
$$;

comment on function exchange.dispatch(regprocedure, uuid) is 'Calls a template''s registered target function with the batch id (the function reference comes from exchange.templates, never from input; the batch id is a bound parameter).';

revoke execute on function exchange.limit_of(text, uuid, integer), exchange.batch_of(text, uuid), exchange.dispatch(regprocedure, uuid) from public;
grant execute on function exchange.limit_of(text, uuid, integer), exchange.batch_of(text, uuid), exchange.dispatch(regprocedure, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------------------------
create function portal.exchange_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te),
    'can', jsonb_build_object(
      'read', authz.can('exchange.import.read', d.id, null) or authz.can('exchange.import.run', d.id, null) or authz.can('exchange.import.commit', d.id, null),
      'run', authz.can('exchange.import.run', d.id, null),
      'commit', authz.can('exchange.import.commit', d.id, null)),
    'limits', jsonb_build_object(
      'max_rows', exchange.limit_of('exchange.import.max_rows', d.id, 5000),
      'max_bytes', exchange.limit_of('exchange.import.max_bytes', d.id, 5242880),
      'self_max_rows', exchange.limit_of('exchange.commit.self_max_rows', d.id, 200)),
    'counts', coalesce((select jsonb_object_agg(c.status, c.n) from (
                          select b.status, count(*) as n from exchange.import_batches b
                           where b.district_id = d.id and b.deleted_at is null group by b.status) c), '{}'::jsonb)
  )
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.exchange_overview(text) is 'Data Exchange Centre header of a district (security invoker): what the caller may do district-wide (read, run, commit), the configured limits (rows and bytes per file, rows the uploader may commit alone) and batches per status. null = district not visible.';

create function portal.exchange_templates(p_district_code text)
returns table (code text, module_key text, target text, name_en text, name_te text, description_en text, description_te text,
               columns jsonb, params jsonb, sort_order integer, usable boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select t.code, t.module_key, t.target, t.name_en, t.name_te, t.description_en, t.description_te, t.columns, t.params, t.sort_order,
         authz.can(t.read_permission, d.id, null)
    from exchange.templates t
    join core.districts d on d.code = p_district_code and d.deleted_at is null
   where t.record_status = 'active' and t.deleted_at is null
   order by t.sort_order, t.code;
$$;

comment on function portal.exchange_templates(text) is 'Active import templates with their column dictionaries; usable = the caller holds the template''s read permission district-wide. Security invoker.';

create function portal.exchange_sources()
returns table (code text, name_en text, name_te text, exchange_mode text, description_en text, description_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select x.code, x.name_en, x.name_te, x.exchange_mode, x.description_en, x.description_te
    from exchange.external_systems x
   where x.record_status = 'active' and x.deleted_at is null
   order by x.sort_order, x.code;
$$;

comment on function portal.exchange_sources() is 'Active external systems a file can come from. Security invoker (members only).';

create function portal.exchange_batches(p_district_code text, p_id uuid)
returns table (id uuid, template_code text, template_name_en text, template_name_te text, external_system text, source_name_en text,
               source_name_te text, file_name text, file_kind text, file_sha256 text, file_bytes integer, sheet_name text, headers jsonb,
               mapping jsonb, status text, row_count integer, counts jsonb, created_at timestamptz, created_by_name text,
               own_batch boolean, staged_at timestamptz, staged_by_name text, committed_at timestamptz, committed_by_name text,
               rolled_back_at timestamptz, rolled_back_by_name text, rollback_reason text, discarded_at timestamptz, row_version integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select b.id, b.template_code, t.name_en, t.name_te, b.external_system, x.name_en, x.name_te, b.file_name, b.file_kind, b.file_sha256,
         b.file_bytes, b.sheet_name, b.headers, b.mapping, b.status, b.row_count, b.counts, b.created_at,
         (select p.full_name from iam.profiles p where p.id = b.created_by), b.created_by is not distinct from auth.uid(),
         b.staged_at, (select p.full_name from iam.profiles p where p.id = b.staged_by),
         b.committed_at, (select p.full_name from iam.profiles p where p.id = b.committed_by),
         b.rolled_back_at, (select p.full_name from iam.profiles p where p.id = b.rolled_back_by), b.rollback_reason,
         b.discarded_at, b.row_version
    from exchange.import_batches b
    join core.districts d on d.id = b.district_id
    join exchange.templates t on t.code = b.template_code
    join exchange.external_systems x on x.code = b.external_system
   where d.code = p_district_code and b.deleted_at is null and (p_id is null or b.id = p_id)
   order by b.created_at desc
   limit 200;
$$;

comment on function portal.exchange_batches(text, uuid) is 'Batch history of a district (id null = latest 200) or one batch: template, source, file, status, counts and who uploaded, validated, committed or rolled it back (names as iam.profiles RLS allows). Security invoker.';

create function portal.exchange_rows(p_district_code text, p_batch_id uuid, p_action text, p_limit integer, p_offset integer)
returns table (id uuid, row_no integer, raw jsonb, mapped jsonb, errors jsonb, match_kind text, match_target_id uuid, match_label text,
               candidates jsonb, changes jsonb, action text, decision text, committed_action text, target_id uuid, total_count bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.id, r.row_no, r.raw, r.mapped - '_geo_unit_id' - '_parent_id' - '_parent_kind', r.errors, r.match_kind, r.match_target_id,
         r.match_label, r.candidates, r.changes, r.action, r.decision, r.committed_action, r.target_id, count(*) over ()
    from exchange.import_rows r
    join exchange.import_batches b on b.id = r.batch_id
    join core.districts d on d.id = b.district_id
   where d.code = p_district_code and r.batch_id = p_batch_id and r.deleted_at is null
     and (p_action is null or r.action = p_action or (p_action = 'undecided' and r.action = 'conflict' and r.decision is null))
   order by r.row_no
   limit least(greatest(coalesce(p_limit, 100), 1), 5000) offset greatest(coalesce(p_offset, 0), 0);
$$;

comment on function portal.exchange_rows(text, uuid, text, integer, integer) is 'Staged rows of a batch (optionally only one action, or undecided conflicts): cells, mapped values, errors, match, proposed changes, decision and result. Limit 1-5000 (default 100). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Writes
-- ---------------------------------------------------------------------------------------------
create function portal.exchange_upload(
  p_district_code text, p_template_code text, p_external_system text, p_file_name text, p_file_kind text, p_file_sha256 text,
  p_file_bytes integer, p_sheet_name text, p_headers text, p_rows text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid;
  v_headers  jsonb;
  v_rows     jsonb;
  v_id       uuid;
  v_max_rows integer;
  v_max_bytes integer;
begin
  select d.id into v_district from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_district is null then
    raise exception using errcode = '42501', message = 'exchange: district not found in your scope';
  end if;
  if not authz.can('exchange.import.run', v_district, null) then
    raise exception using errcode = '42501', message = 'exchange: uploading needs exchange.import.run';
  end if;
  if not exists (select 1 from exchange.templates t where t.code = p_template_code and t.record_status = 'active' and t.deleted_at is null
                    and authz.can(t.read_permission, v_district, null)) then
    raise exception using errcode = '22023', message = 'exchange: the template is not available';
  end if;
  v_max_rows := exchange.limit_of('exchange.import.max_rows', v_district, 5000);
  v_max_bytes := exchange.limit_of('exchange.import.max_bytes', v_district, 5242880);
  if p_file_bytes is null or p_file_bytes < 1 or p_file_bytes > v_max_bytes then
    raise exception using errcode = '22023', message = 'exchange: the file is empty or too large';
  end if;
  begin
    v_headers := p_headers::jsonb;
    v_rows := p_rows::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'exchange: the file content is not valid';
  end;
  if jsonb_typeof(v_headers) <> 'array' or jsonb_array_length(v_headers) not between 1 and 100
     or exists (select 1 from jsonb_array_elements(v_headers) h where jsonb_typeof(h) <> 'string' or btrim(h #>> '{}') = '' or length(h #>> '{}') > 200)
     or (select count(distinct lower(btrim(h))) from jsonb_array_elements_text(v_headers) h) <> jsonb_array_length(v_headers) then
    raise exception using errcode = '22023', message = 'exchange: the header row needs 1-100 distinct, non-empty column names';
  end if;
  if jsonb_typeof(v_rows) <> 'array' or jsonb_array_length(v_rows) = 0 then
    raise exception using errcode = '22023', message = 'exchange: the file has no data rows';
  end if;
  if jsonb_array_length(v_rows) > v_max_rows then
    raise exception using errcode = '22023', message = format('exchange: the file has more than %s data rows', v_max_rows);
  end if;
  if exists (select 1 from jsonb_array_elements(v_rows) r
              where jsonb_typeof(r) <> 'array' or jsonb_array_length(r) > jsonb_array_length(v_headers)
                 or exists (select 1 from jsonb_array_elements(r) c where jsonb_typeof(c) not in ('string', 'null') or length(c #>> '{}') > 1000)) then
    raise exception using errcode = '22023', message = 'exchange: every row is a list of text cells (at most 1000 characters each), no longer than the header';
  end if;

  insert into exchange.import_batches as b (district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes,
                                            sheet_name, headers, row_count)
  values (v_district, p_template_code, p_external_system, btrim(p_file_name), p_file_kind, lower(p_file_sha256), p_file_bytes,
          nullif(btrim(p_sheet_name), ''), v_headers, jsonb_array_length(v_rows))
  returning b.id into v_id;

  insert into exchange.import_rows (batch_id, district_id, row_no, raw)
  select v_id, v_district, r.ord::integer,
         coalesce((select jsonb_object_agg(h.name, c.cell) from jsonb_array_elements_text(v_headers) with ordinality as h(name, i)
                     join jsonb_array_elements(r.cells) with ordinality as c(cell, j) on c.j = h.i
                    where jsonb_typeof(c.cell) = 'string' and btrim(c.cell #>> '{}') <> ''), '{}'::jsonb)
    from jsonb_array_elements(v_rows) with ordinality as r(cells, ord);
  return v_id;
end;
$$;

comment on function portal.exchange_upload(text, text, text, text, text, text, integer, text, text, text) is 'Starts a batch from a file the portal parsed on the server: template (active, usable by the caller), external system, file name, kind (xlsx|csv), SHA-256, size, sheet, the header row (JSON array of 1-100 distinct names) and the data rows (JSON array of arrays of text cells). Limits from core.settings (exchange.import.max_rows, exchange.import.max_bytes). Needs exchange.import.run. Returns the batch id (status uploaded). Security invoker.';

create function portal.exchange_map(p_district_code text, p_batch_id uuid, p_mapping text)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch   exchange.import_batches%rowtype := exchange.batch_of(p_district_code, p_batch_id);
  v_tpl     exchange.templates%rowtype;
  v_mapping jsonb;
  v_counts  jsonb;
begin
  if v_batch.status not in ('uploaded', 'validated') then
    raise exception using errcode = '22023', message = 'exchange: only an uploaded or validated batch can be mapped';
  end if;
  select * into v_tpl from exchange.templates t where t.code = v_batch.template_code;
  begin
    v_mapping := coalesce(nullif(btrim(p_mapping), ''), '{}')::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'exchange: the mapping is not valid';
  end;
  if jsonb_typeof(v_mapping) <> 'object' then
    raise exception using errcode = '22023', message = 'exchange: the mapping is not valid';
  end if;
  -- Drop empty choices; every key must be a template column and every value a header of the file.
  v_mapping := coalesce((select jsonb_object_agg(k, v) from jsonb_each_text(v_mapping) e(k, v) where btrim(v) <> ''), '{}'::jsonb);
  if exists (select 1 from jsonb_object_keys(v_mapping) k
              where not exists (select 1 from jsonb_array_elements(v_tpl.columns) c where c ->> 'key' = k)) then
    raise exception using errcode = '22023', message = 'exchange: the mapping names a column the template does not have';
  end if;
  if exists (select 1 from jsonb_each_text(v_mapping) e(k, v) where not (v_batch.headers ? v)) then
    raise exception using errcode = '22023', message = 'exchange: the mapping names a header the file does not have';
  end if;
  if (select count(distinct v) from jsonb_each_text(v_mapping) e(k, v)) <> (select count(*) from jsonb_object_keys(v_mapping)) then
    raise exception using errcode = '22023', message = 'exchange: a file column can be used for one template column only';
  end if;
  if exists (select 1 from jsonb_array_elements(v_tpl.columns) c
              where coalesce((c ->> 'required')::boolean, false) and not (v_mapping ? (c ->> 'key'))) then
    raise exception using errcode = '22023', message = 'exchange: every required column needs a file column';
  end if;

  update exchange.import_batches b set mapping = v_mapping where b.id = v_batch.id;
  perform exchange.apply_mapping(v_batch.id);
  v_counts := exchange.dispatch(v_tpl.stage_function, v_batch.id);
  update exchange.import_batches b set status = 'validated', counts = v_counts where b.id = v_batch.id;
  return v_counts;
end;
$$;

comment on function portal.exchange_map(text, uuid, text) is 'Map, validate and match: stores the mapping (template column -> file header; required columns mapped, each header used once), normalises and checks the values (exchange.apply_mapping), runs the template''s stage function and sets the batch validated with counts per action. Can be repeated until commit. Needs exchange.import.run. Security invoker.';

create function portal.exchange_decide(p_district_code text, p_batch_id uuid, p_row_id uuid, p_decision text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype := exchange.batch_of(p_district_code, p_batch_id);
  v_n     integer;
begin
  if v_batch.status <> 'validated' then
    raise exception using errcode = '22023', message = 'exchange: decisions are made on a validated batch';
  end if;
  if not authz.can('exchange.import.run', v_batch.district_id, null) and not authz.can('exchange.import.commit', v_batch.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: deciding needs exchange.import.run or exchange.import.commit';
  end if;
  if p_decision is null or p_decision not in ('update', 'skip', 'insert', 'clear') then
    raise exception using errcode = '22023', message = 'exchange: decision must be update, skip, insert or clear';
  end if;
  if p_row_id is null then
    if p_decision <> 'skip' then
      raise exception using errcode = '22023', message = 'exchange: only skip can be applied to every conflict at once';
    end if;
    update exchange.import_rows r set decision = 'skip'
     where r.batch_id = v_batch.id and r.action = 'conflict' and r.decision is null;
    get diagnostics v_n = row_count;
    return v_n;
  end if;
  update exchange.import_rows r
     set decision = case when p_decision = 'clear' then null else p_decision end
   where r.id = p_row_id and r.batch_id = v_batch.id and r.action = 'conflict'
     and (p_decision in ('skip', 'clear')
          or (p_decision = 'update' and r.match_kind in ('official_code', 'name_geo'))
          or (p_decision = 'insert' and r.match_kind = 'ambiguous'));
  get diagnostics v_n = row_count;
  if v_n = 0 then
    raise exception using errcode = '22023', message = 'exchange: this decision is not possible for this row';
  end if;
  return v_n;
end;
$$;

comment on function portal.exchange_decide(text, uuid, uuid, text) is 'Explicit decision on a conflict row: update (use the file values on the matched record), skip (keep the record), insert (a new record although similar ones exist; ambiguous matches only) or clear. Row null + skip = skip every undecided conflict. Needs exchange.import.run or exchange.import.commit. Security invoker.';

create function portal.exchange_commit(p_district_code text, p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.batch_of(p_district_code, p_batch_id);
  v_tpl    exchange.templates%rowtype;
  v_counts jsonb;
begin
  if v_batch.status <> 'validated' then
    raise exception using errcode = '22023', message = 'exchange: only a validated batch can be committed';
  end if;
  select * into v_tpl from exchange.templates t where t.code = v_batch.template_code;
  v_counts := exchange.dispatch(v_tpl.commit_function, v_batch.id);
  update exchange.import_batches b set status = 'committed', counts = b.counts || jsonb_build_object('result', v_counts)
   where b.id = v_batch.id;
  perform audit.log_event('import_commit', 'exchange.import_batches', v_batch.id::text, v_batch.district_id,
                          jsonb_build_object('template', v_batch.template_code, 'file_sha256', v_batch.file_sha256, 'result', v_counts));
  return v_counts;
end;
$$;

comment on function portal.exchange_commit(text, uuid) is 'Commits a validated batch through the template''s commit function (which needs exchange.import.commit and refuses undecided conflicts, stale matches and an over-limit self-commit), marks it committed with the result counts and writes an import_commit audit event. Security invoker.';

create function portal.exchange_rollback(p_district_code text, p_batch_id uuid, p_reason text)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch  exchange.import_batches%rowtype := exchange.batch_of(p_district_code, p_batch_id);
  v_tpl    exchange.templates%rowtype;
  v_result jsonb;
begin
  if nullif(btrim(p_reason), '') is null then
    raise exception using errcode = '22023', message = 'exchange: a rollback needs a reason';
  end if;
  if v_batch.status <> 'committed' then
    raise exception using errcode = '22023', message = 'exchange: only a committed batch can be rolled back';
  end if;
  select * into v_tpl from exchange.templates t where t.code = v_batch.template_code;
  v_result := exchange.dispatch(v_tpl.rollback_function, v_batch.id);
  update exchange.import_batches b set status = 'rolled_back', rollback_reason = left(btrim(p_reason), 500) where b.id = v_batch.id;
  perform audit.log_event('import_rollback', 'exchange.import_batches', v_batch.id::text, v_batch.district_id,
                          jsonb_build_object('template', v_batch.template_code, 'reason', left(btrim(p_reason), 500), 'result', v_result));
  return v_result;
end;
$$;

comment on function portal.exchange_rollback(text, uuid, text) is 'Rolls back a committed batch through the template''s rollback function (exchange.import.commit; only while untouched, else 55000), with a required reason; writes an import_rollback audit event. Security invoker.';

create function portal.exchange_discard(p_district_code text, p_batch_id uuid)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype := exchange.batch_of(p_district_code, p_batch_id);
begin
  if v_batch.status not in ('uploaded', 'validated') then
    raise exception using errcode = '22023', message = 'exchange: only an uploaded or validated batch can be discarded';
  end if;
  update exchange.import_batches b set status = 'discarded' where b.id = v_batch.id;
  if not found then
    raise exception using errcode = '42501', message = 'exchange: you cannot discard this batch';
  end if;
  return 'discarded';
end;
$$;

comment on function portal.exchange_discard(text, uuid) is 'Discards an uploaded or validated batch without writing anything (exchange.import.run, checked by the batch guard). Security invoker.';

revoke execute on function
  portal.exchange_overview(text), portal.exchange_templates(text), portal.exchange_sources(), portal.exchange_batches(text, uuid),
  portal.exchange_rows(text, uuid, text, integer, integer),
  portal.exchange_upload(text, text, text, text, text, text, integer, text, text, text),
  portal.exchange_map(text, uuid, text), portal.exchange_decide(text, uuid, uuid, text), portal.exchange_commit(text, uuid),
  portal.exchange_rollback(text, uuid, text), portal.exchange_discard(text, uuid)
  from public;
grant execute on function
  portal.exchange_overview(text), portal.exchange_templates(text), portal.exchange_sources(), portal.exchange_batches(text, uuid),
  portal.exchange_rows(text, uuid, text, integer, integer),
  portal.exchange_upload(text, text, text, text, text, text, integer, text, text, text),
  portal.exchange_map(text, uuid, text), portal.exchange_decide(text, uuid, uuid, text), portal.exchange_commit(text, uuid),
  portal.exchange_rollback(text, uuid, text), portal.exchange_discard(text, uuid)
  to authenticated, service_role;
