-- Module: exchange · Shared pieces for the CHC, IFC, project-unit, target and figure import templates (DATABASE_DESIGN
-- §9.1, §9.1.1; ADR-25 note of 30-Nov-2026; OPEN_DECISIONS #280-#299).
--  1. A fixed value in the mapping: a template column is paired with a file header ("Mandal") OR given one value for
--     every row ({"value": "2026-11-26"}). DRDA sheets carry the programme, the as-of date and the source once, in the
--     title, not in a column; with a fixed value they import as they are. exchange.apply_mapping and portal.exchange_map
--     are replaced with the same signatures; a mapping of headers only behaves exactly as before.
--  2. Helpers the target functions share: batch checks for stage / commit / rollback (the template's own write
--     permissions from exchange.templates.params, configuration), place matching (LGD code, short code or name, never
--     guessed), "total" rows, and the import-write check the guards of proj.targets and proj.aggregate_reports use.
--  3. A system context for spine events (OPEN_DECISIONS #108): stage history is written as system events (no session
--     user: no review step, the stage order still applies); the session is restored right after.
-- Additive: no table changes, two functions replaced with unchanged signatures, new functions only.

-- ---------------------------------------------------------------------------------------------
-- 1. Fixed values in the mapping
-- ---------------------------------------------------------------------------------------------
create or replace function exchange.apply_mapping(p_batch_id uuid)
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
              -- A header (the row's cell) or a fixed value (the same for every row).
              select exchange.clean(case jsonb_typeof(v_batch.mapping -> (col ->> 'key'))
                                      when 'string' then r2.raw ->> (v_batch.mapping ->> (col ->> 'key'))
                                      when 'object' then v_batch.mapping -> (col ->> 'key') ->> 'value'
                                    end) as cell
            ) x
        ) c
       where r2.batch_id = p_batch_id
       group by r2.id
    ) m
   where r.id = m.id;
end;
$$;

comment on function exchange.apply_mapping(uuid) is 'Security invoker. Maps every staged row of a batch through its mapping (template column -> file header, or {"value": text} = the same fixed value for every row), normalises values by column type (dates YYYY-MM-DD, numbers without separators, choice codes) and records generic errors: required, too_long, date, integer, range, decimal, choice. Resets matches, actions and decisions.';

