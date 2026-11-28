-- Module: field · Portal functions of the Forms screens (the form builder; DATABASE_DESIGN §7.4.1; OPEN_DECISIONS #350-#364).
-- Every function is SECURITY INVOKER: RLS on config.forms / config.form_versions (authz.can_read_form*, authz.can_manage_form*)
-- and the guards decide every row. Inputs are validated here as well as in the portal's Zod schemas (@serp/db/forms,
-- @serp/db/form-builder); no SQL is built from input. Errors: 42501 not allowed, 22023 invalid ("forms: <problem>"),
-- 23505 the name is taken, 40001 someone else saved first, P0002 not found.
-- portal.field_forms is replaced (same signature): state forms plus the district's own forms, so a newly published district
-- version reaches the portal report form and the field app at the next load (no deploy).

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
-- The form row of a key as the caller may see it in this district (state forms and this district's own); P0002 otherwise.
create function portal.form_row(p_district_id uuid, p_key text)
returns config.forms
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_form config.forms;
begin
  select f.* into v_form from config.forms f
   where f.key = p_key and f.deleted_at is null and (f.district_id is null or f.district_id = p_district_id);
  if not found then
    raise exception using errcode = 'P0002', message = 'forms: form not found';
  end if;
  return v_form;
end;
$$;

comment on function portal.form_row(uuid, text) is 'The config.forms row of a key the caller reads (RLS) in this district: a state form or the district''s own. P0002 otherwise. Security invoker.';

-- A version of a form the caller sees in this district, with its form; P0002 otherwise.
create function portal.form_version_row(p_district_id uuid, p_version_id uuid)
returns config.form_versions
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_version config.form_versions;
begin
  select v.* into v_version from config.form_versions v
    join config.forms f on f.key = v.form_key and f.deleted_at is null and (f.district_id is null or f.district_id = p_district_id)
   where v.id = p_version_id and v.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'forms: version not found';
  end if;
  return v_version;
end;
$$;

comment on function portal.form_version_row(uuid, uuid) is 'A config.form_versions row the caller reads (RLS) whose form is a state form or this district''s own. P0002 otherwise. Security invoker.';

create function portal.form_require_manage(p_form_key text)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not authz.can_manage_form(p_form_key) then
    raise exception using errcode = '42501', message = 'forms: you may not change this form';
  end if;
end;
$$;

comment on function portal.form_require_manage(text) is 'Raises 42501 unless the caller manages the form''s scope (authz.can_manage_form). The RLS policies decide again on every write.';

-- ---------------------------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------------------------
create function portal.form_list(p_district_code text)
returns table (
  key text, scope text, module_key text, purpose text, title_en text, title_te text, description_en text, description_te text,
  is_sample boolean, active boolean, sort_order integer, latest_version integer, latest_status text, published_version integer,
  published_at timestamptz, draft_version integer, versions integer, task_templates integer, submissions integer,
  can_manage boolean, updated_at timestamptz
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
begin
  return query
  select f.key, case when f.district_id is null then 'state' else 'district' end, f.module_key, f.purpose, f.title_en, f.title_te,
         f.description_en, f.description_te, f.is_sample, f.record_status = 'active', f.sort_order,
         lv.version, lv.status, pv.version, pv.published_at, dv.version,
         (select count(*)::integer from config.form_versions x where x.form_key = f.key and x.deleted_at is null),
         (select count(*)::integer from work.task_templates t
           where t.form_key = f.key and t.deleted_at is null and (t.district_id is null or t.district_id = v_district)),
         coalesce((config.form_usage(f.key, v_district) ->> 'submissions')::integer, 0),
         authz.can_manage_forms(f.district_id),
         greatest(f.updated_at, lv.updated_at)
    from config.forms f
    left join lateral (select v.version, v.status, v.updated_at from config.form_versions v
                        where v.form_key = f.key and v.deleted_at is null order by v.version desc limit 1) lv on true
    left join lateral (select v.version, v.published_at from config.form_versions v
                        where v.form_key = f.key and v.deleted_at is null and v.status = 'published' order by v.version desc limit 1) pv on true
    left join lateral (select v.version from config.form_versions v
                        where v.form_key = f.key and v.deleted_at is null and v.status = 'draft' limit 1) dv on true
   where f.deleted_at is null and (f.district_id is null or f.district_id = v_district)
   order by case when f.district_id is null then 1 else 0 end, f.sort_order, f.title_en;
end;
$$;

comment on function portal.form_list(text) is 'Forms screen list: the state forms and this district''s own forms the caller reads (RLS), with scope (state | district), status, the newest version and its status, the newest published version, the open draft, how many versions, task templates (this district''s and the platform examples) and submissions in this district use it, and whether the caller may change it (authz.can_manage_forms). District forms first. Security invoker.';

create function portal.form_get(p_district_code text, p_key text)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_form     config.forms;
  v_usage    jsonb;
begin
  select f.* into v_form from config.forms f
   where f.key = p_key and f.deleted_at is null and (f.district_id is null or f.district_id = v_district);
  if not found then
    return null;
  end if;
  v_usage := config.form_usage(v_form.key, v_district);
  return jsonb_build_object(
    'key', v_form.key,
    'scope', case when v_form.district_id is null then 'state' else 'district' end,
    'module_key', v_form.module_key,
    'purpose', v_form.purpose,
    'title_en', v_form.title_en,
    'title_te', v_form.title_te,
    'description_en', v_form.description_en,
    'description_te', v_form.description_te,
    'read_permission', v_form.read_permission,
    'submit_permission', v_form.submit_permission,
    'is_sample', v_form.is_sample,
    'active', v_form.record_status = 'active',
    'row_version', v_form.row_version,
    'updated_at', v_form.updated_at,
    'can_manage', authz.can_manage_forms(v_form.district_id),
    'usage_known', v_usage is not null,
    'submissions', coalesce((v_usage ->> 'submissions')::integer, 0),
    'sent', coalesce((v_usage ->> 'sent')::integer, 0),
    'answers', coalesce(v_usage -> 'answers', '{}'::jsonb),
    'task_templates', (select count(*)::integer from work.task_templates t
                        where t.form_key = v_form.key and t.deleted_at is null and (t.district_id is null or t.district_id = v_district)),
    'versions', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', v.id, 'version', v.version, 'status', v.status, 'definition', v.definition, 'change_note', v.change_note,
               'published_at', v.published_at, 'retired_at', v.retired_at, 'created_at', v.created_at, 'updated_at', v.updated_at,
               'row_version', v.row_version,
               'updated_by_name', (select pr.full_name from iam.profiles pr where pr.id = v.updated_by),
               'submissions', coalesce((v_usage -> 'versions' ->> v.version::text)::integer, 0))
             order by v.version desc)
        from config.form_versions v where v.form_key = v_form.key and v.deleted_at is null), '[]'::jsonb));
