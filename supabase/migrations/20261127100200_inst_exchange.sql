-- Module: institutions · Data Exchange target for the Institution Registry (DATABASE_DESIGN §4.5, §9.1).
-- Registers one import template per institution type and the three target functions the framework calls:
--   inst.exchange_stage(batch)    validation against registry data, geography and parent resolution, matching
--                                 (official code, then name + geography), proposed action per row;
--   inst.exchange_commit(batch)   writes the decided rows and records what to undo;
--   inst.exchange_rollback(batch) undoes a committed batch while nothing it wrote has changed since.
-- Never silently overwrite: filling an empty field is an update; replacing a value, an ambiguous match or any change
-- to a verified record is a conflict that needs an explicit decision. These functions are SECURITY DEFINER (matching
-- must see the whole district, and a committer such as the PD writes records without holding inst.institution.create);
-- each one checks its permission (exchange.import.run / exchange.import.commit) over the batch's district first.

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
create function inst.change_to(p_changes jsonb, p_field text)
returns text
language sql
immutable
set search_path = ''
as $$ select c ->> 'to' from jsonb_array_elements(p_changes) c where c ->> 'field' = p_field limit 1 $$;

comment on function inst.change_to(jsonb, text) is 'The new value of one field in a staged row''s change list (null when the field does not change).';

create function inst.has_change(p_changes jsonb, p_field text)
returns boolean
language sql
immutable
set search_path = ''
as $$ select exists (select 1 from jsonb_array_elements(p_changes) c where c ->> 'field' = p_field) $$;

comment on function inst.has_change(jsonb, text) is 'True when a staged row''s change list contains the field.';

-- One change entry: kind fill (empty before), newer (a count with a later as-of date) or replace (a value is replaced).
create function inst.change_entry(p_field text, p_from text, p_to text, p_kind text default null)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when p_to is null or p_to is not distinct from p_from then null
              else jsonb_build_object('field', p_field, 'from', p_from, 'to', p_to,
                                      'kind', coalesce(p_kind, case when p_from is null then 'fill' else 'replace' end)) end;
$$;

comment on function inst.change_entry(text, text, text, text) is 'A change entry {field, from, to, kind} or null when the file has no value or the value is the same. kind: fill (no value before) | replace | newer.';

