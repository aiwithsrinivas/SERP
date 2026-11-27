-- Module: field · Field visits, field reports with a minimal form registry, evidence and review
-- (DATABASE_DESIGN §7.4, §8.2; MOBILE_ARCHITECTURE §3, §6, §6.1; CORE_FOUNDATION §14.2, §14.6, §14.8; SECURITY_DESIGN §4, §6).
--
-- Configuration (schema config, platform tables, members read, the Super Admin writes):
--   config.forms           one row per form (key, title te/en, module, purpose, which permissions read / submit it)
--   config.form_versions   versioned JSON field definitions; a published version is immutable (a change = a new version)
-- Data (schema data, district table):
--   data.form_submissions  answers of one form version, validated against that version BY THE DATABASE
--                          (config.form_answer_errors) and, for the forms UI, by the same rules in TypeScript
--                          (@serp/db/forms). client_uuid is unique (offline idempotency).
-- Field operations (schema field, district tables):
--   field.visits           visit log (who, where, when, purpose, notes; GPS only with consent)
--   field.reports          report header + workflow draft -> submitted -> accepted / returned (reason) -> submitted again;
--                          reviewed by holders of field.report.verify, never by the author; optional task_id (no FK:
--                          work.tasks belongs to the tasks slice, the FK is added after the merge)
--   field.report_events    append-only history of a report (written only by the report trigger)
--   field.report_links     IFC consolidation: an IFC report references the accepted CRP reports it summarises
--   field.evidence         files in the private Storage bucket field-evidence (path, sha256, MIME allow-list, size limit
--                          from core.settings, capture time, GPS only with consent), linked to a visit or a report
-- No member personal data anywhere (OPEN_DECISIONS #10): forms carry group-level answers only; the sample definitions
-- have no name, phone, Aadhaar or bank field. Standard columns (§2), RLS through authz.*, no delete policy or grant,
-- geo_path + guard + housekeeping + audit triggers, COMMENT ON everything. The schemas config, data and field stay NOT
-- exposed through the API: staff use the security-invoker portal.field_* functions (next migration, ADR-22).
-- Additive only: new schemas, tables, functions, policies; one configuration update on inst.institution_types.link_roles.

create schema if not exists data;
create schema if not exists field;

comment on schema data is 'Metadata-driven form submissions (DATABASE_DESIGN §7.4): answers validated against their form version. Not exposed through the API; staff use portal.field_* functions.';
comment on schema field is 'Field operations (DATABASE_DESIGN §8): visits, field reports and their history, IFC report links, evidence files (§8.2). Device sync (field.sync_log) belongs to the field app slice. Not exposed through the API; staff use portal.field_* functions.';

grant usage on schema data, field to authenticated, service_role;

-- =============================================================================================
-- Form definitions: validation of a definition and of answers (the single source of the rules in SQL)
-- =============================================================================================

-- A string property of 1..max characters (after trimming).
create function config.form_str_ok(p_value jsonb, p_max integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_value is not null and jsonb_typeof(p_value) = 'string' and length(btrim(p_value #>> '{}')) between 1 and p_max;
$$;

comment on function config.form_str_ok(jsonb, integer) is 'True when a JSON value is a string of 1..p_max characters after trimming (form definition checks).';

-- An optional string property (absent, JSON null or a short string).
create function config.form_opt_str_ok(p_value jsonb, p_max integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_value is null or jsonb_typeof(p_value) = 'null' or config.form_str_ok(p_value, p_max);
$$;

comment on function config.form_opt_str_ok(jsonb, integer) is 'True when an optional JSON property is absent, null or a string of 1..p_max characters.';

create function config.form_definition_problem(p_def jsonb)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_types   constant text[] := array['text', 'number', 'count', 'date', 'select', 'yes_no', 'multi_select'];
  v_common  constant text[] := array['key', 'type', 'label_en', 'label_te', 'help_en', 'help_te', 'required', 'show_if'];
  v_sec     jsonb;
  v_f       jsonb;
  v_opt     jsonb;
  v_keys    text[] := '{}';
  v_secs    text[] := '{}';
  v_vals    text[];
  v_type    text;
  v_key     text;
  v_extra   text[];
  v_bad     text;
  v_cond    jsonb;
  v_n       integer := 0;
begin
  if p_def is null or jsonb_typeof(p_def) <> 'object' then
    return 'the definition is a JSON object';
  end if;
  select k into v_bad from jsonb_object_keys(p_def) k where k not in ('sections', 'note_en', 'note_te') limit 1;
  if v_bad is not null then
    return format('unknown property %s', v_bad);
  end if;
  if not config.form_opt_str_ok(p_def -> 'note_en', 500) or not config.form_opt_str_ok(p_def -> 'note_te', 500) then
    return 'note_en / note_te: up to 500 characters';
  end if;
  if jsonb_typeof(p_def -> 'sections') is distinct from 'array' or jsonb_array_length(p_def -> 'sections') not between 1 and 30 then
    return 'sections: an array of 1 to 30 sections';
  end if;
  for v_sec in select s.value from jsonb_array_elements(p_def -> 'sections') s loop
    if jsonb_typeof(v_sec) <> 'object' then
      return 'a section is an object';
    end if;
    select k into v_bad from jsonb_object_keys(v_sec) k
     where k not in ('key', 'title_en', 'title_te', 'description_en', 'description_te', 'fields') limit 1;
    if v_bad is not null then
      return format('section: unknown property %s', v_bad);
    end if;
    v_key := v_sec ->> 'key';
    if v_key is null or v_key !~ '^[a-z][a-z0-9_]{0,39}$' or v_key = any (v_secs) then
      return format('section key %s: lower-case letters, digits and _ (unique)', coalesce(v_key, '(missing)'));
    end if;
    v_secs := v_secs || v_key;
    if not config.form_str_ok(v_sec -> 'title_en', 200) or not config.form_opt_str_ok(v_sec -> 'title_te', 200)
       or not config.form_opt_str_ok(v_sec -> 'description_en', 500) or not config.form_opt_str_ok(v_sec -> 'description_te', 500) then
      return format('section %s: title_en (1-200) is required; title_te, description_en/te are short texts', v_key);
    end if;
    if jsonb_typeof(v_sec -> 'fields') is distinct from 'array' or jsonb_array_length(v_sec -> 'fields') not between 1 and 60 then
      return format('section %s: fields is an array of 1 to 60 fields', v_key);
    end if;
    for v_f in select f.value from jsonb_array_elements(v_sec -> 'fields') f loop
      v_n := v_n + 1;
      if jsonb_typeof(v_f) <> 'object' then
        return 'a field is an object';
      end if;
      v_key := v_f ->> 'key';
      if v_key is null or v_key !~ '^[a-z][a-z0-9_]{0,39}$' or v_key = any (v_keys) then
        return format('field key %s: lower-case letters, digits and _ (unique in the form)', coalesce(v_key, '(missing)'));
      end if;
      v_type := v_f ->> 'type';
      if v_type is null or not (v_type = any (v_types)) then
        return format('field %s: unknown type %s', v_key, coalesce(v_type, '(missing)'));
      end if;
      v_extra := case v_type
        when 'text' then array['max_length']
        when 'number' then array['min', 'max', 'decimals', 'unit_en', 'unit_te']
        when 'count' then array['min', 'max', 'unit_en', 'unit_te']
        when 'date' then array['not_future']
        when 'select' then array['options']
        when 'multi_select' then array['options', 'min_choices', 'max_choices']
        else '{}'::text[] end;
      select k into v_bad from jsonb_object_keys(v_f) k where not (k = any (v_common || v_extra)) limit 1;
      if v_bad is not null then
        return format('field %s: property %s is not allowed for type %s', v_key, v_bad, v_type);
      end if;
      if not config.form_str_ok(v_f -> 'label_en', 300) or not config.form_opt_str_ok(v_f -> 'label_te', 300)
         or not config.form_opt_str_ok(v_f -> 'help_en', 500) or not config.form_opt_str_ok(v_f -> 'help_te', 500) then
        return format('field %s: label_en (1-300) is required; label_te, help_en/te are short texts', v_key);
      end if;
      if v_f ? 'required' and jsonb_typeof(v_f -> 'required') <> 'boolean' then
        return format('field %s: required is true or false', v_key);
      end if;
      if v_f ? 'show_if' then
        v_cond := v_f -> 'show_if';
        if jsonb_typeof(v_cond) <> 'object' or (select count(*) from jsonb_object_keys(v_cond)) <> 2
           or not (v_cond ? 'field' and v_cond ? 'equals') or not ((v_cond ->> 'field') = any (v_keys))
           or jsonb_typeof(v_cond -> 'equals') not in ('string', 'number', 'boolean') then
          return format('field %s: show_if is {"field": <an earlier field>, "equals": <a text, number or yes/no>}', v_key);
        end if;
      end if;
      if v_type = 'text' and v_f ? 'max_length'
         and (jsonb_typeof(v_f -> 'max_length') <> 'number' or (v_f ->> 'max_length')::numeric not between 1 and 2000
              or (v_f ->> 'max_length')::numeric <> trunc((v_f ->> 'max_length')::numeric)) then
        return format('field %s: max_length is a whole number 1-2000', v_key);
      end if;
      if v_type in ('number', 'count') then
        if (v_f ? 'min' and jsonb_typeof(v_f -> 'min') <> 'number') or (v_f ? 'max' and jsonb_typeof(v_f -> 'max') <> 'number') then
          return format('field %s: min and max are numbers', v_key);
        end if;
        if v_f ? 'min' and v_f ? 'max' and (v_f ->> 'min')::numeric > (v_f ->> 'max')::numeric then
          return format('field %s: min is above max', v_key);
        end if;
        if v_type = 'count' and ((v_f ? 'min' and ((v_f ->> 'min')::numeric < 0 or (v_f ->> 'min')::numeric <> trunc((v_f ->> 'min')::numeric)))
                                 or (v_f ? 'max' and (v_f ->> 'max')::numeric <> trunc((v_f ->> 'max')::numeric))) then
          return format('field %s: a count has whole-number limits from 0', v_key);
        end if;
        if not config.form_opt_str_ok(v_f -> 'unit_en', 30) or not config.form_opt_str_ok(v_f -> 'unit_te', 30) then
          return format('field %s: unit_en / unit_te up to 30 characters', v_key);
        end if;
      end if;
      if v_type = 'number' and v_f ? 'decimals'
         and (jsonb_typeof(v_f -> 'decimals') <> 'number' or (v_f ->> 'decimals') not in ('0', '1', '2', '3', '4')) then
        return format('field %s: decimals is 0-4', v_key);
      end if;
      if v_type = 'date' and v_f ? 'not_future' and jsonb_typeof(v_f -> 'not_future') <> 'boolean' then
        return format('field %s: not_future is true or false', v_key);
      end if;
      if v_type in ('select', 'multi_select') then
        if jsonb_typeof(v_f -> 'options') is distinct from 'array' or jsonb_array_length(v_f -> 'options') not between 1 and 50 then
          return format('field %s: options is an array of 1 to 50 options', v_key);
        end if;
        v_vals := '{}';
        for v_opt in select o.value from jsonb_array_elements(v_f -> 'options') o loop
          if jsonb_typeof(v_opt) <> 'object' or (v_opt ->> 'value') is null or (v_opt ->> 'value') !~ '^[a-z][a-z0-9_]{0,39}$'
             or (v_opt ->> 'value') = any (v_vals) or not config.form_str_ok(v_opt -> 'label_en', 200)
             or not config.form_opt_str_ok(v_opt -> 'label_te', 200)
             or exists (select 1 from jsonb_object_keys(v_opt) k where k not in ('value', 'label_en', 'label_te')) then
            return format('field %s: each option is {"value": <unique code>, "label_en": ..., "label_te": ...}', v_key);
          end if;
          v_vals := v_vals || (v_opt ->> 'value');
        end loop;
      end if;
      if v_type = 'multi_select' then
        if (v_f ? 'min_choices' and (jsonb_typeof(v_f -> 'min_choices') <> 'number' or (v_f ->> 'min_choices')::numeric < 0
                                     or (v_f ->> 'min_choices')::numeric <> trunc((v_f ->> 'min_choices')::numeric)))
           or (v_f ? 'max_choices' and (jsonb_typeof(v_f -> 'max_choices') <> 'number' or (v_f ->> 'max_choices')::numeric < 1
                                        or (v_f ->> 'max_choices')::numeric <> trunc((v_f ->> 'max_choices')::numeric)))
           or (v_f ? 'min_choices' and v_f ? 'max_choices' and (v_f ->> 'min_choices')::numeric > (v_f ->> 'max_choices')::numeric) then
          return format('field %s: min_choices / max_choices are whole numbers, min not above max', v_key);
        end if;
      end if;
      v_keys := v_keys || v_key;
    end loop;
  end loop;
  if v_n > 200 then
    return 'a form has at most 200 fields';
  end if;
  return null;
end;
$$;

comment on function config.form_definition_problem(jsonb) is 'Checks a form definition (DATABASE_DESIGN §7.4): {"sections": [{"key", "title_en", "title_te"?, "description_en/te"?, "fields": [{"key", "type": text | number | count | date | select | yes_no | multi_select, "label_en", "label_te"?, "help_en/te"?, "required"?, "show_if"?: {"field": <earlier field>, "equals": <scalar>}, plus per type: text max_length; number min, max, decimals (0-4), unit_en/te; count min, max, unit_en/te; date not_future; select / multi_select options [{value, label_en, label_te?}]; multi_select min_choices, max_choices}]}], "note_en/te"?}. Unknown properties are refused. Returns null when valid, else the first problem in plain English.';

create function config.validate_form_definition(p_def jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_problem text := config.form_definition_problem(p_def);
begin
  if v_problem is not null then
    raise exception using errcode = '22023', message = 'forms: ' || v_problem;
  end if;
end;
$$;

comment on function config.validate_form_definition(jsonb) is 'Raises 22023 "forms: <problem>" when config.form_definition_problem finds one.';

-- Answers against a definition. Error codes (shared with @serp/db/forms): required, unknown_field, not_shown, type, empty,
-- too_long, min, max, decimals, whole_number, date, future, not_option, duplicate, too_few, too_many.
create function config.form_answer_errors(p_def jsonb, p_answers jsonb, p_complete boolean)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_errors  jsonb := '{}'::jsonb;
  v_shown   text[] := '{}';
  v_all     text[] := '{}';
  v_f       jsonb;
  v_key     text;
  v_type    text;
  v_v       jsonb;
  v_n       numeric;
  v_d       date;
  v_s       text;
  v_today   date := (now() at time zone 'Asia/Kolkata')::date;
  v_opts    text[];
  v_items   text[];
  v_cond    jsonb;
  v_visible boolean;
  v_k       text;
begin
  if p_answers is null or jsonb_typeof(p_answers) <> 'object' then
    return jsonb_build_object('_form', 'type');
  end if;
  for v_f in
    select f.value
      from jsonb_array_elements(p_def -> 'sections') with ordinality s(value, sn)
      cross join lateral jsonb_array_elements(s.value -> 'fields') with ordinality f(value, fn)
     order by s.sn, f.fn
  loop
    v_key := v_f ->> 'key';
    v_type := v_f ->> 'type';
    v_all := v_all || v_key;
    v_v := p_answers -> v_key;
    if v_v is not null and jsonb_typeof(v_v) = 'null' then
      v_v := null;
    end if;
    v_cond := v_f -> 'show_if';
    v_visible := v_cond is null or coalesce((v_cond ->> 'field') = any (v_shown) and (p_answers -> (v_cond ->> 'field')) = (v_cond -> 'equals'), false);
    if not v_visible then
      if v_v is not null then
        v_errors := v_errors || jsonb_build_object(v_key, 'not_shown');
      end if;
      continue;
    end if;
    v_shown := v_shown || v_key;
    if v_v is null or (v_type = 'multi_select' and jsonb_typeof(v_v) = 'array' and jsonb_array_length(v_v) = 0) then
      if p_complete and coalesce((v_f ->> 'required')::boolean, false) then
        v_errors := v_errors || jsonb_build_object(v_key, 'required');
      end if;
      continue;
    end if;
    if v_type = 'text' then
      if jsonb_typeof(v_v) <> 'string' then
        v_errors := v_errors || jsonb_build_object(v_key, 'type');
      elsif btrim(v_v #>> '{}') = '' then
        v_errors := v_errors || jsonb_build_object(v_key, 'empty');
      elsif length(v_v #>> '{}') > coalesce((v_f ->> 'max_length')::integer, 300) then
        v_errors := v_errors || jsonb_build_object(v_key, 'too_long');
      end if;
    elsif v_type in ('number', 'count') then
      if jsonb_typeof(v_v) <> 'number' then
        v_errors := v_errors || jsonb_build_object(v_key, 'type');
        continue;
      end if;
      v_n := (v_v #>> '{}')::numeric;
      if v_type = 'count' and v_n <> trunc(v_n) then
        v_errors := v_errors || jsonb_build_object(v_key, 'whole_number');
      elsif v_n < coalesce((v_f ->> 'min')::numeric, case when v_type = 'count' then 0 end) then
        v_errors := v_errors || jsonb_build_object(v_key, 'min');
      elsif v_f ? 'max' and v_n > (v_f ->> 'max')::numeric then
        v_errors := v_errors || jsonb_build_object(v_key, 'max');
      elsif v_type = 'number' and v_n <> round(v_n, coalesce((v_f ->> 'decimals')::integer, 2)) then
        v_errors := v_errors || jsonb_build_object(v_key, 'decimals');
      end if;
    elsif v_type = 'date' then
      v_s := case when jsonb_typeof(v_v) = 'string' then v_v #>> '{}' end;
      v_d := null;
      if v_s ~ '^\d{4}-\d{2}-\d{2}$' then
        begin
          v_d := v_s::date;
        exception when others then
          v_d := null;
        end;
      end if;
      if v_d is null or to_char(v_d, 'YYYY-MM-DD') <> v_s then
        v_errors := v_errors || jsonb_build_object(v_key, 'date');
      elsif coalesce((v_f ->> 'not_future')::boolean, false) and v_d > v_today then
        v_errors := v_errors || jsonb_build_object(v_key, 'future');
      end if;
    elsif v_type = 'yes_no' then
      if jsonb_typeof(v_v) <> 'boolean' then
        v_errors := v_errors || jsonb_build_object(v_key, 'type');
      end if;
    elsif v_type in ('select', 'multi_select') then
      select array_agg(o ->> 'value') into v_opts from jsonb_array_elements(v_f -> 'options') o;
      if v_type = 'select' then
        if jsonb_typeof(v_v) <> 'string' then
          v_errors := v_errors || jsonb_build_object(v_key, 'type');
        elsif not ((v_v #>> '{}') = any (v_opts)) then
          v_errors := v_errors || jsonb_build_object(v_key, 'not_option');
        end if;
      else
        if jsonb_typeof(v_v) <> 'array' or exists (select 1 from jsonb_array_elements(v_v) e where jsonb_typeof(e) <> 'string') then
          v_errors := v_errors || jsonb_build_object(v_key, 'type');
          continue;
        end if;
        select array_agg(e #>> '{}') into v_items from jsonb_array_elements(v_v) e;
        if exists (select 1 from unnest(v_items) i where not (i = any (v_opts))) then
          v_errors := v_errors || jsonb_build_object(v_key, 'not_option');
        elsif (select count(distinct i) from unnest(v_items) i) <> cardinality(v_items) then
          v_errors := v_errors || jsonb_build_object(v_key, 'duplicate');
        elsif v_f ? 'min_choices' and cardinality(v_items) < (v_f ->> 'min_choices')::integer then
          v_errors := v_errors || jsonb_build_object(v_key, 'too_few');
        elsif v_f ? 'max_choices' and cardinality(v_items) > (v_f ->> 'max_choices')::integer then
          v_errors := v_errors || jsonb_build_object(v_key, 'too_many');
        end if;
      end if;
    end if;
  end loop;
  for v_k in select k from jsonb_object_keys(p_answers) k loop
    if not (v_k = any (v_all)) then
      v_errors := v_errors || jsonb_build_object(v_k, 'unknown_field');
    end if;
  end loop;
  return v_errors;
end;
$$;

comment on function config.form_answer_errors(jsonb, jsonb, boolean) is 'Checks answers (a JSON object: text = string, number / count = number, date = "YYYY-MM-DD", select = option value, yes_no = true/false, multi_select = array of option values; absent or null = not answered) against a form definition, in form order. A field whose show_if does not hold is skipped and must not be answered. p_complete = true for a sent submission (required fields must be answered); drafts are checked for types and limits only. Returns {field_key: error_code} ({} = valid). Codes: required, unknown_field, not_shown, type, empty, too_long, min, max, decimals, whole_number, date, future (IST), not_option, duplicate, too_few, too_many. The same rules are implemented in @serp/db/forms (answerErrors) for the forms UI.';

-- =============================================================================================
-- config.forms (platform table)
-- =============================================================================================
create table config.forms (
  key                  text primary key check (key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(key) <= 80),
  module_key           text not null check (module_key ~ '^[a-z][a-z0-9-]*$'),
  purpose              text not null check (purpose in ('field_report', 'ifc_consolidated')),
  title_en             text not null check (length(btrim(title_en)) between 1 and 200),
  title_te             text check (title_te is null or length(title_te) <= 200),
  description_en       text check (description_en is null or length(description_en) <= 1000),
  description_te       text check (description_te is null or length(description_te) <= 1000),
  read_permission      text not null check (read_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  submit_permission    text not null check (submit_permission ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  is_sample            boolean not null default false,
  sort_order           integer not null default 100,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system        text not null default 'platform',
  source_record_id     text,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz
);

comment on table config.forms is 'Form registry (DATABASE_DESIGN §7.4): one row per form, e.g. a field report format. The questions live in versioned config.form_versions. Configuration, managed by the Super Admin (permission config.form.manage; no form builder screen until Wave 4). Platform table (state forms only in slice 1; district forms come with the form builder, OPEN_DECISIONS #243); members read.';
comment on column config.forms.key is 'Stable form key <module>.<name>, e.g. field.visit_note_sample; referenced by work.task_templates.form_key.';
comment on column config.forms.module_key is 'Module that uses the form (core.modules.key), e.g. field.';
comment on column config.forms.purpose is 'field_report (a CRP / field staff report) | ifc_consolidated (an IFC report that pulls in accepted CRP reports, field.report_links).';
comment on column config.forms.title_en is 'Form title in English.';
comment on column config.forms.title_te is 'Form title in Telugu; null = the English title is shown.';
comment on column config.forms.description_en is 'What the form is for (English).';
comment on column config.forms.description_te is 'What the form is for (Telugu).';
comment on column config.forms.read_permission is 'Permission code that reads submissions of this form in scope (authz.can over the submission''s place); the author always reads their own.';
comment on column config.forms.submit_permission is 'Permission code needed to fill in and send this form (authz.can over the submission''s place).';
comment on column config.forms.is_sample is 'True for a sample definition the platform team wrote because SERP has not supplied the official format yet (OPEN_DECISIONS #240). Shown with a "Sample form" label.';
comment on column config.forms.sort_order is 'Display order in the form chooser.';
comment on column config.forms.record_status is 'active | inactive (not offered for new reports) | merged | deleted.';
comment on column config.forms.source_system is 'Origin of the row: platform (this migration) unless added later by the Super Admin.';
comment on column config.forms.source_record_id is 'Id in the source, when imported.';
comment on column config.forms.created_at is 'When the row was created.';
comment on column config.forms.created_by is 'auth.users id that created the row; null for migrations.';
comment on column config.forms.updated_at is 'When the row was last changed.';
comment on column config.forms.updated_by is 'auth.users id that last changed the row.';
comment on column config.forms.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.forms.deleted_at is 'Soft-delete time; forms are retired by record_status, not deleted.';

create unique index forms_source_idx on config.forms (source_system, source_record_id) where source_record_id is not null;

-- =============================================================================================
-- config.form_versions (platform table; published versions immutable)
-- =============================================================================================
create table config.form_versions (
  id                   uuid primary key default gen_random_uuid(),
  form_key             text not null references config.forms (key),
  version              integer not null check (version between 1 and 9999),
  status               text not null default 'draft' check (status in ('draft', 'published', 'retired')),
  definition           jsonb not null,
  change_note          text check (change_note is null or length(change_note) <= 500),
  published_at         timestamptz,
  retired_at           timestamptz,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system        text not null default 'platform',
  source_record_id     text,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz,
  constraint form_versions_key_version unique (form_key, version),
  constraint form_versions_published_stamped check (status = 'draft' or published_at is not null)
);

comment on table config.form_versions is 'Versions of a form (DATABASE_DESIGN §7.4): the JSON field definitions (sections, fields, types, limits, options, required flags, te/en labels, show_if). A published version is immutable: a change is a new version, and submissions keep pointing at the version they were filled against. Only published versions can be filled in. Members read; the Super Admin writes (config.tg_form_version_guard validates).';
comment on column config.form_versions.id is 'Version id (referenced by data.form_submissions).';
comment on column config.form_versions.form_key is 'The form (config.forms.key).';
comment on column config.form_versions.version is 'Version number, 1, 2, ... per form.';
comment on column config.form_versions.status is 'draft (being prepared, editable) | published (offered, immutable) | retired (no new submissions; old ones stay valid).';
comment on column config.form_versions.definition is 'Field definitions, validated by config.form_definition_problem (format in that function''s comment and in DATABASE_DESIGN §7.4).';
comment on column config.form_versions.change_note is 'What changed against the previous version.';
comment on column config.form_versions.published_at is 'When the version was published (set by the guard).';
comment on column config.form_versions.retired_at is 'When the version was retired (set by the guard).';
comment on column config.form_versions.record_status is 'active | inactive | merged | deleted.';
comment on column config.form_versions.source_system is 'Origin of the row: platform (this migration) unless added later by the Super Admin.';
comment on column config.form_versions.source_record_id is 'Id in the source, e.g. form:<key>:v<version> for seeded versions.';
comment on column config.form_versions.created_at is 'When the row was created.';
comment on column config.form_versions.created_by is 'auth.users id that created the row; null for migrations.';
comment on column config.form_versions.updated_at is 'When the row was last changed.';
comment on column config.form_versions.updated_by is 'auth.users id that last changed the row.';
comment on column config.form_versions.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column config.form_versions.deleted_at is 'Soft-delete time; versions are retired, not deleted.';

create unique index form_versions_source_idx on config.form_versions (source_system, source_record_id) where source_record_id is not null;
create index form_versions_published_idx on config.form_versions (form_key, version) where status = 'published';

create function config.tg_form_version_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform config.validate_form_definition(new.definition);
    if new.status = 'retired' then
      raise exception using errcode = '22023', message = 'forms: a new version starts as draft or published';
    end if;
    new.published_at := case when new.status = 'published' then now() end;
    new.retired_at := null;
    return new;
  end if;
  if old.status in ('published', 'retired') then
    if new.form_key is distinct from old.form_key or new.version is distinct from old.version
       or new.definition is distinct from old.definition or new.published_at is distinct from old.published_at then
      raise exception using errcode = '42501', message = 'forms: a published version is never changed; make a new version';
    end if;
    if old.status = 'retired' and new.status <> 'retired' then
      raise exception using errcode = '22023', message = 'forms: a retired version stays retired';
    end if;
    if new.status = 'draft' then
      raise exception using errcode = '22023', message = 'forms: a published version cannot go back to draft';
    end if;
    new.retired_at := case when new.status = 'retired' then coalesce(old.retired_at, now()) end;
    return new;
  end if;
  -- draft
  if new.form_key is distinct from old.form_key then
    raise exception using errcode = '42501', message = 'forms: a version belongs to its form';
  end if;
  perform config.validate_form_definition(new.definition);
  if new.status = 'retired' then
    raise exception using errcode = '22023', message = 'forms: publish a draft before retiring it';
  end if;
  new.published_at := case when new.status = 'published' then now() end;
  new.retired_at := null;
  return new;
end;
$$;

comment on function config.tg_form_version_guard() is 'BEFORE INSERT/UPDATE on config.form_versions: validates the definition; a draft may change; publishing stamps published_at; a published version is immutable except published -> retired (retired_at stamped).';

-- Seeded definitions are inserted before the trigger exists for nothing: the guard checks them too.
create trigger forms_20_housekeeping before insert or update on config.forms for each row execute function core.tg_row_housekeeping();
create trigger forms_90_audit after insert or update or delete on config.forms for each row execute function audit.tg_row_change('key', '', '');
create trigger form_versions_10_guard before insert or update on config.form_versions for each row execute function config.tg_form_version_guard();
create trigger form_versions_20_housekeeping before insert or update on config.form_versions for each row execute function core.tg_row_housekeeping();
create trigger form_versions_90_audit after insert or update or delete on config.form_versions for each row execute function audit.tg_row_change('id', '', '');

-- =============================================================================================
-- Read / submit rules of a form (security definer helpers for RLS; authz schema = unexposed)
-- =============================================================================================
create function authz.can_submit_form(p_form_key text, p_district_id uuid, p_geo_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from config.forms f
                  where f.key = p_form_key and f.deleted_at is null
                    and authz.can(f.submit_permission, p_district_id, p_geo_path));
$$;

comment on function authz.can_submit_form(text, uuid, extensions.ltree) is 'True when the caller holds the form''s submit_permission over the place (config.forms is configuration; RLS of data.form_submissions).';

create function authz.can_read_form_submission(p_form_key text, p_district_id uuid, p_geo_path extensions.ltree, p_created_by uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (p_created_by = (select auth.uid()) and authz.is_member())
      or exists (select 1 from config.forms f
                  where f.key = p_form_key and authz.can(f.read_permission, p_district_id, p_geo_path));
$$;

comment on function authz.can_read_form_submission(text, uuid, extensions.ltree, uuid) is 'Read rule of data.form_submissions: the author (while a member) or a holder of the form''s read_permission over the place.';

-- =============================================================================================
-- data.form_submissions (district table)
-- =============================================================================================
create table data.form_submissions (
  id               uuid primary key default gen_random_uuid(),
  form_version_id  uuid not null references config.form_versions (id),
  form_key         text not null references config.forms (key),
  form_version     integer not null,
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid not null references geo.geo_units (id),
  geo_path         extensions.ltree,
  answers          jsonb not null default '{}'::jsonb,
  state            text not null default 'draft' check (state in ('draft', 'final')),
  finalized_at     timestamptz,
  previous_id      uuid references data.form_submissions (id),
  client_uuid      uuid,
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
  deleted_at       timestamptz,
  constraint form_submissions_final_stamped check (state = 'draft' or finalized_at is not null),
  constraint form_submissions_answers_object check (jsonb_typeof(answers) = 'object')
);

comment on table data.form_submissions is 'Answers of one form version (DATABASE_DESIGN §7.4), e.g. the answers of a field report. Validated by the database against the version (config.form_answer_errors: drafts for types and limits, a final submission also for required answers). A final submission is never changed: a correction is a new submission with previous_id. client_uuid is unique (offline idempotency, MOBILE_ARCHITECTURE §3). Read by the author or a holder of the form''s read permission; written by its author with the form''s submit permission.';
comment on column data.form_submissions.form_version_id is 'The published version the answers were given against (fixed).';
comment on column data.form_submissions.form_key is 'The form (set from the version by the guard).';
comment on column data.form_submissions.form_version is 'Version number (set from the version by the guard).';
comment on column data.form_submissions.answers is 'Answers keyed by field key: text = string, number / count = number, date = YYYY-MM-DD, select = option value, yes_no = boolean, multi_select = array of option values. Never personal data about members.';
comment on column data.form_submissions.state is 'draft (being filled in; answers may change) | final (sent; immutable).';
comment on column data.form_submissions.finalized_at is 'When the submission was sent (set by the guard).';
comment on column data.form_submissions.previous_id is 'The submission this one corrects (a returned report sent again = a new version linked to the original).';
comment on column data.form_submissions.client_uuid is 'Idempotency key from the client (offline field app, retries): unique, so a retry never duplicates a submission.';

create unique index form_submissions_client_uuid_idx on data.form_submissions (client_uuid) where client_uuid is not null;
create index form_submissions_district_idx on data.form_submissions (district_id);
create index form_submissions_geo_path_gist on data.form_submissions using gist (geo_path);
create index form_submissions_version_idx on data.form_submissions (form_version_id);
create unique index form_submissions_source_idx on data.form_submissions (source_system, source_record_id) where source_record_id is not null;

create function data.tg_submission_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_version record;
  v_errors  jsonb;
  v_first   text;
  v_meta    text[] := array['trust_level', 'geo_unit_id', 'geo_path', 'updated_at', 'updated_by', 'row_version'];
begin
  if tg_op = 'UPDATE' then
    if pg_trigger_depth() > 1 and old.state = 'final' then
      if (to_jsonb(new) - v_meta) is distinct from (to_jsonb(old) - v_meta) then
        raise exception using errcode = '42501', message = 'forms: a sent submission is never changed';
      end if;
      return new;
    end if;
    if old.state = 'final' then
      raise exception using errcode = '42501', message = 'forms: a sent submission is never changed; send a correction';
    end if;
    if new.form_version_id is distinct from old.form_version_id or new.previous_id is distinct from old.previous_id
       or new.client_uuid is distinct from old.client_uuid or new.district_id is distinct from old.district_id then
      raise exception using errcode = '42501', message = 'forms: the form version of a submission is fixed';
    end if;
    if v_uid is not null and old.created_by is distinct from v_uid then
      raise exception using errcode = '42501', message = 'forms: only the author changes a draft';
    end if;
    if new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'forms: the trust level follows the review';
    end if;
  end if;
  select v.form_key, v.version, v.status, v.definition into v_version
    from config.form_versions v where v.id = new.form_version_id and v.deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'forms: unknown form version';
  end if;
  if tg_op = 'INSERT' then
    if v_version.status <> 'published' then
      raise exception using errcode = '22023', message = 'forms: only a published form version can be filled in';
    end if;
    new.trust_level := 'reported';
    if new.previous_id is not null and not exists (
         select 1 from data.form_submissions p
          where p.id = new.previous_id and p.form_key = v_version.form_key and p.state = 'final' and p.district_id = new.district_id) then
      raise exception using errcode = '22023', message = 'forms: a correction follows a sent submission of the same form';
    end if;
  end if;
  new.form_key := v_version.form_key;
  new.form_version := v_version.version;
  new.answers := coalesce(new.answers, '{}'::jsonb);
  v_errors := config.form_answer_errors(v_version.definition, new.answers, new.state = 'final');
  if v_errors <> '{}'::jsonb then
    select k into v_first from jsonb_object_keys(v_errors) k order by k limit 1;
    raise exception using errcode = '22023',
      message = format('forms: answer %s: %s', v_first, v_errors ->> v_first),
      detail = v_errors::text;
  end if;
  new.finalized_at := case when new.state = 'final' then coalesce(new.finalized_at, now()) end;
  return new;
end;
$$;

comment on function data.tg_submission_guard() is 'BEFORE INSERT/UPDATE on data.form_submissions: only published versions are filled in; form key and version copied from the version; answers checked with config.form_answer_errors (required ones only for a final submission), the first error raised as 22023 "forms: answer <key>: <code>" with every error as JSON in DETAIL; a draft is changed only by its author; a final submission never changes (trust level and the place may follow from the report''s trigger only); a correction (previous_id) follows a sent submission of the same form.';

-- =============================================================================================
-- Shared field helpers
-- =============================================================================================

-- Place of a visit / report subject (the subject''s own geography in the same district).
create function field.subject_geo(p_district_id uuid, p_subject_type text, p_subject_id uuid)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_geo uuid;
begin
  if p_subject_type is null and p_subject_id is null then
    return null;
  end if;
  if p_subject_type is null or p_subject_id is null then
    raise exception using errcode = '22023', message = 'field: a subject has a type and an id';
  end if;
  case p_subject_type
    when 'institution' then
      select i.geo_unit_id into v_geo from inst.institutions i where i.id = p_subject_id and i.district_id = p_district_id and i.deleted_at is null;
    when 'ifc_cluster' then
      select c.geo_unit_id into v_geo from ifc.clusters c where c.id = p_subject_id and c.district_id = p_district_id and c.deleted_at is null;
    when 'chc_centre' then
      select c.geo_unit_id into v_geo from chc.centres c where c.id = p_subject_id and c.district_id = p_district_id and c.deleted_at is null;
    when 'project_unit' then
      select u.geo_unit_id into v_geo from proj.units u where u.id = p_subject_id and u.district_id = p_district_id and u.deleted_at is null;
    else
      raise exception using errcode = '22023', message = 'field: unknown kind of subject';
  end case;
  if v_geo is null then
    raise exception using errcode = '23503', message = 'field: the subject is not a current record of this district';
  end if;
  return v_geo;
end;
$$;

comment on function field.subject_geo(uuid, text, uuid) is 'Geography (geo_unit_id) of a visit or report subject: an institution (inst.institutions), an IFC cluster, a CHC centre or a project unit of the same district; null when there is no subject. 22023 for an unknown kind, 23503 when the record is not a current one of the district. Security definer: the caller''s right to work at that place is checked by the table''s RLS on the resulting geo_path.';

-- Location (GPS) rules shared by visits and evidence (SECURITY_DESIGN §6: only with consent).
create function field.check_location(p_consent boolean, p_precision text, p_lat numeric, p_lon numeric, p_accuracy numeric)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if (p_lat is null) <> (p_lon is null) then
    raise exception using errcode = '22023', message = 'field: a location has a latitude and a longitude';
  end if;
  if p_lat is not null and not coalesce(p_consent, false) then
    raise exception using errcode = '22023', message = 'field: a location is kept only with the person''s consent';
  end if;
  if p_lat is null and (p_precision <> 'none' or p_accuracy is not null) then
    raise exception using errcode = '22023', message = 'field: no location, so no precision or accuracy';
  end if;
  if p_lat is not null and p_precision not in ('coarse', 'exact') then
    raise exception using errcode = '22023', message = 'field: say whether the location is coarse or exact';
  end if;
  if p_lat is not null and (p_lat not between -90 and 90 or p_lon not between -180 and 180) then
    raise exception using errcode = '22023', message = 'field: the location is not a valid point';
  end if;
end;
$$;

comment on function field.check_location(boolean, text, numeric, numeric, numeric) is 'Location rules (SECURITY_DESIGN §6): a point only with consent; precision none (no point) | coarse (rounded to 0.01 degree, about 1 km, by the table guard) | exact; valid latitude / longitude.';

-- =============================================================================================
-- field.visits
-- =============================================================================================
create table field.visits (
  id                 uuid primary key default gen_random_uuid(),
  district_id        uuid not null references core.districts (id),
  geo_unit_id        uuid not null references geo.geo_units (id),
  geo_path           extensions.ltree,
  visitor_id         uuid references auth.users (id) on delete set null,
  visited_on         date not null,
  purpose            text not null check (purpose in ('monitoring', 'verification', 'joint_inspection', 'handholding', 'fund_verification')),
  subject_type       text check (subject_type is null or subject_type in ('institution', 'ifc_cluster', 'chc_centre', 'project_unit')),
  subject_id         uuid,
  notes              text check (notes is null or length(notes) <= 2000),
  location_consent   boolean not null default false,
  location_precision text not null default 'none' check (location_precision in ('none', 'coarse', 'exact')),
  latitude           numeric(8, 5),
  longitude          numeric(8, 5),
  accuracy_m         numeric(7, 1) check (accuracy_m is null or accuracy_m between 0 and 100000),
  task_id            uuid,
  source             text not null default 'portal' check (source in ('portal', 'field_app')),
  client_uuid        uuid,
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
  deleted_at         timestamptz,
  constraint visits_subject_pair check ((subject_type is null) = (subject_id is null))
);

comment on table field.visits is 'Visit log (DATABASE_DESIGN §8.2, CORE_FOUNDATION §14.2): who visited, where (a place, optionally a subject: institution, IFC cluster, CHC centre or project unit), when, purpose and notes. GPS only with the visitor''s consent (coarse or exact). Read by the visitor and by holders of field.visit.read over the place; recorded with field.visit.create; changed only by the visitor.';
comment on column field.visits.geo_unit_id is 'Place of the visit (a subject''s own place when a subject is named); drives RLS.';
comment on column field.visits.visitor_id is 'Who visited (the signed-in user; set by the guard).';
comment on column field.visits.visited_on is 'Date of the visit (IST; not in the future).';
comment on column field.visits.purpose is 'monitoring | verification | joint_inspection | handholding (and training) | fund_verification (CORE_FOUNDATION §14.2).';
comment on column field.visits.subject_type is 'What was visited, when more than a place: institution | ifc_cluster | chc_centre | project_unit.';
comment on column field.visits.subject_id is 'Id of the subject (same district; checked by field.subject_geo).';
comment on column field.visits.notes is 'Findings and next actions in the visitor''s words (no personal data about members).';
comment on column field.visits.location_consent is 'True when the visitor agreed to keep the location (SECURITY_DESIGN §6). Without it no point is stored.';
comment on column field.visits.location_precision is 'none | coarse (rounded to 0.01 degree, about 1 km) | exact.';
comment on column field.visits.latitude is 'Latitude (WGS 84), only with consent.';
comment on column field.visits.longitude is 'Longitude (WGS 84), only with consent.';
comment on column field.visits.accuracy_m is 'Accuracy of the point in metres as the device reported it.';
comment on column field.visits.task_id is 'Optional work.tasks row this visit belongs to (visit plan). No foreign key yet: the tasks slice adds it after the merge (OPEN_DECISIONS #246).';
comment on column field.visits.source is 'portal | field_app.';
comment on column field.visits.client_uuid is 'Idempotency key from the client (offline field app): unique, so a retry never duplicates a visit.';

create unique index visits_client_uuid_idx on field.visits (client_uuid) where client_uuid is not null;
create index visits_district_idx on field.visits (district_id, visited_on);
create index visits_geo_path_gist on field.visits using gist (geo_path);
create index visits_visitor_idx on field.visits (visitor_id);
create unique index visits_source_idx on field.visits (source_system, source_record_id) where source_record_id is not null;

create function field.tg_visit_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_geo   uuid;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if tg_op = 'UPDATE' then
    if v_uid is not null and old.visitor_id is distinct from v_uid then
      raise exception using errcode = '42501', message = 'field: only the visitor changes a visit';
    end if;
    if new.visitor_id is distinct from old.visitor_id or new.client_uuid is distinct from old.client_uuid
       or new.district_id is distinct from old.district_id or new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'field: the visitor and district of a visit are fixed';
    end if;
  else
    if v_uid is not null then
      new.visitor_id := v_uid;
    end if;
    new.trust_level := 'reported';
  end if;
  if new.visited_on > v_today then
    raise exception using errcode = '22023', message = 'field: the visit date cannot be in the future';
  end if;
  v_geo := field.subject_geo(new.district_id, new.subject_type, new.subject_id);
  if v_geo is not null then
    new.geo_unit_id := v_geo;
  end if;
  perform field.check_location(new.location_consent, new.location_precision, new.latitude, new.longitude, new.accuracy_m);
  if new.location_precision = 'coarse' then
    new.latitude := round(new.latitude, 2);
    new.longitude := round(new.longitude, 2);
  end if;
  new.data_class := case when new.location_precision = 'exact' then 'restricted'::core.data_class else 'internal'::core.data_class end;
  return new;
end;
$$;

comment on function field.tg_visit_guard() is 'BEFORE INSERT/UPDATE on field.visits: the visitor is the signed-in user (changes only by the visitor); date not in the future (IST); a subject sets the place from its own record (same district); location only with consent, coarse points rounded to 0.01 degree; an exact point makes the row restricted (SECURITY_DESIGN §6).';

-- =============================================================================================
-- field.reports
-- =============================================================================================
create table field.reports (
  id                  uuid primary key default gen_random_uuid(),
  district_id         uuid not null references core.districts (id),
  geo_unit_id         uuid not null references geo.geo_units (id),
  geo_path            extensions.ltree,
  kind                text not null check (kind in ('field_report', 'ifc_consolidated')),
  form_key            text not null references config.forms (key),
  form_submission_id  uuid not null references data.form_submissions (id),
  version             integer not null default 1 check (version between 1 and 999),
  reporter_id         uuid references auth.users (id) on delete set null,
  subject_type        text check (subject_type is null or subject_type in ('institution', 'ifc_cluster', 'chc_centre', 'project_unit')),
  subject_id          uuid,
  period_start        date not null,
  period_end          date not null,
  status              text not null default 'draft' check (status in ('draft', 'submitted', 'accepted', 'returned')),
  submitted_at        timestamptz,
  first_submitted_at  timestamptz,
  reviewed_by         uuid references auth.users (id) on delete set null,
  reviewed_at         timestamptz,
  review_note         text check (review_note is null or length(review_note) <= 1000),
  visit_id            uuid references field.visits (id),
  task_id             uuid,
  source              text not null default 'portal' check (source in ('portal', 'field_app')),
  client_uuid         uuid,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level         core.trust_level not null default 'reported',
  data_class          core.data_class not null default 'internal',
  source_system       text not null default 'portal',
  source_record_id    text,
  import_batch_id     uuid,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint reports_subject_pair check ((subject_type is null) = (subject_id is null)),
  constraint reports_period check (period_end >= period_start and period_end - period_start <= 366),
  constraint reports_submitted_stamped check (status = 'draft' or submitted_at is not null),
  constraint reports_reviewed_stamped check (status not in ('accepted', 'returned') or reviewed_at is not null)
);

comment on table field.reports is 'Field report header (DATABASE_DESIGN §8.2, MOBILE_ARCHITECTURE §6.1): the reporter, the form and its current submission (data.form_submissions), the period, the subject geography and the workflow field_report: draft -> submitted -> accepted | returned (with a reason) -> submitted again as a new version. Reviewed by holders of field.report.verify over the place, never by the reporter. Optional task_id: submitting closes the task through the tasks slice''s work.complete_from_report when that function exists. Read by the reporter and by holders of field.report.read over the place.';
comment on column field.reports.geo_unit_id is 'Place the report is about (the subject''s place when a subject is named); drives RLS and the review queue.';
comment on column field.reports.kind is 'field_report (a CRP / field staff report) | ifc_consolidated (an IFC report that pulls in accepted CRP reports); from the form''s purpose.';
comment on column field.reports.form_key is 'The form (fixed; from the submission).';
comment on column field.reports.form_submission_id is 'The current submission (answers). A report sent again after a return points at the new version; earlier ones stay linked through previous_id.';
comment on column field.reports.version is 'Version of the answers: 1, then +1 each time a returned report is corrected.';
comment on column field.reports.reporter_id is 'Who reports (the signed-in user; set by the guard).';
comment on column field.reports.subject_type is 'What the report is about, when more than a place: institution | ifc_cluster | chc_centre | project_unit.';
comment on column field.reports.subject_id is 'Id of the subject (same district).';
comment on column field.reports.period_start is 'First day of the period reported on (e.g. the 1st of the month).';
comment on column field.reports.period_end is 'Last day of the period reported on.';
comment on column field.reports.status is 'draft | submitted (waiting for review) | accepted | returned (for correction, with review_note).';
comment on column field.reports.submitted_at is 'When the current version was sent.';
comment on column field.reports.first_submitted_at is 'When the report was first sent (days waiting are counted from submitted_at).';
comment on column field.reports.reviewed_by is 'Who accepted or returned the current version (never the reporter).';
comment on column field.reports.reviewed_at is 'When it was accepted or returned.';
comment on column field.reports.review_note is 'The reviewer''s reason (required when returning; kept as "You asked" while the reporter corrects it).';
comment on column field.reports.visit_id is 'Optional visit the report comes from.';
comment on column field.reports.task_id is 'Optional work.tasks row the report completes (task with a form_key). No foreign key yet: the tasks slice adds it after the merge (OPEN_DECISIONS #246).';
comment on column field.reports.source is 'portal | field_app.';
comment on column field.reports.client_uuid is 'Idempotency key of the report from the client (offline field app): unique, so a retry never duplicates a report.';

create unique index reports_client_uuid_idx on field.reports (client_uuid) where client_uuid is not null;
create unique index reports_submission_idx on field.reports (form_submission_id);
create index reports_district_status_idx on field.reports (district_id, status);
create index reports_geo_path_gist on field.reports using gist (geo_path);
create index reports_reporter_idx on field.reports (reporter_id);
create index reports_period_idx on field.reports (district_id, period_start, period_end);
create unique index reports_source_idx on field.reports (source_system, source_record_id) where source_record_id is not null;

create function field.tg_report_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_sub     record;
  v_purpose text;
  v_geo     uuid;
  v_review  text[] := array['status', 'reviewed_by', 'reviewed_at', 'review_note', 'trust_level', 'updated_at', 'updated_by', 'row_version'];
  v_fixed   text[] := array['id', 'district_id', 'kind', 'form_key', 'reporter_id', 'client_uuid', 'first_submitted_at', 'source',
                            'created_at', 'created_by', 'record_status', 'source_system', 'source_record_id', 'import_batch_id', 'deleted_at'];
  v_col     text;
  v_old     text;
begin
  if tg_op = 'UPDATE' then
    if pg_trigger_depth() > 1 then
      return new;
    end if;
    v_old := old.status;
  end if;

  if v_old = 'submitted' and new.status in ('accepted', 'returned') then
    -- Review: nothing else changes.
    if (to_jsonb(new) - v_review) is distinct from (to_jsonb(old) - v_review) then
      raise exception using errcode = '42501', message = 'field: a review changes only the decision';
    end if;
    if v_uid is not null then
      if not authz.can('field.report.verify', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'field: reviewing needs field.report.verify';
      end if;
      if old.reporter_id is not distinct from v_uid then
        raise exception using errcode = '42501', message = 'field: you cannot review your own report';
      end if;
    end if;
    new.review_note := nullif(btrim(coalesce(new.review_note, '')), '');
    if new.status = 'returned' and new.review_note is null then
      raise exception using errcode = '22023', message = 'field: say why the report is returned';
    end if;
    new.reviewed_by := v_uid;
    new.reviewed_at := now();
    new.trust_level := case when new.status = 'accepted' then 'verified'::core.trust_level else 'reported'::core.trust_level end;
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if v_uid is not null and old.reporter_id is distinct from v_uid then
      raise exception using errcode = '42501', message = 'field: only the reporter changes a report';
    end if;
    if old.status not in ('draft', 'returned') then
      raise exception using errcode = '22023', message = 'field: a report waiting for review or accepted is not changed';
    end if;
    if new.status not in ('draft', 'submitted', 'returned') or (old.status = 'draft' and new.status = 'returned') then
      raise exception using errcode = '22023', message = 'field: the reporter saves or sends the report; the reviewer decides';
    end if;
    foreach v_col in array v_fixed loop
      if (to_jsonb(new) -> v_col) is distinct from (to_jsonb(old) -> v_col) then
        raise exception using errcode = '42501', message = format('field: %s of a report is fixed', v_col);
      end if;
    end loop;
    if new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'field: the trust level follows the review';
    end if;
    if old.status = 'returned' and new.form_submission_id is not distinct from old.form_submission_id
       and exists (select 1 from field.report_events e where e.report_id = old.id and e.kind = 'returned' and e.version = old.version) then
      raise exception using errcode = '22023', message = 'field: a returned report is corrected as a new version';
    end if;
    if new.form_submission_id is distinct from old.form_submission_id then
      if old.status <> 'returned' or not exists (
           select 1 from data.form_submissions s where s.id = new.form_submission_id and s.previous_id = old.form_submission_id) then
        raise exception using errcode = '22023', message = 'field: a new version corrects the returned one';
      end if;
      new.version := old.version + 1;
    else
      new.version := old.version;
    end if;
  else
    -- INSERT
    if v_uid is not null then
      new.reporter_id := v_uid;
    end if;
    if new.status not in ('draft', 'submitted') then
      raise exception using errcode = '22023', message = 'field: a new report is a draft or sent';
    end if;
    new.version := 1;
    new.trust_level := 'reported';
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.review_note := null;
  end if;

  select s.form_key, s.state, s.created_by, s.district_id, s.geo_unit_id, s.previous_id into v_sub
    from data.form_submissions s where s.id = new.form_submission_id;
  if not found or v_sub.district_id <> new.district_id or (v_uid is not null and v_sub.created_by is distinct from v_uid) then
    raise exception using errcode = '23503', message = 'field: the answers belong to another report';
  end if;
  if tg_op = 'INSERT' and v_sub.previous_id is not null then
    raise exception using errcode = '22023', message = 'field: a new report starts with a first version';
  end if;
  select f.purpose into v_purpose from config.forms f where f.key = v_sub.form_key;
  new.form_key := v_sub.form_key;
  new.kind := v_purpose;
  if (new.status = 'submitted') <> (v_sub.state = 'final') then
    raise exception using errcode = '22023', message = 'field: a sent report has sent answers, a draft has draft answers';
  end if;
  if new.kind = 'ifc_consolidated' and new.subject_type is not null and new.subject_type <> 'ifc_cluster' then
    raise exception using errcode = '22023', message = 'field: an IFC report is about a cluster or a place';
  end if;
  v_geo := field.subject_geo(new.district_id, new.subject_type, new.subject_id);
  if v_geo is not null then
    new.geo_unit_id := v_geo;
  end if;
  if new.geo_unit_id is distinct from v_sub.geo_unit_id then
    raise exception using errcode = '22023', message = 'field: the answers and the report are about the same place';
  end if;
  if new.visit_id is not null and not exists (select 1 from field.visits v where v.id = new.visit_id and v.district_id = new.district_id) then
    raise exception using errcode = '23503', message = 'field: the visit is not in this district';
  end if;
  if new.status = 'submitted' and v_old is distinct from 'submitted' then
    new.submitted_at := now();
    new.first_submitted_at := coalesce(new.first_submitted_at, new.submitted_at);
    new.reviewed_by := null;
    new.reviewed_at := null;
    if tg_op = 'UPDATE' then
      -- The reviewer's last reason stays in the history (field.report_events); the header starts the new review clean.
      new.review_note := null;
    end if;
  elsif new.status <> 'submitted' and tg_op = 'INSERT' then
    new.submitted_at := null;
  end if;
  return new;
end;
$$;

comment on function field.tg_report_guard() is 'BEFORE INSERT/UPDATE on field.reports (workflow field_report). Insert: the reporter is the signed-in user; draft or submitted with matching draft / final answers of the same district by the same user; kind and form from the submission; a subject sets the place; the answers are about the same place. Reporter updates: only draft / returned reports, fixed identity columns; a returned report is corrected as a new submission version (previous_id; version + 1); sending stamps submitted_at. Review: submitted -> accepted | returned by a holder of field.report.verify over the place who is not the reporter, nothing else changing; a return needs a reason; accepted = verified on the trust ladder.';

-- History (append-only) of a report: written only by field.tg_report_history.
create table field.report_events (
  id               uuid primary key default gen_random_uuid(),
  report_id        uuid not null references field.reports (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('created', 'submitted', 'resubmitted', 'accepted', 'returned')),
  version          integer not null,
  note             text check (note is null or length(note) <= 1000),
  actor_id         uuid references auth.users (id) on delete set null,
  occurred_at      timestamptz not null default now(),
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
  deleted_at       timestamptz,
  constraint report_events_never_deleted check (deleted_at is null)
);

comment on table field.report_events is 'History of a field report (MOBILE_ARCHITECTURE §6.1 "every change is logged"): created (saved as a draft), submitted, resubmitted (version n), returned (with the reason) and accepted, with who and when. Append-only, written only by the report trigger; readable by whoever can read the report.';
comment on column field.report_events.report_id is 'The report.';
comment on column field.report_events.geo_unit_id is 'Place of the report (copied); drives RLS.';
comment on column field.report_events.kind is 'created | submitted | resubmitted | accepted | returned.';
comment on column field.report_events.version is 'Version of the answers the step is about.';
comment on column field.report_events.note is 'Reason of a return or note of an acceptance.';
comment on column field.report_events.actor_id is 'Who did it.';
comment on column field.report_events.occurred_at is 'When it happened.';

create index report_events_report_idx on field.report_events (report_id, occurred_at);
create index report_events_district_idx on field.report_events (district_id);
create index report_events_geo_path_gist on field.report_events using gist (geo_path);
create unique index report_events_source_idx on field.report_events (source_system, source_record_id) where source_record_id is not null;

create function field.tg_report_events_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - array['geo_unit_id', 'geo_path', 'updated_at', 'updated_by', 'row_version'])
       is distinct from (to_jsonb(old) - array['geo_unit_id', 'geo_path', 'updated_at', 'updated_by', 'row_version']) then
      raise exception using errcode = '42501', message = 'field: the report history is never changed';
    end if;
    return new;
  end if;
  if pg_trigger_depth() <= 1 and auth.uid() is not null then
    raise exception using errcode = '42501', message = 'field: the report history is written by the report itself';
  end if;
  return new;
end;
$$;

comment on function field.tg_report_events_guard() is 'BEFORE INSERT/UPDATE on field.report_events: rows come only from the report trigger (a signed-in user cannot insert directly) and are never changed (except the place following its report).';

create function field.tg_report_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_kind text;
  v_note text;
  v_old  field.reports;
begin
  if tg_op = 'UPDATE' then
    v_old := old;
  end if;
  if tg_op = 'INSERT' then
    v_kind := case when new.status = 'submitted' then 'submitted' else 'created' end;
  elsif new.status is distinct from v_old.status then
    v_kind := case new.status
      when 'submitted' then case when new.version > 1 then 'resubmitted' else 'submitted' end
      when 'accepted' then 'accepted'
      when 'returned' then 'returned'
      else null end;
    v_note := case when new.status in ('accepted', 'returned') then new.review_note end;
  end if;
  if tg_op = 'UPDATE' and new.geo_unit_id is distinct from v_old.geo_unit_id then
    update field.report_events e set geo_unit_id = new.geo_unit_id, geo_path = new.geo_path where e.report_id = new.id;
  end if;
  if v_kind is not null then
    insert into field.report_events (report_id, district_id, geo_unit_id, kind, version, note, actor_id)
    values (new.id, new.district_id, new.geo_unit_id, v_kind, new.version, v_note, coalesce(auth.uid(), new.reporter_id));
  end if;
  -- Acceptance raises the answers on the trust ladder as well (the submission is immutable otherwise).
  if tg_op = 'UPDATE' and new.status = 'accepted' and v_old.status <> 'accepted' then
    update data.form_submissions s set trust_level = 'verified' where s.id = new.form_submission_id;
  end if;
  if tg_op = 'UPDATE' and new.geo_unit_id is distinct from v_old.geo_unit_id then
    update data.form_submissions s set geo_unit_id = new.geo_unit_id where s.id = new.form_submission_id and s.state = 'final';
  end if;
  return null;
end;
$$;

comment on function field.tg_report_history() is 'AFTER INSERT/UPDATE on field.reports: writes field.report_events (created / submitted / resubmitted / returned with the reason / accepted), keeps the history''s place with its report, and marks the submission verified when the report is accepted.';

-- Closing the task of a report (the tasks slice owns work.*; ADR-18). Runs as the user (security invoker), so the
-- tasks slice''s own rules decide. Guarded with to_regprocedure, so this branch works alone (OPEN_DECISIONS #246).
create function field.tg_report_task()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text;
begin
  if tg_op = 'UPDATE' then
    v_old := old.status;
  end if;
  if new.task_id is not null and new.status = 'submitted' and v_old is distinct from 'submitted'
     and to_regprocedure('work.complete_from_report(uuid,uuid)') is not null then
    execute 'select work.complete_from_report($1, $2)' using new.task_id, new.id;
  end if;
  return null;
end;
$$;

comment on function field.tg_report_task() is 'AFTER INSERT/UPDATE on field.reports: when a report with a task_id is sent (first time or again), calls work.complete_from_report(p_task_id uuid, p_report_id uuid) if the tasks slice installed it (to_regprocedure guard; parameterised EXECUTE). Security invoker: the tasks slice decides whether the caller may close that task, and its refusal stops the send. A return reopens nothing (DATABASE_DESIGN §8.1).';

-- =============================================================================================
-- field.report_links (IFC consolidation)
-- =============================================================================================
create table field.report_links (
  id                uuid primary key default gen_random_uuid(),
  report_id         uuid not null references field.reports (id),
  linked_report_id  uuid not null references field.reports (id),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'portal',
  source_record_id  text,
  import_batch_id   uuid,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint report_links_not_self check (report_id <> linked_report_id)
);

comment on table field.report_links is 'IFC consolidation (DATABASE_DESIGN §8.2, CORE_FOUNDATION §14.6): an IFC report (kind ifc_consolidated) references the accepted CRP reports it summarises, so nothing is entered twice; the consolidated figures are summed from the linked reports'' answers. Kept by the IFC report''s author while it is a draft or returned; removing a link sets deleted_at (history kept). District and place follow the IFC report.';
comment on column field.report_links.report_id is 'The IFC report (kind ifc_consolidated).';
comment on column field.report_links.linked_report_id is 'An accepted field report (kind field_report) of the same district whose period lies in the IFC report''s period.';
comment on column field.report_links.geo_unit_id is 'Place of the IFC report (copied); drives RLS.';

create unique index report_links_current_idx on field.report_links (report_id, linked_report_id) where deleted_at is null;
create index report_links_linked_idx on field.report_links (linked_report_id);
create index report_links_district_idx on field.report_links (district_id);
create index report_links_geo_path_gist on field.report_links using gist (geo_path);
create unique index report_links_source_idx on field.report_links (source_system, source_record_id) where source_record_id is not null;

create function field.tg_report_link_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_report record;
  v_linked record;
begin
  select r.district_id, r.geo_unit_id, r.kind, r.status, r.reporter_id, r.period_start, r.period_end into v_report
    from field.reports r where r.id = new.report_id;
  if not found or v_report.kind <> 'ifc_consolidated' then
    raise exception using errcode = '22023', message = 'field: only an IFC report pulls in other reports';
  end if;
  if v_uid is not null and v_report.reporter_id is distinct from v_uid then
    raise exception using errcode = '42501', message = 'field: only the author of the IFC report changes its links';
  end if;
  if v_report.status not in ('draft', 'returned') then
    raise exception using errcode = '22023', message = 'field: links change only while the IFC report is a draft or returned';
  end if;
  if tg_op = 'UPDATE' then
    if new.report_id is distinct from old.report_id or new.linked_report_id is distinct from old.linked_report_id then
      raise exception using errcode = '42501', message = 'field: a link is removed, never repointed';
    end if;
    if old.deleted_at is not null and new.deleted_at is null then
      raise exception using errcode = '22023', message = 'field: pull the report in again instead';
    end if;
  else
    select r.district_id, r.kind, r.status, r.period_start, r.period_end into v_linked
      from field.reports r where r.id = new.linked_report_id and r.deleted_at is null;
    if not found or v_linked.district_id <> v_report.district_id then
      raise exception using errcode = '23503', message = 'field: the report is not in this district';
    end if;
    if v_linked.kind <> 'field_report' or v_linked.status <> 'accepted' then
      raise exception using errcode = '22023', message = 'field: only accepted field reports are pulled in';
    end if;
    if v_linked.period_start < v_report.period_start or v_linked.period_end > v_report.period_end then
      raise exception using errcode = '22023', message = 'field: the report is for another period';
    end if;
  end if;
  new.district_id := v_report.district_id;
  new.geo_unit_id := v_report.geo_unit_id;
  return new;
end;
$$;

comment on function field.tg_report_link_guard() is 'BEFORE INSERT/UPDATE on field.report_links: the report is an IFC report of the signed-in author, still a draft or returned; the linked report is an accepted field report of the same district inside the IFC report''s period; district and place follow the IFC report; a link is only removed (deleted_at), never repointed or revived.';

-- =============================================================================================
-- field.evidence (files in the private bucket field-evidence)
-- =============================================================================================
create function field.evidence_extension(p_mime text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_mime when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp'
                     when 'application/pdf' then 'pdf' end;
$$;

comment on function field.evidence_extension(text) is 'File extension of an allowed evidence MIME type (image/jpeg, image/png, image/webp, application/pdf); null = not allowed.';

create table field.evidence (
  id                 uuid primary key default gen_random_uuid(),
  district_id        uuid not null references core.districts (id),
  geo_unit_id        uuid references geo.geo_units (id),
  geo_path           extensions.ltree,
  visit_id           uuid references field.visits (id),
  report_id          uuid references field.reports (id),
  storage_bucket     text not null default 'field-evidence' check (storage_bucket = 'field-evidence'),
  storage_path       text not null check (storage_path ~ '^district/[A-Za-z0-9_-]+/field/[0-9]{4}/[0-9]{2}/[0-9a-f-]{36}\.(jpg|png|webp|pdf)$'),
  mime_type          text not null check (mime_type in ('image/jpeg', 'image/png', 'image/webp', 'application/pdf')),
  bytes              integer not null check (bytes > 0),
  sha256             text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  caption            text check (caption is null or length(caption) <= 200),
  captured_at        timestamptz,
  location_consent   boolean not null default false,
  location_precision text not null default 'none' check (location_precision in ('none', 'coarse', 'exact')),
  latitude           numeric(8, 5),
  longitude          numeric(8, 5),
  accuracy_m         numeric(7, 1) check (accuracy_m is null or accuracy_m between 0 and 100000),
  stored_at          timestamptz,
  client_uuid        uuid,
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
  deleted_at         timestamptz,
  constraint evidence_one_parent check (num_nonnulls(visit_id, report_id) = 1)
);

comment on table field.evidence is 'Evidence files (DATABASE_DESIGN §8.2, SECURITY_DESIGN §4): photos (JPEG, PNG, WebP) and PDFs in the PRIVATE Storage bucket field-evidence, at district/<district code>/field/<yyyy>/<mm>/<evidence id>.<ext> (UUID paths; no file names kept). SHA-256 of the stored bytes, size within core.settings field.evidence.max_bytes, the device capture time, GPS only with consent, linked to exactly one visit or report. The row comes first (the database decides the path); the bytes follow, and stored_at is set once they are in the bucket. Storage policies (storage.objects) use authz.field_evidence_object, which applies the same rules as this table''s RLS.';
comment on column field.evidence.geo_unit_id is 'Place of the visit or report (copied); drives RLS.';
comment on column field.evidence.visit_id is 'The visit the file belongs to (or report_id).';
comment on column field.evidence.report_id is 'The report the file belongs to (or visit_id).';
comment on column field.evidence.storage_bucket is 'Storage bucket: field-evidence (private; signed URLs of 5 minutes).';
comment on column field.evidence.storage_path is 'Object path in the bucket, set by the guard: district/<district code>/field/<yyyy>/<mm>/<id>.<ext> (IST date of the upload).';
comment on column field.evidence.mime_type is 'image/jpeg | image/png | image/webp | application/pdf (allow-list; the portal checks the file''s own signature too).';
comment on column field.evidence.bytes is 'Size of the stored file in bytes (at most core.settings field.evidence.max_bytes).';
comment on column field.evidence.sha256 is 'SHA-256 of the stored bytes (hex), for integrity checks.';
comment on column field.evidence.caption is 'Short caption (no personal data).';
comment on column field.evidence.captured_at is 'When the photo was taken, as the device reported it (MOBILE_ARCHITECTURE §3: server times are authoritative; this is the device''s).';
comment on column field.evidence.location_consent is 'True when the person agreed to keep the location of the photo (SECURITY_DESIGN §4, §6). The portal strips EXIF metadata from images in every case; a consented point is kept here.';
comment on column field.evidence.location_precision is 'none | coarse (rounded to 0.01 degree) | exact.';
comment on column field.evidence.latitude is 'Latitude (WGS 84), only with consent.';
comment on column field.evidence.longitude is 'Longitude (WGS 84), only with consent.';
comment on column field.evidence.accuracy_m is 'Accuracy of the point in metres as the device reported it.';
comment on column field.evidence.stored_at is 'When the bytes arrived in the bucket (portal.field_confirm_evidence); null = the file is still on its way (e.g. waiting for Wi-Fi on the phone).';
comment on column field.evidence.client_uuid is 'Idempotency key from the client (offline field app): unique, so a retried upload never duplicates a file.';

create unique index evidence_client_uuid_idx on field.evidence (client_uuid) where client_uuid is not null;
create unique index evidence_path_idx on field.evidence (storage_bucket, storage_path);
create index evidence_visit_idx on field.evidence (visit_id) where visit_id is not null;
create index evidence_report_idx on field.evidence (report_id) where report_id is not null;
create index evidence_district_idx on field.evidence (district_id);
create index evidence_geo_path_gist on field.evidence using gist (geo_path);
create unique index evidence_source_idx on field.evidence (source_system, source_record_id) where source_record_id is not null;

create function field.tg_evidence_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_parent record;
  v_max    numeric;
  v_code   text;
  v_meta   text[] := array['stored_at', 'geo_unit_id', 'geo_path', 'updated_at', 'updated_by', 'row_version'];
begin
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - v_meta) is distinct from (to_jsonb(old) - v_meta) then
      raise exception using errcode = '42501', message = 'field: an evidence file is never changed; add a new one';
    end if;
    if pg_trigger_depth() <= 1 and v_uid is not null and old.created_by is distinct from v_uid then
      raise exception using errcode = '42501', message = 'field: only the uploader confirms a file';
    end if;
    if old.stored_at is not null and new.stored_at is distinct from old.stored_at then
      raise exception using errcode = '22023', message = 'field: the file is already stored';
    end if;
    return new;
  end if;

  if new.visit_id is not null then
    select v.district_id, v.geo_unit_id, v.visitor_id as owner, 'open'::text as status into v_parent
      from field.visits v where v.id = new.visit_id and v.deleted_at is null;
  else
    select r.district_id, r.geo_unit_id, r.reporter_id as owner, r.status into v_parent
      from field.reports r where r.id = new.report_id and r.deleted_at is null;
  end if;
  if not found then
    raise exception using errcode = '23503', message = 'field: the visit or report was not found';
  end if;
  if v_uid is not null and v_parent.owner is distinct from v_uid then
    raise exception using errcode = '42501', message = 'field: files are added by the visitor or the reporter';
  end if;
  if v_parent.status = 'accepted' then
    raise exception using errcode = '22023', message = 'field: the report is accepted; it takes no more files';
  end if;
  v_max := coalesce((core.setting('field.evidence.max_bytes', v_parent.district_id) #>> '{}')::numeric, 4194304);
  if new.bytes > v_max then
    raise exception using errcode = '22023', message = 'field: the file is larger than the limit';
  end if;
  perform field.check_location(new.location_consent, new.location_precision, new.latitude, new.longitude, new.accuracy_m);
  if new.location_precision = 'coarse' then
    new.latitude := round(new.latitude, 2);
    new.longitude := round(new.longitude, 2);
  end if;
  select d.code into v_code from core.districts d where d.id = v_parent.district_id;
  new.district_id := v_parent.district_id;
  new.geo_unit_id := v_parent.geo_unit_id;
  new.storage_bucket := 'field-evidence';
  new.storage_path := format('district/%s/field/%s/%s.%s', v_code, to_char(now() at time zone 'Asia/Kolkata', 'YYYY/MM'), new.id,
                             field.evidence_extension(new.mime_type));
  new.stored_at := null;
  new.trust_level := 'reported';
  new.data_class := case when new.location_precision = 'exact' then 'restricted'::core.data_class else 'internal'::core.data_class end;
  if new.captured_at is not null and new.captured_at > now() + interval '1 day' then
    raise exception using errcode = '22023', message = 'field: the capture time is in the future';
  end if;
  return new;
end;
$$;

comment on function field.tg_evidence_guard() is 'BEFORE INSERT/UPDATE on field.evidence. Insert: the parent visit / report exists and belongs to the signed-in visitor / reporter (an accepted report takes no more files); size within core.settings field.evidence.max_bytes; location only with consent (coarse rounded); district and place from the parent; the storage path is set here: district/<code>/field/<yyyy>/<mm>/<id>.<ext>. Update: only stored_at, once, by the uploader (and the place following its parent).';

-- Same rules as the evidence RLS, for the storage.objects policies (bucket field-evidence) and the local file store.
create function authz.field_evidence_object(p_bucket text, p_name text, p_action text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_bucket = 'field-evidence' and authz.is_member() and exists (
    select 1
      from field.evidence e
      join core.districts d on d.id = e.district_id
     where e.storage_bucket = p_bucket and e.storage_path = p_name and e.deleted_at is null
       and split_part(p_name, '/', 1) = 'district' and split_part(p_name, '/', 2) = d.code
       and case p_action
             when 'select' then e.stored_at is not null
                                and (e.created_by = (select auth.uid()) or authz.can('field.evidence.read', e.district_id, e.geo_path))
             when 'insert' then e.stored_at is null and e.created_by = (select auth.uid())
                                and authz.can('field.evidence.create', e.district_id, e.geo_path)
             else false
           end);
$$;

comment on function authz.field_evidence_object(text, text, text) is 'Storage rule for an object of the private bucket field-evidence (SECURITY_DESIGN §4): the path must be a field.evidence row whose district code is the path''s second segment. select (download / signed URL): the file is stored and the caller uploaded it or holds field.evidence.read over its place. insert (upload): the row is not stored yet, the caller created it and holds field.evidence.create over its place. Nothing else (no update or delete). Used by the storage.objects policies on Supabase and by the local file store of the stand-in.';

-- =============================================================================================
-- Triggers
-- =============================================================================================
create trigger form_submissions_05_geo_path before insert or update on data.form_submissions for each row execute function geo.tg_set_geo_path();
create trigger form_submissions_10_guard before insert or update on data.form_submissions for each row execute function data.tg_submission_guard();
create trigger form_submissions_20_housekeeping before insert or update on data.form_submissions for each row execute function core.tg_row_housekeeping();
create trigger form_submissions_90_audit after insert or update or delete on data.form_submissions for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger visits_10_guard before insert or update on field.visits for each row execute function field.tg_visit_guard();
create trigger visits_15_geo_path before insert or update on field.visits for each row execute function geo.tg_set_geo_path();
create trigger visits_20_housekeeping before insert or update on field.visits for each row execute function core.tg_row_housekeeping();
create trigger visits_90_audit after insert or update or delete on field.visits for each row execute function audit.tg_row_change('id', 'district_id', 'latitude,longitude');

create trigger reports_10_guard before insert or update on field.reports for each row execute function field.tg_report_guard();
create trigger reports_15_geo_path before insert or update on field.reports for each row execute function geo.tg_set_geo_path();
create trigger reports_20_housekeeping before insert or update on field.reports for each row execute function core.tg_row_housekeeping();
create trigger reports_70_history after insert or update on field.reports for each row execute function field.tg_report_history();
create trigger reports_75_task after insert or update on field.reports for each row execute function field.tg_report_task();
create trigger reports_90_audit after insert or update or delete on field.reports for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger report_events_10_guard before insert or update on field.report_events for each row execute function field.tg_report_events_guard();
create trigger report_events_15_geo_path before insert or update on field.report_events for each row execute function geo.tg_set_geo_path();
create trigger report_events_20_housekeeping before insert or update on field.report_events for each row execute function core.tg_row_housekeeping();
create trigger report_events_90_audit after insert or update or delete on field.report_events for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger report_links_10_guard before insert or update on field.report_links for each row execute function field.tg_report_link_guard();
create trigger report_links_15_geo_path before insert or update on field.report_links for each row execute function geo.tg_set_geo_path();
create trigger report_links_20_housekeeping before insert or update on field.report_links for each row execute function core.tg_row_housekeeping();
create trigger report_links_90_audit after insert or update or delete on field.report_links for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger evidence_10_guard before insert or update on field.evidence for each row execute function field.tg_evidence_guard();
create trigger evidence_15_geo_path before insert or update on field.evidence for each row execute function geo.tg_set_geo_path();
create trigger evidence_20_housekeeping before insert or update on field.evidence for each row execute function core.tg_row_housekeeping();
create trigger evidence_90_audit after insert or update or delete on field.evidence for each row execute function audit.tg_row_change('id', 'district_id', 'latitude,longitude');

-- =============================================================================================
-- Row level security. No delete policies (soft delete; history and evidence are never deleted).
-- =============================================================================================
alter table config.forms enable row level security;
alter table config.form_versions enable row level security;
alter table data.form_submissions enable row level security;
alter table field.visits enable row level security;
alter table field.reports enable row level security;
alter table field.report_events enable row level security;
alter table field.report_links enable row level security;
alter table field.evidence enable row level security;

create policy forms_select on config.forms for select to authenticated using (authz.is_member());
create policy forms_insert on config.forms for insert to authenticated with check (authz.can('config.form.manage', null, null));
create policy forms_update on config.forms for update to authenticated
  using (authz.can('config.form.manage', null, null))
  with check (authz.can('config.form.manage', null, null));

create policy form_versions_select on config.form_versions for select to authenticated using (authz.is_member());
create policy form_versions_insert on config.form_versions for insert to authenticated
  with check (authz.can('config.form.manage', null, null));
create policy form_versions_update on config.form_versions for update to authenticated
  using (authz.can('config.form.manage', null, null))
  with check (authz.can('config.form.manage', null, null));

create policy form_submissions_select on data.form_submissions for select to authenticated
  using (authz.can_read_form_submission(form_key, district_id, geo_path, created_by));
create policy form_submissions_insert on data.form_submissions for insert to authenticated
  with check (authz.can_submit_form(form_key, district_id, geo_path));
create policy form_submissions_update on data.form_submissions for update to authenticated
  using (created_by = (select auth.uid()) and authz.can_submit_form(form_key, district_id, geo_path))
  with check (authz.can_submit_form(form_key, district_id, geo_path));

create policy visits_select on field.visits for select to authenticated
  using ((visitor_id = (select auth.uid()) and authz.is_member()) or authz.can('field.visit.read', district_id, geo_path));
create policy visits_insert on field.visits for insert to authenticated
  with check (authz.can('field.visit.create', district_id, geo_path));
create policy visits_update on field.visits for update to authenticated
  using (visitor_id = (select auth.uid()) and authz.can('field.visit.create', district_id, geo_path))
  with check (authz.can('field.visit.create', district_id, geo_path));

create policy reports_select on field.reports for select to authenticated
  using ((reporter_id = (select auth.uid()) and authz.is_member()) or authz.can('field.report.read', district_id, geo_path));
create policy reports_insert on field.reports for insert to authenticated
  with check (authz.can('field.report.create', district_id, geo_path));
create policy reports_update on field.reports for update to authenticated
  using ((reporter_id = (select auth.uid()) and authz.can('field.report.create', district_id, geo_path))
         or authz.can('field.report.verify', district_id, geo_path))
  with check ((reporter_id = (select auth.uid()) and authz.can('field.report.create', district_id, geo_path))
              or authz.can('field.report.verify', district_id, geo_path));

create policy report_events_select on field.report_events for select to authenticated
  using (authz.can('field.report.read', district_id, geo_path)
         or exists (select 1 from field.reports r where r.id = report_id and r.reporter_id = (select auth.uid()) and authz.is_member()));
create policy report_events_insert on field.report_events for insert to authenticated with check (authz.has_full_control());
create policy report_events_update on field.report_events for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy report_links_select on field.report_links for select to authenticated
  using (authz.can('field.report.read', district_id, geo_path)
         or exists (select 1 from field.reports r where r.id = report_id and r.reporter_id = (select auth.uid()) and authz.is_member()));
create policy report_links_insert on field.report_links for insert to authenticated
  with check (authz.can('field.report.create', district_id, geo_path));
create policy report_links_update on field.report_links for update to authenticated
  using (authz.can('field.report.create', district_id, geo_path)) with check (authz.can('field.report.create', district_id, geo_path));

create policy evidence_select on field.evidence for select to authenticated
  using ((created_by = (select auth.uid()) and authz.is_member()) or authz.can('field.evidence.read', district_id, geo_path));
create policy evidence_insert on field.evidence for insert to authenticated
  with check (authz.can('field.evidence.create', district_id, geo_path));
create policy evidence_update on field.evidence for update to authenticated
  using (created_by = (select auth.uid()) and authz.can('field.evidence.create', district_id, geo_path))
  with check (authz.can('field.evidence.create', district_id, geo_path));

-- =============================================================================================
-- Grants (no delete). anon gets nothing.
-- =============================================================================================
grant select, insert, update on config.forms, config.form_versions, data.form_submissions, field.visits, field.reports,
  field.report_events, field.report_links, field.evidence to authenticated;
grant all on config.forms, config.form_versions, data.form_submissions, field.visits, field.reports, field.report_events,
  field.report_links, field.evidence to service_role;

revoke execute on function config.form_str_ok(jsonb, integer), config.form_opt_str_ok(jsonb, integer), config.form_definition_problem(jsonb),
  config.validate_form_definition(jsonb), config.form_answer_errors(jsonb, jsonb, boolean), config.tg_form_version_guard(),
  authz.can_submit_form(text, uuid, extensions.ltree), authz.can_read_form_submission(text, uuid, extensions.ltree, uuid),
  data.tg_submission_guard(), field.subject_geo(uuid, text, uuid), field.check_location(boolean, text, numeric, numeric, numeric),
  field.tg_visit_guard(), field.tg_report_guard(), field.tg_report_events_guard(), field.tg_report_history(), field.tg_report_task(),
  field.tg_report_link_guard(), field.evidence_extension(text), field.tg_evidence_guard(), authz.field_evidence_object(text, text, text)
  from public;
grant execute on function config.form_str_ok(jsonb, integer), config.form_opt_str_ok(jsonb, integer), config.form_definition_problem(jsonb),
  config.validate_form_definition(jsonb), config.form_answer_errors(jsonb, jsonb, boolean),
  authz.can_submit_form(text, uuid, extensions.ltree), authz.can_read_form_submission(text, uuid, extensions.ltree, uuid),
  field.evidence_extension(text), authz.field_evidence_object(text, text, text)
  to authenticated, service_role;

-- =============================================================================================
-- Storage (Supabase only): the private bucket and its policies. The stand-in (PGlite) has no storage schema; its local
-- file store applies authz.field_evidence_object itself. Static SQL only (no input). The hosted bucket is created when
-- the lead applies this migration to the hosted project (never from a branch).
-- =============================================================================================
do $$
begin
  if to_regclass('storage.buckets') is not null and to_regclass('storage.objects') is not null then
    execute $sql$
      insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
      values ('field-evidence', 'field-evidence', false, 4194304, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
      on conflict (id) do nothing
    $sql$;
    execute $sql$
      create policy field_evidence_select on storage.objects for select to authenticated
        using (bucket_id = 'field-evidence' and authz.field_evidence_object(bucket_id, name, 'select'))
    $sql$;
    execute $sql$
      create policy field_evidence_insert on storage.objects for insert to authenticated
        with check (bucket_id = 'field-evidence' and authz.field_evidence_object(bucket_id, name, 'insert'))
    $sql$;
  end if;
end $$;

-- =============================================================================================
-- Configuration: institution types a visit or report may name as its subject (link role field_subject; which types
-- have it is configuration). Set only while a type has no field_subject role yet, so a Super Admin edit is never reverted.
-- =============================================================================================
update inst.institution_types t
   set link_roles = t.link_roles || array['field_subject']
 where not ('field_subject' = any (t.link_roles)) and t.deleted_at is null;

-- =============================================================================================
-- Seed forms. SERP has not supplied its official CRP / IFC report formats (OPEN_DECISIONS #240): the two forms below are
-- clearly labelled SAMPLES written by the platform team, with group-level questions only (no member names, phone,
-- Aadhaar or bank numbers). Telugu: working translations. Insert-if-missing.
-- =============================================================================================
insert into config.forms (key, module_key, purpose, title_en, title_te, description_en, description_te, read_permission, submit_permission,
                          is_sample, sort_order, source_record_id)
values
  ('field.visit_note_sample', 'field', 'field_report', 'Field visit note (sample)', 'క్షేత్ర సందర్శన నోట్ (నమూనా)',
   'Sample form for a CRP''s visit to a group or village: whether the meeting was held, how many took part, what was discussed and what needs follow-up. SERP is to supply the official report formats.',
   'ఒక సంఘం లేదా గ్రామానికి CRP సందర్శన కోసం నమూనా ఫారం: సమావేశం జరిగిందా, ఎంత మంది పాల్గొన్నారు, ఏమి చర్చించారు, ఏమి తదుపరి చర్య అవసరం. అధికారిక నివేదిక ఫార్మాట్‌లను SERP అందించాలి.',
   'field.report.read', 'field.report.create', true, 10, 'form:field.visit_note_sample'),
  ('field.ifc_summary_sample', 'field', 'ifc_consolidated', 'IFC cluster monthly summary (sample)', 'IFC క్లస్టర్ నెలవారీ సారాంశం (నమూనా)',
   'Sample form for the IFC Anchor''s monthly summary. The figures come from the accepted CRP reports it pulls in (nothing is entered twice); the anchor adds the cluster''s highlights and issues. SERP is to supply the official format.',
   'IFC యాంకర్ నెలవారీ సారాంశం కోసం నమూనా ఫారం. సంఖ్యలు లాగి తెచ్చిన ఆమోదించిన CRP నివేదికల నుంచి వస్తాయి (ఏదీ రెండుసార్లు నమోదు చేయరు); యాంకర్ క్లస్టర్ ముఖ్యాంశాలు, సమస్యలు జోడిస్తారు. అధికారిక ఫార్మాట్‌ను SERP అందించాలి.',
   'field.report.read', 'field.report.create', true, 20, 'form:field.ifc_summary_sample')
on conflict (key) do nothing;

insert into config.form_versions (form_key, version, status, definition, change_note, source_record_id)
select v.form_key, 1, 'published', v.definition::jsonb, 'First sample version (platform team).', 'form:' || v.form_key || ':v1'
  from (values
  ('field.visit_note_sample', $json${
    "note_en": "Sample form. SERP is to supply the official report formats.",
    "note_te": "నమూనా ఫారం. అధికారిక నివేదిక ఫార్మాట్‌లను SERP అందించాలి.",
    "sections": [
      {"key": "meeting", "title_en": "The meeting", "title_te": "సమావేశం", "fields": [
        {"key": "meeting_held", "type": "yes_no", "required": true, "label_en": "Was the meeting held?", "label_te": "సమావేశం జరిగిందా?"},
        {"key": "groups_met", "type": "count", "required": true, "min": 0, "max": 50, "label_en": "Groups met", "label_te": "కలిసిన సంఘాలు",
         "show_if": {"field": "meeting_held", "equals": true}},
        {"key": "members_present", "type": "count", "required": true, "min": 0, "max": 2000, "label_en": "Members present (total)",
         "label_te": "హాజరైన సభ్యులు (మొత్తం)", "help_en": "A number only; no names.", "help_te": "సంఖ్య మాత్రమే; పేర్లు వద్దు.",
         "show_if": {"field": "meeting_held", "equals": true}},
        {"key": "savings_collected", "type": "number", "min": 0, "max": 10000000, "decimals": 2, "unit_en": "₹", "unit_te": "₹",
         "label_en": "Savings collected", "label_te": "వసూలైన పొదుపు", "show_if": {"field": "meeting_held", "equals": true}}
      ]},
      {"key": "observations", "title_en": "What you saw", "title_te": "మీరు గమనించినది", "fields": [
        {"key": "topics", "type": "multi_select", "min_choices": 1, "required": true, "label_en": "Topics discussed", "label_te": "చర్చించిన అంశాలు",
         "options": [
           {"value": "savings_credit", "label_en": "Savings and credit", "label_te": "పొదుపు, రుణం"},
           {"value": "livelihoods", "label_en": "Livelihoods", "label_te": "జీవనోపాధి"},
           {"value": "health_nutrition", "label_en": "Health and nutrition", "label_te": "ఆరోగ్యం, పోషణ"},
           {"value": "bookkeeping", "label_en": "Books and records", "label_te": "పుస్తకాలు, రికార్డులు"},
           {"value": "other", "label_en": "Other", "label_te": "ఇతర"}]},
        {"key": "overall", "type": "select", "required": true, "label_en": "How is the group doing?", "label_te": "సంఘం ఎలా ఉంది?",
         "options": [
           {"value": "good", "label_en": "Going well", "label_te": "బాగుంది"},
           {"value": "needs_attention", "label_en": "Needs attention", "label_te": "శ్రద్ధ అవసరం"},
           {"value": "serious_issue", "label_en": "Serious issue", "label_te": "తీవ్రమైన సమస్య"}]},
        {"key": "follow_up_needed", "type": "yes_no", "required": true, "label_en": "Is a follow-up needed?", "label_te": "తదుపరి చర్య అవసరమా?"},
        {"key": "follow_up_by", "type": "date", "required": true, "label_en": "Follow up by", "label_te": "తదుపరి చర్య తేదీ",
         "show_if": {"field": "follow_up_needed", "equals": true}},
        {"key": "note", "type": "text", "max_length": 300, "label_en": "Anything else? (one or two lines)", "label_te": "ఇంకా ఏమైనా? (ఒకటి రెండు వాక్యాలు)"}
      ]}
    ]}$json$),
  ('field.ifc_summary_sample', $json${
    "note_en": "Sample form. The figures come from the CRP reports you pull in. SERP is to supply the official format.",
    "note_te": "నమూనా ఫారం. సంఖ్యలు మీరు లాగి తెచ్చే CRP నివేదికల నుంచి వస్తాయి. అధికారిక ఫార్మాట్‌ను SERP అందించాలి.",
    "sections": [
      {"key": "summary", "title_en": "The month in the cluster", "title_te": "క్లస్టర్‌లో ఈ నెల", "fields": [
        {"key": "highlights", "type": "text", "required": true, "max_length": 600, "label_en": "Highlights", "label_te": "ముఖ్యాంశాలు"},
        {"key": "issues", "type": "text", "max_length": 600, "label_en": "Issues to raise", "label_te": "లేవనెత్తాల్సిన సమస్యలు"},
        {"key": "lsc_working", "type": "yes_no", "required": true, "label_en": "Was the Livelihood Service Centre working this month?",
         "label_te": "ఈ నెల జీవనోపాధి సేవా కేంద్రం పనిచేసిందా?"}
      ]}
    ]}$json$)
  ) as v(form_key, definition)
 where not exists (select 1 from config.form_versions x where x.form_key = v.form_key);

-- =============================================================================================
-- Comments on the standard columns of every new district table (DATABASE_DESIGN §2).
-- =============================================================================================
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['data.form_submissions', 'field.visits', 'field.reports', 'field.report_events', 'field.report_links',
                                 'field.evidence'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id (UUID).'),
          ('district_id', 'District that owns the row (tenant).'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): reported when entered; verified when a reviewer accepts the report.'),
          ('data_class', 'Data classification: internal; restricted when an exact location is kept (SECURITY_DESIGN §6).'),
          ('source_system', 'Origin of the row: portal (entered by staff), field_app, or an approved import.'),
          ('source_record_id', 'Id in the source system, when imported.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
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