end;
$$;

comment on function portal.form_get(text, text) is 'One form for its record page and the builder (null when not visible here): header, read / submit permissions, whether the caller may change it, usage in this district (submissions, sent, answers per field key, per version: counts only, config.form_usage) and every version newest first with its definition, change note, dates, row_version and who changed it last. Security invoker.';

create function portal.form_options(p_district_code text)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
begin
  return jsonb_build_object(
    'can_manage_district', authz.can_manage_forms(v_district),
    'can_manage_state', authz.can_manage_forms(null),
    'segment', config.form_district_segment(v_district),
    'permissions', coalesce((
      select jsonb_agg(jsonb_build_object('code', p.code, 'module_key', p.module_key, 'action', p.action, 'description', p.description)
                       order by p.module_key, p.action, p.code)
        from iam.permissions p
       where p.action in ('read', 'create')
         and p.module_key in (select distinct f.module_key from config.forms f where f.deleted_at is null and f.district_id is null)), '[]'::jsonb),
    'defaults', coalesce((
      select jsonb_object_agg(x.purpose, jsonb_build_object('read_permission', x.read_permission, 'submit_permission', x.submit_permission))
        from (select distinct on (f.purpose) f.purpose, f.read_permission, f.submit_permission
                from config.forms f
               where f.deleted_at is null and f.district_id is null
               group by f.purpose, f.read_permission, f.submit_permission
               order by f.purpose, count(*) desc, f.read_permission, f.submit_permission) x), '{}'::jsonb));