-- ---------------------------------------------------------------------------------------------
-- Stage: validation against the registry, resolution and matching
-- ---------------------------------------------------------------------------------------------
create function inst.exchange_stage(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch    exchange.import_batches%rowtype;
  v_type     inst.institution_types%rowtype;
  v_dunit    geo.geo_units%rowtype;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  r          record;
  m          jsonb;
  v_errors   jsonb;
  v_mandal   geo.geo_units%rowtype;
  v_village  geo.geo_units%rowtype;
  v_unit     uuid;
  v_level    text;
  v_n        integer;
  v_parent   inst.institutions%rowtype;
  v_pkind    text;
  v_match    inst.institutions%rowtype;
  v_kind     text;
  v_cands    jsonb;
  v_changes  jsonb;
  v_action   text;
  v_cur      uuid;
  v_shg      inst.shg_details%rowtype;
  v_fpo      inst.fpo_details%rowtype;
  v_counts   jsonb;
begin
  select * into v_batch from exchange.import_batches where id = p_batch_id and deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.run', v_batch.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: validating needs exchange.import.run';
  end if;
  if v_batch.status not in ('uploaded', 'validated') then
    raise exception using errcode = '22023', message = 'exchange: only an uploaded or validated batch can be validated';
  end if;
  select t.* into v_type from inst.institution_types t
    join exchange.templates x on x.params ->> 'type_code' = t.code
   where x.code = v_batch.template_code;
  if not found then
    raise exception using errcode = '22023', message = 'exchange: the template has no institution type';
  end if;
  select * into v_dunit from geo.geo_units g
   where g.district_id = v_batch.district_id and g.level = 'district' and g.valid_to is null and g.deleted_at is null;

  -- Duplicates inside the file (set-based): the first occurrence stays, later ones are errors.
  update exchange.import_rows u
     set errors = u.errors || jsonb_build_array(jsonb_build_object('column', d.col, 'code', 'duplicate_in_file'))
    from (
      select id, 'official_code' as col from (
        select id, row_number() over (partition by lower(mapped ->> 'official_code') order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and mapped ? 'official_code') a where rn > 1
      union all
      select id, 'name_en' from (
        select id, row_number() over (partition by exchange.norm_name(mapped ->> 'name_en'), lower(coalesce(mapped ->> 'mandal', '')),
                                                   lower(coalesce(mapped ->> 'village', '')) order by row_no) as rn
          from exchange.import_rows where batch_id = p_batch_id and not (mapped ? 'official_code') and mapped ? 'name_en') b where rn > 1
    ) d
   where u.id = d.id;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_errors := r.errors;
    v_unit := null; v_level := null; v_parent := null; v_pkind := null; v_match := null; v_kind := 'none';
    v_cands := '[]'::jsonb; v_changes := '[]'::jsonb; v_mandal := null; v_village := null;

    -- Place: mandal by LGD code, short code or name; village by LGD code, short code or name (inside the mandal when given).
    if m ? 'mandal' then
      select count(*) into v_n from geo.geo_units g
       where g.district_id = v_batch.district_id and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
         and (g.lgd_code = m ->> 'mandal' or lower(g.code) = lower(m ->> 'mandal') or lower(g.name_en) = lower(m ->> 'mandal')
              or lower(g.name_te) = lower(m ->> 'mandal'));
      if v_n = 1 then
        select * into v_mandal from geo.geo_units g
         where g.district_id = v_batch.district_id and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
           and (g.lgd_code = m ->> 'mandal' or lower(g.code) = lower(m ->> 'mandal') or lower(g.name_en) = lower(m ->> 'mandal')
                or lower(g.name_te) = lower(m ->> 'mandal'));
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', case when v_n = 0 then 'mandal_not_found' else 'mandal_ambiguous' end));
      end if;
    end if;
    if m ? 'village' and (not (m ? 'mandal') or v_mandal.id is not null) then
      select count(*) into v_n from geo.geo_units g
       where g.district_id = v_batch.district_id and g.level = 'village' and g.valid_to is null and g.deleted_at is null
         and (v_mandal.id is null or g.path operator(extensions.<@) v_mandal.path)
         and (g.lgd_code = m ->> 'village' or lower(g.code) = lower(m ->> 'village') or lower(g.name_en) = lower(m ->> 'village')
              or lower(g.name_te) = lower(m ->> 'village'));
      if v_n = 1 then
        select * into v_village from geo.geo_units g
         where g.district_id = v_batch.district_id and g.level = 'village' and g.valid_to is null and g.deleted_at is null
           and (v_mandal.id is null or g.path operator(extensions.<@) v_mandal.path)
           and (g.lgd_code = m ->> 'village' or lower(g.code) = lower(m ->> 'village') or lower(g.name_en) = lower(m ->> 'village')
                or lower(g.name_te) = lower(m ->> 'village'));
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'village', 'code', case when v_n = 0 then 'village_not_found' else 'village_ambiguous' end));
      end if;
    end if;
    v_unit := coalesce(v_village.id, v_mandal.id);
    v_level := case when v_village.id is not null then 'village' when v_mandal.id is not null then 'mandal' end;
    if v_unit is null and 'district' = any (v_type.geo_levels) and not (m ? 'mandal') and not (m ? 'village') then
      v_unit := v_dunit.id; v_level := 'district';
    end if;
    if v_unit is null and not exists (select 1 from jsonb_array_elements(v_errors) e where e ->> 'column' in ('mandal', 'village')) then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'mandal', 'code', 'place_required'));
    elsif v_level is not null and not (v_level = any (v_type.geo_levels)) then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', case when v_level = 'village' then 'village' else 'mandal' end, 'code', 'geo_level'));
    end if;

    -- Dates not in the future; a count needs its as-of date.
    if (m ->> 'formed_on')::date > v_today then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'formed_on', 'code', 'future'));
    end if;
    if (m ->> 'members_as_of')::date > v_today then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'members_as_of', 'code', 'future'));
    end if;
    if (m ->> 'shareholders_as_of')::date > v_today then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'shareholders_as_of', 'code', 'future'));
    end if;
    if m ? 'members_count' and not (m ? 'members_as_of') then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'members_as_of', 'code', 'as_of_required'));
    end if;
    if m ? 'shareholders_count' and not (m ? 'shareholders_as_of') then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'shareholders_as_of', 'code', 'as_of_required'));
    end if;
    if (m ->> 'women_shareholders_count')::bigint > (m ->> 'shareholders_count')::bigint then
      v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'women_shareholders_count', 'code', 'range'));
    end if;

    -- Parent by official code among the allowed parent types of the district.
    if m ? 'parent_code' then
      select count(*) into v_n from inst.institutions p
       where p.district_id = v_batch.district_id and p.deleted_at is null and lower(p.official_code) = lower(m ->> 'parent_code')
         and exists (select 1 from jsonb_array_elements(v_type.parent_types) e where e ->> 'type' = p.type_code);
      if v_n = 1 then
        select p.* into v_parent from inst.institutions p
         where p.district_id = v_batch.district_id and p.deleted_at is null and lower(p.official_code) = lower(m ->> 'parent_code')
           and exists (select 1 from jsonb_array_elements(v_type.parent_types) e where e ->> 'type' = p.type_code);
        select e ->> 'link_kind' into v_pkind from jsonb_array_elements(v_type.parent_types) e where e ->> 'type' = v_parent.type_code limit 1;
      else
        v_errors := v_errors || jsonb_build_array(jsonb_build_object('column', 'parent_code', 'code', case when v_n = 0 then 'parent_not_found' else 'parent_ambiguous' end));
      end if;
    end if;

    if jsonb_array_length(v_errors) > 0 then
      v_action := 'error';
      v_kind := null;
    else
      -- Match 1: official code.
      if m ? 'official_code' then
        select i.* into v_match from inst.institutions i
         where i.district_id = v_batch.district_id and i.type_code = v_type.code and i.deleted_at is null
           and lower(i.official_code) = lower(m ->> 'official_code');
        if v_match.id is not null then v_kind := 'official_code'; end if;
      end if;
      -- Match 2: name + place (records with another official code are different institutions).
      if v_match.id is null then
        select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'label', i.name_en || coalesce(' (' || i.official_code || ')', '')) order by i.name_en), '[]'::jsonb),
               count(*)
          into v_cands, v_n
          from inst.institutions i
         where i.district_id = v_batch.district_id and i.type_code = v_type.code and i.deleted_at is null
           and i.geo_unit_id = v_unit
           and (exchange.norm_name(i.name_en) = exchange.norm_name(m ->> 'name_en')
                or (m ? 'name_te' and exchange.norm_name(i.name_te) = exchange.norm_name(m ->> 'name_te')))
           and (i.official_code is null or not (m ? 'official_code'));
        if v_n = 1 then
          select i.* into v_match from inst.institutions i where i.id = (v_cands -> 0 ->> 'id')::uuid;
          v_kind := 'name_geo';
          v_cands := '[]'::jsonb;
        elsif v_n > 1 then
          v_kind := 'ambiguous';
        else
          v_cands := '[]'::jsonb;
        end if;
      end if;

      if v_kind = 'ambiguous' then
        v_action := 'conflict';
      elsif v_match.id is null then
        v_action := 'insert';
      else
        -- What would change (an empty file cell never blanks a value).
        select l.parent_id into v_cur from inst.institution_links l
         where l.child_id = v_match.id and l.valid_to is null and l.deleted_at is null
           and l.link_kind = coalesce(v_pkind, l.link_kind)
         order by l.valid_from desc limit 1;
        select * into v_shg from inst.shg_details d where d.institution_id = v_match.id and d.deleted_at is null;
        select * into v_fpo from inst.fpo_details d where d.institution_id = v_match.id and d.deleted_at is null;
        select coalesce(jsonb_agg(c) filter (where c is not null), '[]'::jsonb) into v_changes from (values
          (case when exchange.norm_name(m ->> 'name_en') is distinct from exchange.norm_name(v_match.name_en)
                then inst.change_entry('name_en', v_match.name_en, m ->> 'name_en') end),
          (case when exchange.norm_name(m ->> 'name_te') is distinct from exchange.norm_name(v_match.name_te)
                then inst.change_entry('name_te', v_match.name_te, m ->> 'name_te') end),
          (case when v_match.official_code is null then inst.change_entry('official_code', null, m ->> 'official_code') end),
          (inst.change_entry('formed_on', v_match.formed_on::text, m ->> 'formed_on')),
          (inst.change_entry('status', v_match.status, m ->> 'status')),
          (inst.change_entry('geo_unit_id', v_match.geo_unit_id::text, v_unit::text)),
          (inst.change_entry('parent_id', v_cur::text, v_parent.id::text)),
          (case when v_type.details_kind = 'shg' and m ? 'members_count' then
             inst.change_entry('members_count', v_shg.members_count::text, m ->> 'members_count',
               case when v_shg.members_as_of is not null and (m ->> 'members_as_of')::date > v_shg.members_as_of then 'newer' end) end),
          (case when v_type.details_kind = 'shg' and m ? 'members_as_of' then
             inst.change_entry('members_as_of', v_shg.members_as_of::text, m ->> 'members_as_of',
               case when v_shg.members_as_of is not null and (m ->> 'members_as_of')::date > v_shg.members_as_of then 'newer' end) end),
          (case when v_type.details_kind = 'fpo' and m ? 'shareholders_count' then
             inst.change_entry('shareholders_count', v_fpo.shareholders_count::text, m ->> 'shareholders_count',
               case when v_fpo.shareholders_as_of is not null and (m ->> 'shareholders_as_of')::date > v_fpo.shareholders_as_of then 'newer' end) end),
          (case when v_type.details_kind = 'fpo' and m ? 'women_shareholders_count' then
             inst.change_entry('women_shareholders_count', v_fpo.women_shareholders_count::text, m ->> 'women_shareholders_count',
               case when v_fpo.shareholders_as_of is not null and (m ->> 'shareholders_as_of')::date > v_fpo.shareholders_as_of then 'newer' end) end),
          (case when v_type.details_kind = 'fpo' and m ? 'shareholders_as_of' then
             inst.change_entry('shareholders_as_of', v_fpo.shareholders_as_of::text, m ->> 'shareholders_as_of',
               case when v_fpo.shareholders_as_of is not null and (m ->> 'shareholders_as_of')::date > v_fpo.shareholders_as_of then 'newer' end) end),
          (case when v_type.details_kind = 'fpo' then inst.change_entry('legal_form', v_fpo.legal_form, m ->> 'legal_form') end)
        ) as x(c);
        if jsonb_array_length(v_changes) = 0 then
          v_action := 'unchanged';
        elsif v_match.trust_level = 'verified'
              or exists (select 1 from jsonb_array_elements(v_changes) c where c ->> 'kind' = 'replace') then
          v_action := 'conflict';
        else
          v_action := 'update';
        end if;
      end if;
    end if;

    update exchange.import_rows x
       set errors = v_errors,
           geo_unit_id = case when v_action = 'error' then null else v_unit end,
           mapped = (m - '_geo_unit_id' - '_parent_id' - '_parent_kind')
                    || jsonb_strip_nulls(jsonb_build_object('_geo_unit_id', v_unit, '_parent_id', v_parent.id, '_parent_kind', v_pkind)),
           match_kind = v_kind,
           match_target_id = v_match.id,
           match_row_version = v_match.row_version,
           match_label = case when v_match.id is not null then left(v_match.name_en || coalesce(' (' || v_match.official_code || ')', ''), 300) end,
           candidates = v_cands,
           changes = case when v_match.trust_level = 'verified' and v_action = 'conflict'
                          then v_changes || jsonb_build_array(jsonb_build_object('field', 'trust_level', 'from', 'verified', 'to', 'reported', 'kind', 'replace'))
                          else v_changes end,
           action = v_action,
           decision = null
     where x.id = r.id;
  end loop;

  select coalesce(jsonb_object_agg(a.action, a.n), '{}'::jsonb) into v_counts
    from (select x.action, count(*) as n from exchange.import_rows x where x.batch_id = p_batch_id group by x.action) a;
  return v_counts;