create or replace function portal.exchange_map(p_district_code text, p_batch_id uuid, p_mapping text)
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
  -- Each value is a header (text) or a fixed value {"value": text of at most 1000 characters}.
  if exists (select 1 from jsonb_each(v_mapping) e
              where jsonb_typeof(e.value) not in ('string', 'object')
                 or (jsonb_typeof(e.value) = 'object'
                     and ((select count(*) from jsonb_object_keys(e.value)) <> 1 or jsonb_typeof(e.value -> 'value') is distinct from 'string'
                          or length(e.value ->> 'value') > 1000))) then
    raise exception using errcode = '22023', message = 'exchange: the mapping is not valid';
  end if;
  -- Drop empty choices; every key must be a template column and every header a header of the file.
  v_mapping := coalesce((select jsonb_object_agg(e.key, case when jsonb_typeof(e.value) = 'object'
                                                             then jsonb_build_object('value', btrim(e.value ->> 'value')) else e.value end)
                           from jsonb_each(v_mapping) e
                          where (jsonb_typeof(e.value) = 'string' and btrim(e.value #>> '{}') <> '')
                             or (jsonb_typeof(e.value) = 'object' and btrim(e.value ->> 'value') <> '')), '{}'::jsonb);
  if exists (select 1 from jsonb_object_keys(v_mapping) k
              where not exists (select 1 from jsonb_array_elements(v_tpl.columns) c where c ->> 'key' = k)) then
    raise exception using errcode = '22023', message = 'exchange: the mapping names a column the template does not have';
  end if;
  if exists (select 1 from jsonb_each(v_mapping) e where jsonb_typeof(e.value) = 'string' and not (v_batch.headers ? (e.value #>> '{}'))) then
    raise exception using errcode = '22023', message = 'exchange: the mapping names a header the file does not have';
  end if;
  if (select count(distinct e.value #>> '{}') from jsonb_each(v_mapping) e where jsonb_typeof(e.value) = 'string')
     <> (select count(*) from jsonb_each(v_mapping) e where jsonb_typeof(e.value) = 'string') then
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

comment on function portal.exchange_map(text, uuid, text) is 'Map, validate and match: stores the mapping (template column -> file header, or {"value": text} = one fixed value for every row; required columns mapped or fixed, each header used once), normalises and checks the values (exchange.apply_mapping), runs the template''s stage function and sets the batch validated with counts per action. Can be repeated until commit. Needs exchange.import.run. Security invoker.';

comment on column exchange.import_batches.mapping is 'Template column key -> file header chosen in the Map step, or {"value": text}: one fixed value for every row (e.g. the as-of date a DRDA sheet states in its title).';
comment on column exchange.templates.columns is 'Column dictionary: [{key, label_en, label_te, type (text|code|date|integer|decimal|choice|geo_mandal|geo_village|parent_code), required, max, min, max_value, choices, aliases, help_en, help_te, example}]. example = the value of the clearly marked example row of the downloadable sample (never real data).';
comment on column exchange.templates.params is 'Parameters passed to the target functions through the batch (e.g. {"type_code": "shg"}); write_permissions = permission codes the committer needs district-wide besides exchange.import.commit; delegation = a capability that must be delegated to the committer in the district; total_labels = cell values that mean the district total row.';

-- ---------------------------------------------------------------------------------------------
-- 2. Helpers for target functions (schema exchange is not exposed; executed by the definer target functions)
-- ---------------------------------------------------------------------------------------------
-- A batch the caller may validate: exchange.import.run over its district, uploaded or validated.
create function exchange.stage_batch(p_batch_id uuid)
returns exchange.import_batches
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v exchange.import_batches%rowtype;
begin
  select * into v from exchange.import_batches b where b.id = p_batch_id and b.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.run', v.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: validating needs exchange.import.run';
  end if;
  if v.status not in ('uploaded', 'validated') then
    raise exception using errcode = '22023', message = 'exchange: only an uploaded or validated batch can be validated';
  end if;
  return v;
end;
$$;

comment on function exchange.stage_batch(uuid) is 'Stage-function prologue: the batch (P0002 when missing), exchange.import.run over its district (42501) and status uploaded or validated (22023).';

-- The template's own write permissions (and delegated capability) must be held by the caller district-wide.
create function exchange.require_write(p_batch exchange.import_batches, p_step text)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_params jsonb;
  v_perm   text;
begin
  select t.params into v_params from exchange.templates t where t.code = p_batch.template_code;
  for v_perm in select jsonb_array_elements_text(coalesce(v_params -> 'write_permissions', '[]'::jsonb)) loop
    if not authz.can(v_perm, p_batch.district_id, null) then
      raise exception using errcode = '42501', message = format('exchange: %s this template also needs %s', p_step, v_perm);
    end if;
  end loop;
  if v_params ? 'delegation' and not authz.delegated(v_params ->> 'delegation', p_batch.district_id) then
    raise exception using errcode = '42501', message = format('exchange: %s this template needs the delegated capability %s', p_step, v_params ->> 'delegation');
  end if;
end;
$$;

comment on function exchange.require_write(exchange.import_batches, text) is 'Raises 42501 unless the caller holds every permission of the template''s params.write_permissions district-wide and, when params.delegation is set, has that capability delegated in the district (e.g. proj.target.set + target.set: an importer without the target module''s write right cannot commit or roll back its rows).';

-- A batch the caller may commit: exchange.import.commit and the template's write rights, validated, every conflict
-- decided, and the second-person rule above core.settings exchange.commit.self_max_rows written rows.
create function exchange.commit_batch(p_batch_id uuid)
returns exchange.import_batches
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v       exchange.import_batches%rowtype;
  v_limit integer;
  v_n     integer;
begin
  select * into v from exchange.import_batches b where b.id = p_batch_id and b.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.commit', v.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: committing needs exchange.import.commit';
  end if;
  perform exchange.require_write(v, 'committing');
  if v.status <> 'validated' then
    raise exception using errcode = '22023', message = 'exchange: only a validated batch can be committed';
  end if;
  if exists (select 1 from exchange.import_rows x where x.batch_id = p_batch_id and x.action = 'conflict' and x.decision is null) then
    raise exception using errcode = '22023', message = 'exchange: decide every conflict before committing';
  end if;
  v_limit := coalesce((core.setting('exchange.commit.self_max_rows', v.district_id) #>> '{}')::integer, 200);
  select count(*) into v_n from exchange.import_rows x
   where x.batch_id = p_batch_id and (x.action in ('insert', 'update') or (x.action = 'conflict' and x.decision in ('update', 'insert')));
  if v.created_by = auth.uid() and v_n > v_limit then
    raise exception using errcode = '42501',
      message = format('exchange: a batch that writes more than %s rows must be committed by someone other than the uploader', v_limit);
  end if;
  return v;
end;
$$;

comment on function exchange.commit_batch(uuid) is 'Commit-function prologue: exchange.import.commit plus the template''s write rights (exchange.require_write), status validated, no undecided conflict, and above core.settings exchange.commit.self_max_rows written rows a committer other than the uploader (42501).';

create function exchange.rollback_batch(p_batch_id uuid)
returns exchange.import_batches
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v exchange.import_batches%rowtype;
begin
  select * into v from exchange.import_batches b where b.id = p_batch_id and b.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.commit', v.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: rolling back needs exchange.import.commit';
  end if;
  perform exchange.require_write(v, 'rolling back');
  if v.status <> 'committed' then
    raise exception using errcode = '22023', message = 'exchange: only a committed batch can be rolled back';
  end if;
  return v;
end;
$$;

comment on function exchange.rollback_batch(uuid) is 'Rollback-function prologue: exchange.import.commit plus the template''s write rights, status committed.';

-- One place of a district by LGD code, short code or English / Telugu name (case-insensitive), optionally inside a
-- path. Never guessed: unit_id is set only when exactly one unit matches; matches says how many did.
create function exchange.geo_match(p_district_id uuid, p_level text, p_within extensions.ltree, p_text text)
returns table (unit_id uuid, matches integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select case when count(*) = 1 then (array_agg(g.id))[1] end, count(*)::integer
    from geo.geo_units g
   where p_text is not null and g.district_id = p_district_id and g.level = p_level and g.valid_to is null and g.deleted_at is null
     and (p_within is null or g.path operator(extensions.<@) p_within)
     and (g.lgd_code = p_text or lower(g.code) = lower(p_text) or lower(g.name_en) = lower(p_text) or lower(g.name_te) = lower(p_text));
$$;

comment on function exchange.geo_match(uuid, text, extensions.ltree, text) is 'Current place of a district at a level (mandal, village) by LGD code, short code or English/Telugu name, case-insensitive, optionally inside a path (a village within its mandal). unit_id only when exactly one matches (never guessed); matches = how many did (OPEN_DECISIONS #67).';

create function exchange.is_total(p_params jsonb, p_text text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_text is not null and exists (
    select 1 from jsonb_array_elements_text(coalesce(p_params -> 'total_labels', '[]'::jsonb)) l
     where exchange.norm_name(l) = exchange.norm_name(p_text));
$$;

comment on function exchange.is_total(jsonb, text) is 'True when a place cell is one of the template''s total labels (params.total_labels, configuration; e.g. "Total"): the row is the district figure.';

-- Change entry {field, from, to, kind} (fill = empty before, replace, newer); null when the file has no value or the same.
create function exchange.change(p_field text, p_from text, p_to text, p_kind text default null)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when p_to is null or p_to is not distinct from p_from then null
              else jsonb_build_object('field', p_field, 'from', p_from, 'to', p_to,
                                      'kind', coalesce(p_kind, case when p_from is null then 'fill' else 'replace' end)) end;
$$;

comment on function exchange.change(text, text, text, text) is 'A change entry {field, from, to, kind} for a staged row, or null when the file has no value or the same one. kind: fill (empty before) | replace | newer.';

create function exchange.has_change(p_changes jsonb, p_field text)
returns boolean
language sql
immutable
set search_path = ''
as $$ select exists (select 1 from jsonb_array_elements(p_changes) c where c ->> 'field' = p_field) $$;

comment on function exchange.has_change(jsonb, text) is 'True when a staged row''s change list contains the field.';

-- Counts per proposed action of a batch (what every stage function returns).
create function exchange.action_counts(p_batch_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(jsonb_object_agg(a.action, a.n), '{}'::jsonb)
    from (select x.action, count(*) as n from exchange.import_rows x where x.batch_id = p_batch_id group by x.action) a;
$$;

comment on function exchange.action_counts(uuid) is 'Rows per proposed action of a batch: {insert, update, unchanged, conflict, error}.';

-- The guards of proj.targets and proj.aggregate_reports accept a row stamped with a batch only while that batch is being
-- committed (status validated) by a holder of exchange.import.commit, for that table and the batch's own source.
create function exchange.write_allowed(p_batch_id uuid, p_source_system text, p_district_id uuid, p_target text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_batch_id is not null and exists (
    select 1 from exchange.import_batches b join exchange.templates t on t.code = b.template_code
     where b.id = p_batch_id and b.status = 'validated' and b.deleted_at is null and b.district_id = p_district_id
       and b.external_system = p_source_system and t.target = p_target)
    and authz.can('exchange.import.commit', p_district_id, null);
$$;

comment on function exchange.write_allowed(uuid, text, uuid, text) is 'True while the batch is being committed into the target table: validated, of the district, its source = the row''s source_system, its template targets that table, and the caller holds exchange.import.commit. Used by the guards of proj.targets and proj.aggregate_reports to accept import rows from a signed-in committer.';

-- ---------------------------------------------------------------------------------------------
-- 3. System context for spine events (OPEN_DECISIONS #108)
-- ---------------------------------------------------------------------------------------------
create function exchange.session_suspend()
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v jsonb := jsonb_build_object('claims', current_setting('request.jwt.claims', true), 'sub', current_setting('request.jwt.claim.sub', true));
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  return v;
end;
$$;

comment on function exchange.session_suspend() is 'Clears the request identity for the rest of the transaction (auth.uid() null) and returns it for exchange.session_resume. Used ONLY inside security-definer target functions after their permission checks, to write spine events as system events (OPEN_DECISIONS #108); not executable by API roles.';

create function exchange.session_resume(p_saved jsonb)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
begin
  perform set_config('request.jwt.claims', coalesce(p_saved ->> 'claims', ''), true);
  perform set_config('request.jwt.claim.sub', coalesce(p_saved ->> 'sub', ''), true);
end;
$$;

comment on function exchange.session_resume(jsonb) is 'Restores the request identity saved by exchange.session_suspend.';

-- Helpers run inside the definer target functions (as their owner) or are pure; API roles get only the pure ones.
revoke execute on function exchange.stage_batch(uuid), exchange.require_write(exchange.import_batches, text), exchange.commit_batch(uuid),
  exchange.rollback_batch(uuid), exchange.geo_match(uuid, text, extensions.ltree, text), exchange.is_total(jsonb, text),
  exchange.change(text, text, text, text), exchange.has_change(jsonb, text), exchange.action_counts(uuid),
  exchange.write_allowed(uuid, text, uuid, text), exchange.session_suspend(), exchange.session_resume(jsonb) from public;
grant execute on function exchange.is_total(jsonb, text), exchange.change(text, text, text, text), exchange.has_change(jsonb, text),
  exchange.write_allowed(uuid, text, uuid, text) to authenticated, service_role;