end;
$$;

comment on function portal.form_options(text) is 'Choices of the New form dialog: whether the caller builds district forms here and state forms, the district''s key segment, the read / create permissions of the modules that have state forms, and per purpose the permissions most state forms use (the suggested defaults). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Writes
-- ---------------------------------------------------------------------------------------------
create function portal.form_save(
  p_district_code text, p_key text, p_row_version integer, p_scope text, p_name text, p_purpose text, p_title_en text, p_title_te text,
  p_description_en text, p_description_te text, p_read_permission text, p_submit_permission text, p_definition jsonb
)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_scope    uuid;
  v_module   text;
  v_key      text;
  v_rows     integer;
  v_problem  text;
begin
  if p_title_en is null or length(btrim(p_title_en)) not between 1 and 200 or length(coalesce(p_title_te, '')) > 200
     or length(coalesce(p_description_en, '')) > 1000 or length(coalesce(p_description_te, '')) > 1000 then
    raise exception using errcode = '22023', message = 'forms: the title is 1-200 characters, a description up to 1000';
  end if;
  if p_key is null then
    if p_scope is null or p_scope not in ('district', 'state') then
      raise exception using errcode = '22023', message = 'forms: choose district or state';
    end if;
    v_scope := case when p_scope = 'district' then v_district end;
    if not authz.can_manage_forms(v_scope) then
      raise exception using errcode = '42501', message = 'forms: you may not build forms here';
    end if;
    if p_name is null or p_name !~ '^[a-z][a-z0-9_]{1,29}$' then
      raise exception using errcode = '22023', message = 'forms: the short name is 2-30 lower-case letters, digits and _';
    end if;
    select p.module_key into v_module from iam.permissions p where p.code = p_submit_permission;
    if v_module is null or not exists (select 1 from iam.permissions p where p.code = p_read_permission) then
      raise exception using errcode = '22023', message = 'forms: choose who fills it in and who reads it';
    end if;
    if p_definition is null then
      raise exception using errcode = '22023', message = 'forms: a new form starts with a first draft';
    end if;
    v_problem := config.form_definition_problem(p_definition);
    if v_problem is not null then
      raise exception using errcode = '22023', message = 'forms: ' || v_problem;
    end if;
    v_key := v_module || '.' || case when v_scope is not null then config.form_district_segment(v_scope) || '.' else '' end || p_name;
    insert into config.forms (key, district_id, module_key, purpose, title_en, title_te, description_en, description_te, read_permission,
                              submit_permission, is_sample, source_system)
    values (v_key, v_scope, v_module, p_purpose, btrim(p_title_en), nullif(btrim(p_title_te), ''), nullif(btrim(p_description_en), ''),
            nullif(btrim(p_description_te), ''), p_read_permission, p_submit_permission, false, 'portal');
    insert into config.form_versions (form_key, version, status, definition, change_note, source_system)
    values (v_key, 1, 'draft', p_definition, null, 'portal');
    return v_key;
  end if;

  perform portal.form_row(v_district, p_key);
  perform portal.form_require_manage(p_key);
  update config.forms f
     set title_en = btrim(p_title_en), title_te = nullif(btrim(p_title_te), ''),
         description_en = nullif(btrim(p_description_en), ''), description_te = nullif(btrim(p_description_te), '')
   where f.key = p_key and f.row_version = p_row_version;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    raise exception using errcode = '40001', message = 'forms: someone else changed this form; reload';
  end if;
  return p_key;
end;
$$;

comment on function portal.form_save(text, text, integer, text, text, text, text, text, text, text, text, text, jsonb) is 'New form (p_key null): scope district (this district; field.form.manage + delegated forms.manage) or state (Super Admin), a short name (key <module>.<district segment>.<name> or <module>.<name>, module = that of the submit permission), purpose, titles, descriptions, read / submit permissions and the first draft definition (checked by config.form_definition_problem). Existing form: titles and descriptions only (row_version, 40001). The guards and RLS decide again. Returns the key. Security invoker.';

