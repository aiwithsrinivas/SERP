-- Module: field · District forms and the form builder (DATABASE_DESIGN §7.4.1; OPEN_DECISIONS #243, #350-#364).
-- Expand only: one new nullable column, new helper functions, a new guard trigger, a partial unique index, widened policies
-- (ALTER POLICY), replaced functions with the same signatures, a catalogue row. Nothing is dropped, renamed or narrowed:
-- every existing form, version, submission and policy outcome for state forms stays as it was.
--
-- 1. config.forms.district_id: null = a state form (every district), else a district form. The key stays the primary key
--    (referenced by versions, submissions, field.reports and work.task_templates.form_key): a district form's key is
--    <module>.<district segment>.<name>, so keys are unique in every scope and a district form never shadows a state form.
-- 2. Who manages: state forms = config.form.manage (Super Admin, unchanged); district forms = config.form.manage, or
--    field.form.manage district-wide in that district AND the delegated capability forms.manage (core.delegation_policies).
--    Who reads: state forms every member (unchanged); district forms the holders of the form's read / submit permission
--    reaching the district, or of field.form.manage there.
-- 3. One open draft per form; a draft may be discarded (soft delete). Published versions stay immutable (existing guard).
-- 4. Conditions: show_if takes equals, not_equals or in (both validators replaced with the same signatures; the same rules
--    in @serp/db/forms, held to a shared fixture). Telugu gaps and per-field usage helpers for the builder and publish step.
-- Dates are IST where they matter; no district, mandal, role or scheme literal.

-- =============================================================================================
-- 1. District forms
-- =============================================================================================
alter table config.forms add column district_id uuid references core.districts (id);

comment on column config.forms.district_id is 'null = a state form, offered in every district and managed by the Super Admin (config.form.manage); else a district form of that district, managed with field.form.manage + the delegated capability forms.manage (DATABASE_DESIGN §7.4.1). Fixed once set.';
comment on table config.forms is 'Form registry (DATABASE_DESIGN §7.4, §7.4.1): one row per form, e.g. a field report format. The questions live in versioned config.form_versions. district_id null = a state form (Super Admin, config.form.manage); else a district form (field.form.manage + delegated forms.manage). Built on the Forms screens (form builder, Wave 4). Members read state forms; district forms are read in their district.';
comment on column config.forms.key is 'Stable form key, the primary key: <module>.<name> for a state form (e.g. field.visit_note_sample), <module>.<district segment>.<name> for a district form (config.form_district_segment); referenced by work.task_templates.form_key.';

create index forms_district_idx on config.forms (district_id) where district_id is not null;

-- The district segment of a district form key: the district code with "-" as "_" (a leading digit gets a "d" first).
create function config.form_district_segment(p_district_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when d.code ~ '^[0-9]' then 'd' else '' end || replace(d.code, '-', '_')
    from core.districts d where d.id = p_district_id;
$$;

comment on function config.form_district_segment(uuid) is 'Key segment of a district''s forms: core.districts.code with - replaced by _ (prefixed d when it starts with a digit). District form keys are <module>.<segment>.<name> (DATABASE_DESIGN §7.4.1). Returns only that segment (security definer so the guard sees any district).';

create function config.tg_form_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_seg text;
begin
  if tg_op = 'UPDATE' then
    if new.key is distinct from old.key then
      raise exception using errcode = '42501', message = 'forms: the key of a form never changes';
    end if;
    if new.district_id is distinct from old.district_id then
      raise exception using errcode = '42501', message = 'forms: a form stays in its scope (state or district)';
    end if;
    if (new.purpose is distinct from old.purpose or new.module_key is distinct from old.module_key)
       and exists (select 1 from config.form_versions v where v.form_key = old.key and v.status <> 'draft') then
      raise exception using errcode = '22023', message = 'forms: the purpose and module are fixed once a version is published';
    end if;
  end if;
  if new.district_id is not null then
    v_seg := config.form_district_segment(new.district_id);
    if v_seg is null then
      raise exception using errcode = '23503', message = 'forms: unknown district';
    end if;
    if new.key !~ ('^' || new.module_key || '\.' || v_seg || '\.[a-z][a-z0-9_]{0,39}$') then
      raise exception using errcode = '22023', message = 'forms: a district form key is <module>.<district>.<name>';
    end if;
    if (tg_op = 'INSERT' or new.read_permission is distinct from old.read_permission
        or new.submit_permission is distinct from old.submit_permission)
       and (select count(*) from iam.permissions p
             where p.code in (new.read_permission, new.submit_permission) and p.module_key = new.module_key)
           <> (case when new.read_permission = new.submit_permission then 1 else 2 end) then
      raise exception using errcode = '22023', message = 'forms: read and submit permissions are codes of the form''s module';
    end if;
  end if;
  return new;
end;
$$;

comment on function config.tg_form_guard() is 'BEFORE INSERT/UPDATE on config.forms (DATABASE_DESIGN §7.4.1): key and scope (district_id) never change; purpose and module are fixed once a version is published; a district form''s key is <module>.<district segment>.<name> and its read / submit permissions are catalogue codes of its module. State forms are otherwise unchanged (Super Admin configuration).';

create trigger forms_10_guard before insert or update on config.forms for each row execute function config.tg_form_guard();
-- The audit trigger now records the district of a district form (same function; district column added).
create or replace trigger forms_90_audit after insert or update or delete on config.forms
  for each row execute function audit.tg_row_change('key', 'district_id', '');

-- =============================================================================================
-- 2. Who manages and who reads (security definer helpers for RLS; authz schema = unexposed)
-- =============================================================================================
create function authz.can_manage_forms(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.can('config.form.manage', null, null)
      or (p_district_id is not null
          and authz.can('field.form.manage', p_district_id, null)
          and authz.delegated('forms.manage', p_district_id));
$$;

comment on function authz.can_manage_forms(uuid) is 'Who builds forms (DATABASE_DESIGN §7.4.1): state forms (null) = config.form.manage platform-wide (Super Admin); district forms = config.form.manage, or field.form.manage district-wide in that district AND an allow for forms.manage in core.delegation_policies.';

create function authz.can_manage_form(p_form_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select authz.can_manage_forms(f.district_id) from config.forms f where f.key = p_form_key), false);
$$;

comment on function authz.can_manage_form(text) is 'authz.can_manage_forms for the scope of an existing form (versions follow their form).';

create function authz.can_read_form(p_district_id uuid, p_read_permission text, p_submit_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_district_id is null then authz.is_member()
              else authz.can_reach(p_read_permission, p_district_id, null)
                   or authz.can_reach(p_submit_permission, p_district_id, null)
                   or authz.can_reach('field.form.manage', p_district_id, null)
                   or authz.can('config.form.manage', null, null) end;
$$;

comment on function authz.can_read_form(uuid, text, text) is 'Read rule of config.forms: a state form (null) every member; a district form the holders of its read or submit permission reaching that district, holders of field.form.manage there and the Super Admin.';

create function authz.can_read_form_key(p_form_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select authz.can_read_form(f.district_id, f.read_permission, f.submit_permission)
                     from config.forms f where f.key = p_form_key), false);
$$;

comment on function authz.can_read_form_key(text) is 'authz.can_read_form for an existing form (read rule of config.form_versions).';

-- Submissions of a district form only in its own district (state forms unchanged). Same signature.
create or replace function authz.can_submit_form(p_form_key text, p_district_id uuid, p_geo_path extensions.ltree)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from config.forms f
                  where f.key = p_form_key and f.deleted_at is null
                    and (f.district_id is null or f.district_id = p_district_id)
                    and authz.can(f.submit_permission, p_district_id, p_geo_path));
$$;

comment on function authz.can_submit_form(text, uuid, extensions.ltree) is 'True when the caller holds the form''s submit_permission over the place and, for a district form, the place is in the form''s district (config.forms is configuration; RLS of data.form_submissions).';

alter policy forms_select on config.forms using (authz.can_read_form(district_id, read_permission, submit_permission));
alter policy forms_insert on config.forms with check (authz.can_manage_forms(district_id));
alter policy forms_update on config.forms using (authz.can_manage_forms(district_id)) with check (authz.can_manage_forms(district_id));
alter policy form_versions_select on config.form_versions using (authz.can_read_form_key(form_key));
alter policy form_versions_insert on config.form_versions with check (authz.can_manage_form(form_key));
alter policy form_versions_update on config.form_versions using (authz.can_manage_form(form_key)) with check (authz.can_manage_form(form_key));

-- =============================================================================================
-- 3. Versions: one open draft per form
-- =============================================================================================
create unique index form_versions_one_draft on config.form_versions (form_key) where status = 'draft' and deleted_at is null;

comment on column config.form_versions.deleted_at is 'Soft-delete time: only a discarded draft (portal.form_discard_draft); published versions are retired, never deleted.';
comment on table config.form_versions is 'Versions of a form (DATABASE_DESIGN §7.4, §7.4.1): the JSON field definitions (sections, fields, types, limits, options, required flags, te/en labels and help, show_if). At most one open draft per form; a published version is immutable: a change is a new version, and submissions keep pointing at the version they were filled against. The newest published version is offered; an older one still accepts sends until retired. Read with the form; written by whoever manages the form (authz.can_manage_form; config.tg_form_version_guard validates).';

-- =============================================================================================
-- 4. Conditions (equals, not_equals, in), Telugu gaps, usage
-- =============================================================================================
create function config.form_condition_ok(p_cond jsonb, p_earlier text[])
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_scalar constant text[] := array['string', 'number', 'boolean'];
begin
  if p_cond is null or jsonb_typeof(p_cond) <> 'object' then
    return false;
  end if;
  if (select count(*) from jsonb_object_keys(p_cond)) <> 2 or not (p_cond ? 'field') or jsonb_typeof(p_cond -> 'field') <> 'string'
     or not ((p_cond ->> 'field') = any (p_earlier)) then
    return false;
  end if;
  if p_cond ? 'equals' then
    return jsonb_typeof(p_cond -> 'equals') = any (v_scalar);
  end if;
  if p_cond ? 'not_equals' then
    return jsonb_typeof(p_cond -> 'not_equals') = any (v_scalar);
  end if;
  if p_cond ? 'in' then
    return jsonb_typeof(p_cond -> 'in') = 'array' and jsonb_array_length(p_cond -> 'in') between 1 and 50
       and not exists (select 1 from jsonb_array_elements(p_cond -> 'in') e where not (jsonb_typeof(e) = any (v_scalar)));
  end if;
  return false;
end;
$$;

comment on function config.form_condition_ok(jsonb, text[]) is 'True when a show_if is {"field": <one of p_earlier>, "equals" | "not_equals": <text, number or yes/no>} or {"field": ..., "in": [1-50 such values]} (DATABASE_DESIGN §7.4.1).';

create function config.form_condition_holds(p_cond jsonb, p_answer jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case when p_answer is null or jsonb_typeof(p_answer) = 'null' then false
              when p_cond ? 'equals' then p_answer = (p_cond -> 'equals')
              when p_cond ? 'not_equals' then p_answer <> (p_cond -> 'not_equals')
              when p_cond ? 'in' then exists (select 1 from jsonb_array_elements(p_cond -> 'in') e where e = p_answer)
              else false end;
$$;

comment on function config.form_condition_holds(jsonb, jsonb) is 'Whether a show_if holds for the controlling field''s answer: an unanswered question never holds; equals / not_equals compare JSON values (1 = 1.0); in = one of the listed values. The controlling field must also be shown (config.form_answer_errors). Same rule as @serp/db/forms conditionHolds.';

create or replace function config.form_definition_problem(p_def jsonb)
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
        if not config.form_condition_ok(v_cond, v_keys) then
          return format('field %s: show_if is {"field": <an earlier field>, "equals" or "not_equals": <a text, number or yes/no>} or {"field": <an earlier field>, "in": [1 to 50 such values]}', v_key);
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


comment on function config.form_definition_problem(jsonb) is 'Checks a form definition (DATABASE_DESIGN §7.4, §7.4.1): {"sections": [{"key", "title_en", "title_te"?, "description_en/te"?, "fields": [{"key", "type": text | number | count | date | select | yes_no | multi_select, "label_en", "label_te"?, "help_en/te"?, "required"?, "show_if"?: {"field": <earlier field>, "equals" | "not_equals": <scalar>} or {"field": <earlier field>, "in": [1-50 scalars]} (config.form_condition_ok), plus per type: text max_length; number min, max, decimals (0-4), unit_en/te; count min, max, unit_en/te; date not_future; select / multi_select options [{value, label_en, label_te?}]; multi_select min_choices, max_choices}]}], "note_en/te"?}. Unknown properties are refused. Returns null when valid, else the first problem in plain English. Same rules as @serp/db/forms formDefinitionSchema (shared fixture).';

create or replace function config.form_answer_errors(p_def jsonb, p_answers jsonb, p_complete boolean)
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
    v_visible := v_cond is null or coalesce((v_cond ->> 'field') = any (v_shown) and config.form_condition_holds(v_cond, p_answers -> (v_cond ->> 'field')), false);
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


comment on function config.form_answer_errors(jsonb, jsonb, boolean) is 'Checks answers (a JSON object: text = string, number / count = number, date = "YYYY-MM-DD", select = option value, yes_no = true/false, multi_select = array of option values; absent or null = not answered) against a form definition, in form order. A field whose show_if does not hold (config.form_condition_holds: equals, not_equals, in; the controlling question shown and answered) is skipped and must not be answered. p_complete = true for a sent submission (required fields must be answered); drafts are checked for types and limits only. Returns {field_key: error_code} ({} = valid). Codes: required, unknown_field, not_shown, type, empty, too_long, min, max, decimals, whole_number, date, future (IST), not_option, duplicate, too_few, too_many. The same rules are implemented in @serp/db/forms (answerErrors), held to a shared fixture.';

-- Telugu text of a definition: every section title, field label and option label, and any description, help, unit or note
-- that has English text, needs Telugu before a version is published (drafts may have gaps).
create function config.form_te_missing(p_obj jsonb, p_base text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select config.form_str_ok(p_obj -> (p_base || '_en'), 100000) and not config.form_str_ok(p_obj -> (p_base || '_te'), 100000);
$$;

comment on function config.form_te_missing(jsonb, text) is 'True when <base>_en has text and <base>_te has none (Telugu gap of one property).';

create function config.form_translation_gaps(p_def jsonb)
returns text[]
language sql
immutable
set search_path = ''
as $$
  with s as (
    select x.value, x.ordinality as sn from jsonb_array_elements(case when jsonb_typeof(p_def -> 'sections') = 'array' then p_def -> 'sections' else '[]'::jsonb end) with ordinality x
  ), f as (
    select s.sn, y.value, y.ordinality as fn
      from s cross join lateral jsonb_array_elements(case when jsonb_typeof(s.value -> 'fields') = 'array' then s.value -> 'fields' else '[]'::jsonb end) with ordinality y
  ), gaps as (
    select 0::bigint as o1, 0::bigint as o2, 0 as o3, 0::bigint as o4, 'note' as path where config.form_te_missing(p_def, 'note')
    union all
    select s.sn, 0, 1, 0, 'sections.' || (s.value ->> 'key') || '.title' from s where config.form_te_missing(s.value, 'title')
    union all
    select s.sn, 0, 2, 0, 'sections.' || (s.value ->> 'key') || '.description' from s where config.form_te_missing(s.value, 'description')
    union all
    select f.sn, f.fn, 1, 0, 'fields.' || (f.value ->> 'key') || '.label' from f where config.form_te_missing(f.value, 'label')
    union all
    select f.sn, f.fn, 2, 0, 'fields.' || (f.value ->> 'key') || '.help' from f where config.form_te_missing(f.value, 'help')
    union all
    select f.sn, f.fn, 3, 0, 'fields.' || (f.value ->> 'key') || '.unit' from f where config.form_te_missing(f.value, 'unit')
    union all
    select f.sn, f.fn, 4, o.ordinality, 'fields.' || (f.value ->> 'key') || '.options.' || (o.value ->> 'value')
      from f cross join lateral jsonb_array_elements(case when jsonb_typeof(f.value -> 'options') = 'array' then f.value -> 'options' else '[]'::jsonb end) with ordinality o
     where config.form_te_missing(o.value, 'label')
  )
  select coalesce(array_agg(g.path order by g.o1, g.o2, g.o3, g.o4), '{}'::text[]) from gaps g;
$$;

comment on function config.form_translation_gaps(jsonb) is 'Telugu gaps of a definition, in form order: note, sections.<key>.title / .description, fields.<key>.label / .help / .unit, fields.<key>.options.<value>. A version is published only without gaps (portal.form_publish). Same rule as @serp/db/forms translationGaps.';

-- Usage of a form in one district (counts only): submissions, sent submissions, answers per field key.
create function config.form_usage(p_form_key text, p_district_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when not authz.can_read_form_key(p_form_key) then null
    when p_district_id is null and not authz.can('config.form.manage', null, null) then null
    when p_district_id is not null and not (authz.can_reach('field.report.read', p_district_id, null) or authz.can_manage_forms(p_district_id)) then null
    else jsonb_build_object(
      'submissions', (select count(*) from data.form_submissions s
                       where s.form_key = p_form_key and s.deleted_at is null and (p_district_id is null or s.district_id = p_district_id)),
      'sent', (select count(*) from data.form_submissions s
                where s.form_key = p_form_key and s.deleted_at is null and s.state = 'final'
                  and (p_district_id is null or s.district_id = p_district_id)),
      'answers', coalesce((select jsonb_object_agg(a.k, a.n) from (
                   select k, count(*) as n
                     from data.form_submissions s cross join lateral jsonb_object_keys(s.answers) k
                    where s.form_key = p_form_key and s.deleted_at is null and (p_district_id is null or s.district_id = p_district_id)
                    group by k) a), '{}'::jsonb),
      'versions', coalesce((select jsonb_object_agg(a.v, a.n) from (
                   select s.form_version::text as v, count(*) as n
                     from data.form_submissions s
                    where s.form_key = p_form_key and s.deleted_at is null and (p_district_id is null or s.district_id = p_district_id)
                    group by s.form_version) a), '{}'::jsonb))
  end;
$$;

comment on function config.form_usage(text, uuid) is 'Counts only (DATABASE_DESIGN §7.4.1): {submissions, sent, answers: {field_key: n}, versions: {version: n}} of a form in one district (all districts: Super Admin only). Null unless the caller reads the form and reads field reports or manages forms in that district. Security definer: answers are never returned, only how many submissions answered each question (the builder''s "used in N submissions" and the impact of removing a field).';

-- =============================================================================================
-- 5. Delegable capability (listed on the Delegation screen; seeded allows in supabase/seed/data/delegation_policies.json)
-- =============================================================================================
insert into config.delegable_capabilities (code, module_key, sort_order, name_en, name_te, description_en, description_te)
values ('forms.manage', 'field', 10, 'Build the district''s own forms', 'జిల్లా సొంత ఫారమ్‌ల రూపకల్పన',
        'With field.form.manage: create the district''s own forms on the Forms screens, edit drafts, publish and retire versions (config.forms with a district, DATABASE_DESIGN §7.4.1). State forms stay with the Super Admin.',
        'field.form.manage తో: ఫారమ్‌ల తెరపై జిల్లా సొంత ఫారమ్‌లు సృష్టించడం, డ్రాఫ్ట్‌లు మార్చడం, వెర్షన్‌లు ప్రచురించడం, విరమించడం. రాష్ట్ర ఫారమ్‌లు సూపర్ అడ్మిన్ వద్దే.')
on conflict (code) do nothing;

-- =============================================================================================
-- Grants (functions are created with PUBLIC execute by default)
-- =============================================================================================
revoke execute on function config.form_district_segment(uuid), config.tg_form_guard(), authz.can_manage_forms(uuid),
  authz.can_manage_form(text), authz.can_read_form(uuid, text, text), authz.can_read_form_key(text),
  config.form_condition_ok(jsonb, text[]), config.form_condition_holds(jsonb, jsonb), config.form_te_missing(jsonb, text),
  config.form_translation_gaps(jsonb), config.form_usage(text, uuid)
  from public;
grant execute on function config.form_district_segment(uuid), authz.can_manage_forms(uuid), authz.can_manage_form(text),
  authz.can_read_form(uuid, text, text), authz.can_read_form_key(text), config.form_condition_ok(jsonb, text[]),
  config.form_condition_holds(jsonb, jsonb), config.form_te_missing(jsonb, text), config.form_translation_gaps(jsonb),
  config.form_usage(text, uuid)
  to authenticated, service_role;