end;
$$;

comment on function inst.exchange_stage(uuid) is 'Data Exchange stage function of the institution templates (security definer; needs exchange.import.run over the batch district). Checks duplicates inside the file, resolves the place (mandal and village by LGD code, short code or name) at a level the type allows, dates not in the future, counts with their as-of date and the parent (by official code among the type''s allowed parents); then matches by official code, else by name + place (ambiguous = conflict). Proposed action: insert | update (fills only, or a newer dated count) | unchanged | conflict (replaces a value, ambiguous, or the record is verified) | error. Returns counts per action.';

-- ---------------------------------------------------------------------------------------------
-- Commit
-- ---------------------------------------------------------------------------------------------
create function inst.exchange_commit(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch   exchange.import_batches%rowtype;
  v_type    inst.institution_types%rowtype;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  v_limit   integer;
  v_writes  integer;
  r         record;
  m         jsonb;
  v_id      uuid;
  v_old     inst.institutions%rowtype;
  v_undo    jsonb;
  v_did     uuid;
  v_lid     uuid;
  v_closed  uuid;
  v_shg     inst.shg_details%rowtype;
  v_fpo     inst.fpo_details%rowtype;
  v_details boolean;
  v_result  text;
  v_counts  jsonb := jsonb_build_object('inserted', 0, 'updated', 0, 'skipped', 0);
begin
  select * into v_batch from exchange.import_batches where id = p_batch_id and deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.commit', v_batch.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: committing needs exchange.import.commit';
  end if;
  if v_batch.status <> 'validated' then
    raise exception using errcode = '22023', message = 'exchange: only a validated batch can be committed';
  end if;
  select t.* into v_type from inst.institution_types t
    join exchange.templates x on x.params ->> 'type_code' = t.code where x.code = v_batch.template_code;
  if exists (select 1 from exchange.import_rows x where x.batch_id = p_batch_id and x.action = 'conflict' and x.decision is null) then
    raise exception using errcode = '22023', message = 'exchange: decide every conflict before committing';
  end if;
  -- Separation of duties (ROLE_PERMISSION_MATRIX §4): above N written rows the uploader needs a second person.
  v_limit := coalesce((core.setting('exchange.commit.self_max_rows', v_batch.district_id) #>> '{}')::integer, 200);
  select count(*) into v_writes from exchange.import_rows x
   where x.batch_id = p_batch_id and (x.action in ('insert', 'update') or (x.action = 'conflict' and x.decision in ('update', 'insert')));
  if v_batch.created_by = auth.uid() and v_writes > v_limit then
    raise exception using errcode = '42501',
      message = format('exchange: a batch that writes more than %s rows must be committed by someone other than the uploader', v_limit);
  end if;
  -- Never overwrite a record that changed after validation.
  if exists (
       select 1 from exchange.import_rows x left join inst.institutions i on i.id = x.match_target_id
        where x.batch_id = p_batch_id and x.match_target_id is not null
          and (x.action = 'update' or (x.action = 'conflict' and x.decision = 'update'))
          and (i.id is null or i.deleted_at is not null or i.row_version <> x.match_row_version)) then
    raise exception using errcode = '40001', message = 'exchange: records changed after validation; validate the batch again';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id order by x.row_no loop
    m := r.mapped;
    v_undo := null; v_id := null; v_did := null; v_lid := null; v_closed := null;
    if r.action in ('error', 'unchanged') or r.decision = 'skip' or r.action is null then
      v_result := 'skipped';
    elsif r.action = 'insert' or r.decision = 'insert' then
      insert into inst.institutions (district_id, geo_unit_id, type_code, official_code, name_en, name_te, formed_on, status,
                                     source_system, import_batch_id)
      values (v_batch.district_id, (m ->> '_geo_unit_id')::uuid, v_type.code, m ->> 'official_code', m ->> 'name_en', m ->> 'name_te',
              (m ->> 'formed_on')::date, coalesce(m ->> 'status', 'active'), v_batch.external_system, v_batch.id)
      returning id into v_id;
      if v_type.details_kind = 'shg' and (m ? 'members_count' or m ? 'members_as_of') then
        insert into inst.shg_details (institution_id, district_id, members_count, members_as_of, source_system, import_batch_id)
        values (v_id, v_batch.district_id, (m ->> 'members_count')::integer, (m ->> 'members_as_of')::date, v_batch.external_system, v_batch.id)
        returning id into v_did;
      elsif v_type.details_kind = 'fpo' and (m ? 'shareholders_count' or m ? 'shareholders_as_of' or m ? 'legal_form' or m ? 'women_shareholders_count') then
        insert into inst.fpo_details (institution_id, district_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of,
                                      source_system, import_batch_id)
        values (v_id, v_batch.district_id, m ->> 'legal_form', (m ->> 'shareholders_count')::integer, (m ->> 'women_shareholders_count')::integer,
                (m ->> 'shareholders_as_of')::date, v_batch.external_system, v_batch.id)
        returning id into v_did;
      end if;
      if m ? '_parent_id' then
        insert into inst.institution_links (district_id, parent_id, child_id, link_kind, valid_from, source_system, import_batch_id)
        values (v_batch.district_id, (m ->> '_parent_id')::uuid, v_id, m ->> '_parent_kind', v_today, v_batch.external_system, v_batch.id)
        returning id into v_lid;
      end if;
      v_undo := jsonb_build_object('kind', 'insert', 'details_id', v_did, 'link_id', v_lid);
      v_result := 'inserted';
    else
      v_id := r.match_target_id;
      select * into v_old from inst.institutions where id = v_id;
      v_undo := jsonb_build_object('kind', 'update', 'import_batch_id', v_old.import_batch_id,
        'fields', (select coalesce(jsonb_object_agg(f, to_jsonb(v_old) -> f), '{}'::jsonb)
                     from unnest(array['name_en', 'name_te', 'official_code', 'formed_on', 'status', 'geo_unit_id']) f
                    where inst.has_change(r.changes, f)));
      update inst.institutions i
         set name_en = coalesce(inst.change_to(r.changes, 'name_en'), i.name_en),
             name_te = coalesce(inst.change_to(r.changes, 'name_te'), i.name_te),
             official_code = coalesce(inst.change_to(r.changes, 'official_code'), i.official_code),
             formed_on = coalesce(inst.change_to(r.changes, 'formed_on')::date, i.formed_on),
             status = coalesce(inst.change_to(r.changes, 'status'), i.status),
             geo_unit_id = coalesce(inst.change_to(r.changes, 'geo_unit_id')::uuid, i.geo_unit_id),
             import_batch_id = v_batch.id
       where i.id = v_id;
      -- Details: update the live row (keeping its previous values for rollback) or create it.
      v_details := v_type.details_kind is not null and (inst.has_change(r.changes, 'members_count') or inst.has_change(r.changes, 'members_as_of')
                   or inst.has_change(r.changes, 'shareholders_count') or inst.has_change(r.changes, 'women_shareholders_count')
                   or inst.has_change(r.changes, 'shareholders_as_of') or inst.has_change(r.changes, 'legal_form'));
      if v_details and v_type.details_kind = 'shg' then
        select * into v_shg from inst.shg_details where institution_id = v_id and deleted_at is null;
        if v_shg.id is null then
          insert into inst.shg_details (institution_id, district_id, members_count, members_as_of, source_system, import_batch_id)
          values (v_id, v_batch.district_id, inst.change_to(r.changes, 'members_count')::integer, inst.change_to(r.changes, 'members_as_of')::date,
                  v_batch.external_system, v_batch.id)
          returning id into v_did;
          v_undo := v_undo || jsonb_build_object('details_created', v_did);
        else
          v_undo := v_undo || jsonb_build_object('details_id', v_shg.id, 'details', jsonb_build_object(
            'members_count', v_shg.members_count, 'members_as_of', v_shg.members_as_of, 'import_batch_id', v_shg.import_batch_id));
          update inst.shg_details d
             set members_count = coalesce(inst.change_to(r.changes, 'members_count')::integer, d.members_count),
                 members_as_of = coalesce(inst.change_to(r.changes, 'members_as_of')::date, d.members_as_of),
                 import_batch_id = v_batch.id
           where d.id = v_shg.id;
          v_did := v_shg.id;
        end if;
      elsif v_details and v_type.details_kind = 'fpo' then
        select * into v_fpo from inst.fpo_details where institution_id = v_id and deleted_at is null;
        if v_fpo.id is null then
          insert into inst.fpo_details (institution_id, district_id, legal_form, shareholders_count, women_shareholders_count, shareholders_as_of,
                                        source_system, import_batch_id)
          values (v_id, v_batch.district_id, inst.change_to(r.changes, 'legal_form'), inst.change_to(r.changes, 'shareholders_count')::integer,
                  inst.change_to(r.changes, 'women_shareholders_count')::integer, inst.change_to(r.changes, 'shareholders_as_of')::date,
                  v_batch.external_system, v_batch.id)
          returning id into v_did;
          v_undo := v_undo || jsonb_build_object('details_created', v_did);
        else
          v_undo := v_undo || jsonb_build_object('details_id', v_fpo.id, 'details', jsonb_build_object(
            'legal_form', v_fpo.legal_form, 'shareholders_count', v_fpo.shareholders_count,
            'women_shareholders_count', v_fpo.women_shareholders_count, 'shareholders_as_of', v_fpo.shareholders_as_of,
            'import_batch_id', v_fpo.import_batch_id));
          update inst.fpo_details d
             set legal_form = coalesce(inst.change_to(r.changes, 'legal_form'), d.legal_form),
                 shareholders_count = coalesce(inst.change_to(r.changes, 'shareholders_count')::integer, d.shareholders_count),
                 women_shareholders_count = coalesce(inst.change_to(r.changes, 'women_shareholders_count')::integer, d.women_shareholders_count),
                 shareholders_as_of = coalesce(inst.change_to(r.changes, 'shareholders_as_of')::date, d.shareholders_as_of),
                 import_batch_id = v_batch.id
           where d.id = v_fpo.id;
          v_did := v_fpo.id;
        end if;
      end if;
      -- Parent: close the current link of that kind and open the new one (history is kept).
      if inst.has_change(r.changes, 'parent_id') then
        update inst.institution_links l set valid_to = v_today, note = coalesce(l.note, 'Closed by import')
         where l.child_id = v_id and l.link_kind = m ->> '_parent_kind' and l.valid_to is null and l.deleted_at is null
        returning l.id into v_closed;
        insert into inst.institution_links (district_id, parent_id, child_id, link_kind, valid_from, source_system, import_batch_id)
        values (v_batch.district_id, (m ->> '_parent_id')::uuid, v_id, m ->> '_parent_kind', v_today, v_batch.external_system, v_batch.id)
        returning id into v_lid;
        v_undo := v_undo || jsonb_build_object('link_id', v_lid, 'link_closed', v_closed);
      end if;
      v_result := 'updated';
    end if;

    if v_result <> 'skipped' then
      v_undo := v_undo || jsonb_build_object(
        'details_rv', (select coalesce(s.row_version, f.row_version) from (select 1) one
                         left join inst.shg_details s on s.id = coalesce((v_undo ->> 'details_id')::uuid, (v_undo ->> 'details_created')::uuid)
                         left join inst.fpo_details f on f.id = coalesce((v_undo ->> 'details_id')::uuid, (v_undo ->> 'details_created')::uuid)),
        'link_rv', (select l.row_version from inst.institution_links l where l.id = (v_undo ->> 'link_id')::uuid),
        'closed_rv', (select l.row_version from inst.institution_links l where l.id = (v_undo ->> 'link_closed')::uuid));
    end if;
    update exchange.import_rows x
       set committed_action = v_result,
           target_id = v_id,
           target_row_version = (select i.row_version from inst.institutions i where i.id = v_id),
           undo = v_undo
     where x.id = r.id;
    v_counts := jsonb_set(v_counts, array[v_result], to_jsonb((v_counts ->> v_result)::int + 1));
  end loop;

  -- Rows written later in the same batch may have touched a record written earlier (completeness); record final versions.
  update exchange.import_rows x set target_row_version = i.row_version
    from inst.institutions i where x.batch_id = p_batch_id and i.id = x.target_id and x.committed_action <> 'skipped';
  return v_counts;
end;
$$;

comment on function inst.exchange_commit(uuid) is 'Data Exchange commit function of the institution templates (security definer; needs exchange.import.commit over the batch district). Refuses undecided conflicts, records that changed after validation (40001) and, above core.settings exchange.commit.self_max_rows written rows, a commit by the uploader (42501). Inserts new institutions with details and parent link (source_system = the batch''s external system, trust reported), applies only the listed changes to matched ones (closing and reopening links so history is kept) and stores what rollback restores. Returns inserted / updated / skipped counts.';

-- ---------------------------------------------------------------------------------------------
-- Rollback (only while untouched)
-- ---------------------------------------------------------------------------------------------
create function inst.exchange_rollback(p_batch_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_batch exchange.import_batches%rowtype;
  r       record;
  u       jsonb;
  v_n     integer := 0;
begin
  select * into v_batch from exchange.import_batches where id = p_batch_id and deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'exchange: batch not found in your scope';
  end if;
  if not authz.can('exchange.import.commit', v_batch.district_id, null) then
    raise exception using errcode = '42501', message = 'exchange: rolling back needs exchange.import.commit';
  end if;
  if v_batch.status <> 'committed' then
    raise exception using errcode = '22023', message = 'exchange: only a committed batch can be rolled back';
  end if;

  -- Untouched: every record, details row and link the batch wrote still has the version the batch left.
  if exists (
       select 1 from exchange.import_rows x
         left join inst.institutions i on i.id = x.target_id
        where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
          and (i.id is null or i.deleted_at is not null or i.row_version <> x.target_row_version
               or (x.undo ? 'link_id' and x.undo ->> 'link_id' is not null and not exists (
                     select 1 from inst.institution_links l where l.id = (x.undo ->> 'link_id')::uuid and l.deleted_at is null
                        and l.row_version = (x.undo ->> 'link_rv')::integer))
               or (x.undo ->> 'link_closed' is not null and not exists (
                     select 1 from inst.institution_links l where l.id = (x.undo ->> 'link_closed')::uuid and l.deleted_at is null
                        and l.row_version = (x.undo ->> 'closed_rv')::integer))
               or (coalesce(x.undo ->> 'details_id', x.undo ->> 'details_created') is not null and not exists (
                     select 1 from inst.shg_details d where d.id = coalesce(x.undo ->> 'details_id', x.undo ->> 'details_created')::uuid
                        and d.deleted_at is null and d.row_version = (x.undo ->> 'details_rv')::integer
                     union all
                     select 1 from inst.fpo_details d where d.id = coalesce(x.undo ->> 'details_id', x.undo ->> 'details_created')::uuid
                        and d.deleted_at is null and d.row_version = (x.undo ->> 'details_rv')::integer)))) then
    raise exception using errcode = '55000', message = 'exchange: records of this batch changed after the import; it can no longer be rolled back';
  end if;
  -- Inserted records that other records now depend on (links, registrations, details not written by this batch).
  if exists (
       select 1 from exchange.import_rows x
        where x.batch_id = p_batch_id and x.committed_action = 'inserted'
          and (exists (select 1 from inst.institution_links l
                        where (l.parent_id = x.target_id or l.child_id = x.target_id) and l.deleted_at is null
                          and l.id is distinct from (x.undo ->> 'link_id')::uuid)
               or exists (select 1 from inst.registrations g where g.institution_id = x.target_id and g.deleted_at is null)
               or exists (select 1 from inst.shg_details d where d.institution_id = x.target_id and d.deleted_at is null
                           and d.id is distinct from (x.undo ->> 'details_id')::uuid)
               or exists (select 1 from inst.fpo_details d where d.institution_id = x.target_id and d.deleted_at is null
                           and d.id is distinct from (x.undo ->> 'details_id')::uuid))) then
    raise exception using errcode = '55000', message = 'exchange: other records now link to records of this batch; it can no longer be rolled back';
  end if;

  for r in select * from exchange.import_rows x where x.batch_id = p_batch_id and x.committed_action in ('inserted', 'updated')
            order by x.row_no desc loop
    u := r.undo;
    if u ->> 'link_id' is not null then
      update inst.institution_links set deleted_at = now(), record_status = 'deleted' where id = (u ->> 'link_id')::uuid;
    end if;
    if u ->> 'link_closed' is not null then
      update inst.institution_links set valid_to = null where id = (u ->> 'link_closed')::uuid;
    end if;
    if r.committed_action = 'inserted' then
      update inst.shg_details set deleted_at = now(), record_status = 'deleted' where institution_id = r.target_id and deleted_at is null;
      update inst.fpo_details set deleted_at = now(), record_status = 'deleted' where institution_id = r.target_id and deleted_at is null;
      update inst.institutions set deleted_at = now(), record_status = 'deleted' where id = r.target_id;
    else
      if u ->> 'details_created' is not null then
        update inst.shg_details set deleted_at = now(), record_status = 'deleted' where id = (u ->> 'details_created')::uuid;
        update inst.fpo_details set deleted_at = now(), record_status = 'deleted' where id = (u ->> 'details_created')::uuid;
      elsif u ? 'details' then
        update inst.shg_details d
           set members_count = (u #>> '{details,members_count}')::integer, members_as_of = (u #>> '{details,members_as_of}')::date,
               import_batch_id = (u #>> '{details,import_batch_id}')::uuid
         where d.id = (u ->> 'details_id')::uuid;
        update inst.fpo_details d
           set legal_form = u #>> '{details,legal_form}', shareholders_count = (u #>> '{details,shareholders_count}')::integer,
               women_shareholders_count = (u #>> '{details,women_shareholders_count}')::integer,
               shareholders_as_of = (u #>> '{details,shareholders_as_of}')::date, import_batch_id = (u #>> '{details,import_batch_id}')::uuid
         where d.id = (u ->> 'details_id')::uuid;
      end if;
      update inst.institutions i
         set name_en = case when u -> 'fields' ? 'name_en' then u #>> '{fields,name_en}' else i.name_en end,
             name_te = case when u -> 'fields' ? 'name_te' then u #>> '{fields,name_te}' else i.name_te end,
             official_code = case when u -> 'fields' ? 'official_code' then u #>> '{fields,official_code}' else i.official_code end,
             formed_on = case when u -> 'fields' ? 'formed_on' then (u #>> '{fields,formed_on}')::date else i.formed_on end,
             status = case when u -> 'fields' ? 'status' then u #>> '{fields,status}' else i.status end,
             geo_unit_id = case when u -> 'fields' ? 'geo_unit_id' then (u #>> '{fields,geo_unit_id}')::uuid else i.geo_unit_id end,
             import_batch_id = (u ->> 'import_batch_id')::uuid
       where i.id = r.target_id;
    end if;
    v_n := v_n + 1;
  end loop;
  return jsonb_build_object('reverted', v_n);
end;
$$;

comment on function inst.exchange_rollback(uuid) is 'Data Exchange rollback function of the institution templates (security definer; needs exchange.import.commit). Allowed only while untouched: every record, details row and link the batch wrote still has the version it left, and no other record links to a record the batch created (else 55000). Soft-deletes what the batch inserted, restores previous values of what it updated, removes links it opened and reopens links it closed.';

revoke execute on function inst.change_to(jsonb, text), inst.has_change(jsonb, text), inst.change_entry(text, text, text, text),
  inst.exchange_stage(uuid), inst.exchange_commit(uuid), inst.exchange_rollback(uuid) from public;
grant execute on function inst.change_to(jsonb, text), inst.has_change(jsonb, text), inst.change_entry(text, text, text, text),
  inst.exchange_stage(uuid), inst.exchange_commit(uuid), inst.exchange_rollback(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Templates: one per institution type, built from the type configuration (insert-if-missing).
-- Column labels are generic: the real SERP export headers are not known yet (OPEN_DECISIONS #62); the Map step pairs
-- any header with a template column, and aliases only pre-select likely ones.
-- ---------------------------------------------------------------------------------------------
insert into exchange.templates (code, module_key, target, name_en, name_te, description_en, description_te, columns, params,
                                read_permission, stage_function, commit_function, rollback_function, sort_order)
select 'inst.' || t.code, 'institutions', 'inst.institutions',
       t.plural_en || ' (registry import)', coalesce(t.plural_te, t.plural_en) || ' (రిజిస్టర్ దిగుమతి)',
       'One row per ' || t.name_en || '. Rows are matched by official code, then by name and place; nothing is overwritten without your decision.'
         || case when jsonb_array_length(t.parent_types) > 0
                 then ' Import the parent institutions first so their codes can be found.' else '' end,
       'ప్రతి ' || coalesce(t.name_te, t.name_en) || 'కి ఒక వరుస. అధికారిక కోడ్‌తో, లేకపోతే పేరు మరియు ప్రదేశంతో సరిపోల్చుతాం; మీ నిర్ణయం లేకుండా ఏదీ మార్చబడదు.'
         || case when jsonb_array_length(t.parent_types) > 0
                 then ' ముందుగా పై స్థాయి సంస్థలను దిగుమతి చేయండి.' else '' end,
       (select jsonb_agg(c order by ord) from (
          select 1 as ord, jsonb_build_object('key', 'official_code', 'type', 'code', 'required', false, 'max', 60,
                   'label_en', 'Official code', 'label_te', 'అధికారిక కోడ్',
                   'aliases', jsonb_build_array('code', t.short_en || ' code', t.short_en || ' id', 'serp code', 'registration no', 'cin'),
                   'help_en', 'SERP code, CIN or registration number. Used first to match existing records.',
                   'help_te', 'సెర్ప్ కోడ్, CIN లేదా రిజిస్ట్రేషన్ నంబర్. ఉన్న రికార్డులతో సరిపోల్చడానికి ముందుగా వాడతాం.') as c
          union all
          select 2, jsonb_build_object('key', 'name_en', 'type', 'text', 'required', true, 'max', 200,
                   'label_en', 'Name (English)', 'label_te', 'పేరు (ఇంగ్లీష్)',
                   'aliases', jsonb_build_array('name', t.short_en || ' name', 'name of the ' || lower(t.short_en), 'institution name'),
                   'help_en', 'Name as registered or as known.', 'help_te', 'నమోదైన లేదా తెలిసిన పేరు.')
          union all
          select 3, jsonb_build_object('key', 'name_te', 'type', 'text', 'required', false, 'max', 200,
                   'label_en', 'Name (Telugu)', 'label_te', 'పేరు (తెలుగు)',
                   'aliases', jsonb_build_array('telugu name', 'name in telugu', 'పేరు'),
                   'help_en', 'Name in Telugu script.', 'help_te', 'తెలుగు లిపిలో పేరు.')
          union all
          select 4, jsonb_build_object('key', 'mandal', 'type', 'geo_mandal', 'required', not ('district' = any (t.geo_levels)), 'max', 200,
                   'label_en', 'Mandal', 'label_te', 'మండలం',
                   'aliases', jsonb_build_array('mandal name', 'mandal code', 'block', 'sub district'),
                   'help_en', 'Mandal name as in LGD, or its LGD code.', 'help_te', 'LGD లో ఉన్న మండలం పేరు లేదా LGD కోడ్.')
            where t.geo_levels && array['mandal', 'cluster', 'village', 'habitation']::text[]
          union all
          select 5, jsonb_build_object('key', 'village', 'type', 'geo_village', 'required', false, 'max', 200,
                   'label_en', 'Village', 'label_te', 'గ్రామం',
                   'aliases', jsonb_build_array('village name', 'village code', 'revenue village', 'gram panchayat'),
                   'help_en', 'Village name as in LGD, or its LGD code (inside the mandal given).',
                   'help_te', 'LGD లో ఉన్న గ్రామం పేరు లేదా LGD కోడ్ (ఇచ్చిన మండలంలో).')
            where 'village' = any (t.geo_levels)
          union all
          select 6, jsonb_build_object('key', 'formed_on', 'type', 'date', 'required', false,
                   'label_en', 'Formed on', 'label_te', 'ఏర్పడిన తేదీ',
                   'aliases', jsonb_build_array('date of formation', 'formation date', 'formed date', 'doi', 'date of incorporation'),
                   'help_en', 'DD/MM/YYYY or YYYY-MM-DD.', 'help_te', 'DD/MM/YYYY లేదా YYYY-MM-DD.')
          union all
          select 7, jsonb_build_object('key', 'status', 'type', 'choice', 'required', false,
                   'choices', jsonb_build_array('active', 'dormant', 'dissolved', 'merged'),
                   'label_en', 'Status', 'label_te', 'స్థితి', 'aliases', jsonb_build_array('state', 'group status'),
                   'help_en', 'active, dormant, dissolved or merged (empty = active for new records).',
                   'help_te', 'active, dormant, dissolved లేదా merged (ఖాళీ = కొత్త రికార్డులకు active).')
          union all
          select 8, jsonb_build_object('key', 'parent_code', 'type', 'parent_code', 'required', false, 'max', 60,
                   'label_en', 'Parent code (' || (select string_agg(p.short_en, ' / ' order by p.sort_order) from inst.institution_types p
                                                    where p.code in (select e ->> 'type' from jsonb_array_elements(t.parent_types) e)) || ')',
                   'label_te', 'పై సంస్థ కోడ్',
                   'aliases', (select jsonb_agg(lower(p.short_en) || ' code') from inst.institution_types p
                                where p.code in (select e ->> 'type' from jsonb_array_elements(t.parent_types) e)),
                   'help_en', 'Official code of the institution it federates into or is promoted by (already in the registry).',
                   'help_te', 'ఇది సభ్యత్వం ఉన్న లేదా ప్రోత్సహించిన సంస్థ అధికారిక కోడ్ (రిజిస్టర్‌లో ఇప్పటికే ఉండాలి).')
            where jsonb_array_length(t.parent_types) > 0
          union all
          select 9, jsonb_build_object('key', 'members_count', 'type', 'integer', 'required', false, 'max_value', 1000,
                   'label_en', 'Members (count)', 'label_te', 'సభ్యుల సంఖ్య',
                   'aliases', jsonb_build_array('members', 'no of members', 'number of members', 'member count'),
                   'help_en', 'Number of members (a count; no names).', 'help_te', 'సభ్యుల సంఖ్య (పేర్లు కాదు).')
            where t.details_kind = 'shg'
          union all
          select 10, jsonb_build_object('key', 'members_as_of', 'type', 'date', 'required', false,
                   'label_en', 'Members as of', 'label_te', 'సభ్యుల సంఖ్య తేదీ',
                   'aliases', jsonb_build_array('as on', 'as of', 'members as on'),
                   'help_en', 'Date the member count refers to (needed with a count).', 'help_te', 'సభ్యుల సంఖ్య ఏ తేదీ నాటిదో (సంఖ్యతో తప్పనిసరి).')
            where t.details_kind = 'shg'
          union all
          select 11, jsonb_build_object('key', 'legal_form', 'type', 'choice', 'required', false,
                   'choices', jsonb_build_array('producer_company', 'cooperative', 'society', 'other'),
                   'label_en', 'Legal form', 'label_te', 'చట్టపరమైన రూపం', 'aliases', jsonb_build_array('registered as', 'type of registration'),
                   'help_en', 'producer_company, cooperative, society or other.', 'help_te', 'producer_company, cooperative, society లేదా other.')
            where t.details_kind = 'fpo'
          union all
          select 12, jsonb_build_object('key', 'shareholders_count', 'type', 'integer', 'required', false,
                   'label_en', 'Shareholders (count)', 'label_te', 'వాటాదారుల సంఖ్య',
                   'aliases', jsonb_build_array('shareholders', 'no of shareholders', 'members'),
                   'help_en', 'Number of shareholders (a count; no names).', 'help_te', 'వాటాదారుల సంఖ్య (పేర్లు కాదు).')
            where t.details_kind = 'fpo'
          union all
          select 13, jsonb_build_object('key', 'women_shareholders_count', 'type', 'integer', 'required', false,
                   'label_en', 'Women shareholders (count)', 'label_te', 'మహిళా వాటాదారుల సంఖ్య',
                   'aliases', jsonb_build_array('women shareholders', 'women members'),
                   'help_en', 'Number of women shareholders.', 'help_te', 'మహిళా వాటాదారుల సంఖ్య.')
            where t.details_kind = 'fpo'
          union all
          select 14, jsonb_build_object('key', 'shareholders_as_of', 'type', 'date', 'required', false,
                   'label_en', 'Shareholders as of', 'label_te', 'వాటాదారుల సంఖ్య తేదీ',
                   'aliases', jsonb_build_array('as on', 'as of'),
                   'help_en', 'Date the shareholder counts refer to (needed with a count).', 'help_te', 'వాటాదారుల సంఖ్య ఏ తేదీ నాటిదో (సంఖ్యతో తప్పనిసరి).')
            where t.details_kind = 'fpo'
        ) cols),
       jsonb_build_object('type_code', t.code),
       'inst.institution.read',
       'inst.exchange_stage(uuid)'::regprocedure, 'inst.exchange_commit(uuid)'::regprocedure, 'inst.exchange_rollback(uuid)'::regprocedure,
       t.sort_order
  from inst.institution_types t
on conflict (code) do nothing;