create function portal.form_new_version(p_district_code text, p_key text, p_change_note text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_def      jsonb;
  v_next     integer;
  v_id       uuid;
begin
  perform portal.form_row(v_district, p_key);
  perform portal.form_require_manage(p_key);
  if length(coalesce(p_change_note, '')) > 500 then
    raise exception using errcode = '22023', message = 'forms: the change note is up to 500 characters';
  end if;
  if exists (select 1 from config.form_versions v where v.form_key = p_key and v.status = 'draft' and v.deleted_at is null) then
    raise exception using errcode = '22023', message = 'forms: a draft is already open';
  end if;
  select v.definition into v_def from config.form_versions v
   where v.form_key = p_key order by (v.deleted_at is null) desc, v.version desc limit 1;
  if v_def is null then
    raise exception using errcode = 'P0002', message = 'forms: version not found';
  end if;
  select coalesce(max(v.version), 0) + 1 into v_next from config.form_versions v where v.form_key = p_key;
  insert into config.form_versions (form_key, version, status, definition, change_note, source_system)
  values (p_key, v_next, 'draft', v_def, nullif(btrim(p_change_note), ''), 'portal')
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.form_new_version(text, text, text) is 'Opens a draft version copied from the newest version of the form (number = highest + 1). One open draft per form (22023 "forms: a draft is already open"). Needs authz.can_manage_form. Returns the draft id. Security invoker.';

create function portal.form_save_draft(p_district_code text, p_version_id uuid, p_row_version integer, p_definition jsonb, p_change_note text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_version  config.form_versions;
  v_problem  text;
  v_rv       integer;
begin
  v_version := portal.form_version_row(v_district, p_version_id);
  perform portal.form_require_manage(v_version.form_key);
  if v_version.status <> 'draft' then
    raise exception using errcode = '42501', message = 'forms: a published version is never changed; make a new version';
  end if;
  if p_definition is null or octet_length(p_definition::text) > 262144 then
    raise exception using errcode = '22023', message = 'forms: the definition is missing or too large';
  end if;
  if length(coalesce(p_change_note, '')) > 500 then
    raise exception using errcode = '22023', message = 'forms: the change note is up to 500 characters';
  end if;
  v_problem := config.form_definition_problem(p_definition);
  if v_problem is not null then
    raise exception using errcode = '22023', message = 'forms: ' || v_problem;
  end if;
  update config.form_versions v
     set definition = p_definition, change_note = nullif(btrim(p_change_note), '')
   where v.id = p_version_id and v.row_version = p_row_version
  returning v.row_version into v_rv;
  if v_rv is null then
    raise exception using errcode = '40001', message = 'forms: someone else saved this draft first; reload';
  end if;
  return v_rv;
end;
$$;

comment on function portal.form_save_draft(text, uuid, integer, jsonb, text) is 'Saves a draft''s definition and change note. The definition is checked by config.form_definition_problem before it is stored (22023 "forms: <problem>"); published versions are refused (42501); row_version mismatch = 40001. Returns the new row_version. Security invoker.';

create function portal.form_check(p_district_code text, p_definition jsonb, p_answers jsonb, p_complete boolean)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_problem text;
begin
  perform field.district_id(p_district_code);
  if not authz.is_member() then
    raise exception using errcode = '42501', message = 'forms: not signed in';
  end if;
  if octet_length(coalesce(p_definition::text, '')) > 262144 or octet_length(coalesce(p_answers::text, '')) > 65536 then
    raise exception using errcode = '22023', message = 'forms: too large to check';
  end if;
  v_problem := config.form_definition_problem(p_definition);
  return jsonb_build_object(
    'problem', v_problem,
    'gaps', case when v_problem is null then to_jsonb(config.form_translation_gaps(p_definition)) else '[]'::jsonb end,
    'errors', case when v_problem is null then config.form_answer_errors(p_definition, coalesce(p_answers, '{}'::jsonb), coalesce(p_complete, true))
                   else '{}'::jsonb end);
end;
$$;

comment on function portal.form_check(text, jsonb, jsonb, boolean) is 'The builder''s "Check with the database": the definition problem (config.form_definition_problem), the Telugu gaps (config.form_translation_gaps) and the errors the database would give for these test answers (config.form_answer_errors; p_complete = as sent, else as a draft). Stores nothing. Members of the district. Security invoker.';

create function portal.form_publish(p_district_code text, p_version_id uuid, p_row_version integer, p_confirm_removed boolean)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_version  config.form_versions;
  v_form     config.forms;
  v_gaps     text[];
  v_old      jsonb;
  v_usage    jsonb;
  v_removed  text[];
  v_rv       integer;
begin
  v_version := portal.form_version_row(v_district, p_version_id);
  v_form := portal.form_row(v_district, v_version.form_key);
  perform portal.form_require_manage(v_version.form_key);
  if v_version.status <> 'draft' then
    raise exception using errcode = '22023', message = 'forms: only a draft is published';
  end if;
  v_gaps := config.form_translation_gaps(v_version.definition);
  if cardinality(v_gaps) > 0 then
    raise exception using errcode = '22023', message = 'forms: telugu missing: ' || v_gaps[1], detail = to_jsonb(v_gaps)::text;
  end if;
  select v.definition into v_old from config.form_versions v
   where v.form_key = v_version.form_key and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  if v_old is not null then
    v_usage := config.form_usage(v_version.form_key, v_form.district_id);
    with o as (
      select f.value ->> 'key' as k, f.value ->> 'type' as t
        from jsonb_array_elements(v_old -> 'sections') s cross join lateral jsonb_array_elements(s.value -> 'fields') f
    ), n as (
      select f.value ->> 'key' as k, f.value ->> 'type' as t
        from jsonb_array_elements(v_version.definition -> 'sections') s cross join lateral jsonb_array_elements(s.value -> 'fields') f
    )
    select array_agg(o.k order by o.k) into v_removed
      from o left join n on n.k = o.k
     where (n.k is null or n.t <> o.t) and coalesce((v_usage -> 'answers' ->> o.k)::integer, 0) > 0;
  end if;
  if cardinality(v_removed) > 0 and not coalesce(p_confirm_removed, false) then
    raise exception using errcode = '22023', message = 'forms: confirm removed fields: ' || array_to_string(v_removed, ', '),
      detail = to_jsonb(v_removed)::text;
  end if;
  update config.form_versions v set status = 'published'
   where v.id = p_version_id and v.row_version = p_row_version
  returning v.row_version into v_rv;
  if v_rv is null then
    raise exception using errcode = '40001', message = 'forms: someone else saved this draft first; reload';
  end if;
  return jsonb_build_object('version', v_version.version, 'removed', to_jsonb(coalesce(v_removed, '{}'::text[])));
end;
$$;

comment on function portal.form_publish(text, uuid, integer, boolean) is 'Publishes a draft (it becomes immutable and is offered from now on; the older published version is superseded, not retired). Refused while Telugu text is missing (22023 "forms: telugu missing: <path>", every gap in DETAIL). When a field of the newest published version that has answers in submissions is removed or changes type, refused until p_confirm_removed (22023 "forms: confirm removed fields: <keys>"); the answers stay with their version. row_version mismatch = 40001. Security invoker.';

create function portal.form_retire(p_district_code text, p_version_id uuid, p_row_version integer)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_version  config.form_versions;
  v_rv       integer;
begin
  v_version := portal.form_version_row(v_district, p_version_id);
  perform portal.form_require_manage(v_version.form_key);
  if v_version.status <> 'published' then
    raise exception using errcode = '22023', message = 'forms: only a published version is retired';
  end if;
  update config.form_versions v set status = 'retired'
   where v.id = p_version_id and v.row_version = p_row_version
  returning v.row_version into v_rv;
  if v_rv is null then
    raise exception using errcode = '40001', message = 'forms: someone else changed this version; reload';
  end if;
  return v_rv;
end;
$$;

comment on function portal.form_retire(text, uuid, integer) is 'Retires a published version: no new reports are started or sent against it; sent ones stay valid. The newest remaining published version is offered (none = the form is not offered). Security invoker.';

create function portal.form_discard_draft(p_district_code text, p_version_id uuid, p_row_version integer)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_version  config.form_versions;
  v_rv       integer;
begin
  v_version := portal.form_version_row(v_district, p_version_id);
  perform portal.form_require_manage(v_version.form_key);
  if v_version.status <> 'draft' then
    raise exception using errcode = '22023', message = 'forms: only a draft is discarded';
  end if;
  update config.form_versions v set deleted_at = now(), record_status = 'deleted'
   where v.id = p_version_id and v.row_version = p_row_version
  returning v.row_version into v_rv;
  if v_rv is null then
    raise exception using errcode = '40001', message = 'forms: someone else saved this draft first; reload';
  end if;
end;
$$;

comment on function portal.form_discard_draft(text, uuid, integer) is 'Discards an open draft (soft delete; its number is not reused). Security invoker.';

create function portal.form_set_active(p_district_code text, p_key text, p_row_version integer, p_active boolean)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_rv       integer;
begin
  perform portal.form_row(v_district, p_key);
  perform portal.form_require_manage(p_key);
  update config.forms f set record_status = case when coalesce(p_active, false) then 'active' else 'inactive' end
   where f.key = p_key and f.row_version = p_row_version
  returning f.row_version into v_rv;
  if v_rv is null then
    raise exception using errcode = '40001', message = 'forms: someone else changed this form; reload';
  end if;
  return v_rv;
end;
$$;

comment on function portal.form_set_active(text, text, integer, boolean) is 'Switches a form on or off: an inactive form is not offered for new reports (its versions and submissions stay). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- The report form chooser: state forms plus the district's own (same signature as 20261130200100).
-- ---------------------------------------------------------------------------------------------
create or replace function portal.field_forms(p_district_code text)
returns table (form_key text, purpose text, title_en text, title_te text, description_en text, description_te text, is_sample boolean,
               version_id uuid, version integer, definition jsonb, published_at timestamptz, can_submit boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null)
  select f.key, f.purpose, f.title_en, f.title_te, f.description_en, f.description_te, f.is_sample, v.id, v.version, v.definition,
         v.published_at, authz.can_anywhere(f.submit_permission) and exists (select 1 from d)
    from config.forms f
    cross join d
    join config.form_versions v on v.form_key = f.key and v.status = 'published' and v.deleted_at is null
   where f.deleted_at is null and f.record_status = 'active'
     and (f.district_id is null or f.district_id = d.id)
     and v.version = (select max(x.version) from config.form_versions x where x.form_key = f.key and x.status = 'published' and x.deleted_at is null)
   order by f.sort_order, f.title_en;
$$;

comment on function portal.field_forms(text) is 'Forms offered for new reports: active state forms and this district''s own forms, each with its newest published version (definition included), and whether the caller holds the form''s submit permission anywhere (the place is checked on save). Rows only for a district the caller can see. A version published on the Forms screens is offered at the next load (no deploy). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.form_row(uuid, text), portal.form_version_row(uuid, uuid), portal.form_require_manage(text),
  portal.form_list(text), portal.form_get(text, text), portal.form_options(text),
  portal.form_save(text, text, integer, text, text, text, text, text, text, text, text, text, jsonb),
  portal.form_new_version(text, text, text), portal.form_save_draft(text, uuid, integer, jsonb, text),
  portal.form_check(text, jsonb, jsonb, boolean), portal.form_publish(text, uuid, integer, boolean),
  portal.form_retire(text, uuid, integer), portal.form_discard_draft(text, uuid, integer),
  portal.form_set_active(text, text, integer, boolean)
  from public;
grant execute on function
  portal.form_row(uuid, text), portal.form_version_row(uuid, uuid), portal.form_require_manage(text),
  portal.form_list(text), portal.form_get(text, text), portal.form_options(text),
  portal.form_save(text, text, integer, text, text, text, text, text, text, text, text, text, jsonb),
  portal.form_new_version(text, text, text), portal.form_save_draft(text, uuid, integer, jsonb, text),
  portal.form_check(text, jsonb, jsonb, boolean), portal.form_publish(text, uuid, integer, boolean),
  portal.form_retire(text, uuid, integer), portal.form_discard_draft(text, uuid, integer),
  portal.form_set_active(text, text, integer, boolean)
  to authenticated, service_role;
