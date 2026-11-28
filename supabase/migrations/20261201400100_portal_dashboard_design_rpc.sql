-- Module: dashboard · Portal functions of the dashboard designer and the district home drawn from the published layout
-- (DATABASE_DESIGN §14.1.5; ADR-22; OPEN_DECISIONS #395-#409).
-- Every function is SECURITY INVOKER: the RLS of config.dashboard_layouts / _versions / _widgets (authz.can_design_dashboard,
-- authz.dashboard_version_visible) and the guards decide every row and every step; the explicit checks here only give a
-- clear refusal first. Errors: 42501 not allowed, 22023 invalid (the widget problem code in brackets), 40001 someone else
-- saved first, P0002 not found.
-- portal.dashboard_home is replaced with the same signature: the widgets now come from the published layout of the
-- dashboard for the viewer's district (district variant beats the state template; no layout = config.dashboard_widgets as
-- before), and the result names the layout version shown. Additive otherwise.

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema config; not exposed through the API)
-- ---------------------------------------------------------------------------------------------
create function config.dashboard_district(p_district_code text)
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
  select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function config.dashboard_district(text) is 'District id for a code the caller can see (core.districts RLS); null otherwise.';

create function config.dashboard_designer_gate(p_district_id uuid)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if p_district_id is null or not (authz.has_full_control() or authz.can('dashboard.layout.manage', p_district_id, null)) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to design the dashboards of this district';
  end if;
end;
$$;

comment on function config.dashboard_designer_gate(uuid) is 'First check of every designer function: the district is visible to the caller and the caller holds dashboard.layout.manage there (or is the Super Admin); 42501 otherwise. Changing a layout needs authz.can_design_dashboard as well (delegation), checked by each function and by RLS.';

create function config.dashboard_person_name(p_user_id uuid)
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select case when p_user_id is not null and (p_user_id = auth.uid() or authz.can_read_profile(p_user_id))
              then (select pr.full_name from iam.profiles pr where pr.id = p_user_id) end;
$$;

comment on function config.dashboard_person_name(uuid) is 'Name of a person for the version history, only when the caller may read that profile or is that person; null otherwise.';

create function config.dashboard_widgets_json(p_version_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', w.id, 'seq', w.seq, 'kind', w.kind, 'size', w.size, 'indicator_code', w.indicator_code,
           'of_indicator_code', w.of_indicator_code, 'sub_indicator_codes', to_jsonb(w.sub_indicator_codes),
           'programme_code', w.programme_code, 'settings', w.settings, 'title_en', w.title_en, 'title_te', w.title_te,
           'body_en', w.body_en, 'body_te', w.body_te, 'row_version', w.row_version)
         order by w.seq), '[]'::jsonb)
    from config.dashboard_layout_widgets w
   where w.version_id = p_version_id and w.deleted_at is null and w.record_status = 'active';
$$;

comment on function config.dashboard_widgets_json(uuid) is 'The live widgets of a layout version in display order, as the portal draws them (rows the caller may read: RLS).';

create function config.dashboard_resolved(p_dashboard_id uuid, p_district_id uuid)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v record;
begin
  select ver.id, ver.version_no, l.id as layout_id, l.district_id into v
    from config.dashboard_layouts l
    join config.dashboard_layout_versions ver on ver.layout_id = l.id and ver.status = 'published' and ver.deleted_at is null
   where l.dashboard_id = p_dashboard_id and l.deleted_at is null and l.record_status = 'active'
     and (l.district_id = p_district_id or l.district_id is null)
   order by (l.district_id is null), l.created_at
   limit 1;
  if found then
    return jsonb_build_object(
      'layout', jsonb_build_object('layout_id', v.layout_id, 'version_id', v.id, 'version_no', v.version_no,
                                   'scope', case when v.district_id is null then 'state' else 'district' end),
      'widgets', config.dashboard_widgets_json(v.id));
  end if;
  return jsonb_build_object(
    'layout', null,
    'widgets', coalesce((
      select jsonb_agg(jsonb_build_object(
               'seq', w.seq, 'kind', w.kind, 'indicator_code', w.indicator_code, 'of_indicator_code', w.of_indicator_code,
               'sub_indicator_codes', to_jsonb(w.sub_indicator_codes), 'programme_code', w.programme_code, 'settings', w.settings)
             order by w.seq)
        from config.dashboard_widgets w
       where w.dashboard_id = p_dashboard_id and w.deleted_at is null and w.record_status = 'active'), '[]'::jsonb));
end;
$$;

comment on function config.dashboard_resolved(uuid, uuid) is 'Which layout a district''s viewers see for a home dashboard (DATABASE_DESIGN §14.1.5): the published version of the district variant, else of the state template, else the dashboard''s config.dashboard_widgets (no layout). Returns {layout: {layout_id, version_id, version_no, scope} | null, widgets: [...]}. Security invoker.';

create function config.dashboard_copy_widgets(p_from uuid, p_to uuid)
returns integer
language sql
volatile
security invoker
set search_path = ''
as $$
  with ins as (
    insert into config.dashboard_layout_widgets (version_id, seq, kind, size, indicator_code, of_indicator_code, sub_indicator_codes,
                                                 programme_code, settings, title_en, title_te, body_en, body_te)
    select p_to, w.seq, w.kind, w.size, w.indicator_code, w.of_indicator_code, w.sub_indicator_codes, w.programme_code, w.settings,
           w.title_en, w.title_te, w.body_en, w.body_te
      from config.dashboard_layout_widgets w
     where w.version_id = p_from and w.deleted_at is null
     order by w.seq
    returning 1)
  select count(*)::integer from ins;
$$;

comment on function config.dashboard_copy_widgets(uuid, uuid) is 'Copies the live widgets of one version into a draft (start a draft, restore, start a district variant). Every copy passes the widget guard again. Security invoker.';

-- A version of a layout that belongs to this district's screens (state template or this district's variant), or nothing.
create function config.dashboard_version_in(p_district_id uuid, p_version_id uuid)
returns config.dashboard_layout_versions
language sql
stable
security invoker
set search_path = ''
as $$
  select v.* from config.dashboard_layout_versions v
   where v.id = p_version_id and (v.district_id is null or v.district_id = p_district_id);
$$;

comment on function config.dashboard_version_in(uuid, uuid) is 'The version (rows the caller may read) when it is the state template''s or this district''s; null otherwise.';

create function config.dashboard_text_array(p_value jsonb)
returns text[]
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then
    return '{}'::text[];
  end if;
  if jsonb_typeof(p_value) <> 'array' or exists (select 1 from jsonb_array_elements(p_value) e where jsonb_typeof(e) <> 'string') then
    raise exception using errcode = '22023', message = 'dashboards: the widget is not valid (sub_unknown)';
  end if;
  return array(select e #>> '{}' from jsonb_array_elements(p_value) with ordinality as x(e, o) order by o);
end;
$$;

comment on function config.dashboard_text_array(jsonb) is 'A JSON array of strings as text[] (null = empty); 22023 otherwise.';

revoke execute on function config.dashboard_designer_gate(uuid), config.dashboard_district(text), config.dashboard_person_name(uuid), config.dashboard_widgets_json(uuid),
  config.dashboard_resolved(uuid, uuid), config.dashboard_copy_widgets(uuid, uuid), config.dashboard_version_in(uuid, uuid),
  config.dashboard_text_array(jsonb) from public;
grant execute on function config.dashboard_designer_gate(uuid), config.dashboard_district(text), config.dashboard_person_name(uuid), config.dashboard_widgets_json(uuid),
  config.dashboard_resolved(uuid, uuid), config.dashboard_copy_widgets(uuid, uuid), config.dashboard_version_in(uuid, uuid),
  config.dashboard_text_array(jsonb) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- The district home: the role default dashboard drawn from its published layout (replaced; same signature)
-- ---------------------------------------------------------------------------------------------
create or replace function portal.dashboard_home(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'dashboard', (
      select jsonb_build_object(
        'key', db.key, 'template', db.template, 'name_en', db.name_en, 'name_te', db.name_te,
        'layout', r.resolved -> 'layout', 'widgets', r.resolved -> 'widgets')
        from config.dashboards db
        cross join lateral (select config.dashboard_resolved(db.id, d.id) as resolved) r
       where db.deleted_at is null and db.record_status = 'active' and db.placement = 'home'
         and authz.can(db.view_permission, d.id, null)
       order by db.priority, db.key
       limit 1),
    'can', jsonb_build_object(
      'figures_read', authz.can('proj.aggregate.read', d.id, null),
      'figures_create', authz.can('proj.aggregate.create', d.id, null),
      'figures_verify', authz.can('proj.aggregate.verify', d.id, null),
      'design', authz.has_full_control() or authz.can('dashboard.layout.manage', d.id, null)
    )
  )
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.dashboard_home(text) is 'The district home of the caller (security invoker): district, the role default dashboard (first active config.dashboards row by priority whose view_permission the caller holds district-wide; null = none, the portal shows its empty state) with the widgets of its published layout for this district (district variant, else state template, else config.dashboard_widgets; DATABASE_DESIGN §14.1.5) and the layout version shown, and what the caller may do with figures and the designer district-wide. null = district not visible.';

-- ---------------------------------------------------------------------------------------------
-- Designer reads
-- ---------------------------------------------------------------------------------------------
create function portal.dashboard_design_catalogue()
returns table (code text, name_en text, name_te text, description_en text, description_te text, sizes text[], default_size text,
               indicator_mode text, indicator_shapes text[], indicator_dimensions text[], of_allowed boolean, sub_min integer,
               sub_max integer, sub_dimensions text[], settings_keys text[], settings_required text[], title_mode text,
               body_mode text, max_per_layout integer, sort_order integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select k.code, k.name_en, k.name_te, k.description_en, k.description_te, k.sizes, k.default_size, k.indicator_mode,
         k.indicator_shapes, k.indicator_dimensions, k.of_allowed, k.sub_min, k.sub_max, k.sub_dimensions, k.settings_keys,
         k.settings_required, k.title_mode, k.body_mode, k.max_per_layout, k.sort_order
    from config.dashboard_widget_kinds k
   where k.deleted_at is null and k.record_status = 'active'
   order by k.sort_order, k.code;
$$;

comment on function portal.dashboard_design_catalogue() is 'The widget catalogue (config.dashboard_widget_kinds; members only through RLS) for the designer palette and settings panel. Security invoker.';

create function portal.dashboard_design_overview(p_district_code text)
returns table (dashboard_key text, dashboard_name_en text, dashboard_name_te text, view_permission text, priority integer,
               scope text, layout_id uuid, published_version_id uuid, published_version_no integer, published_at timestamptz,
               published_by_name text, draft_version_id uuid, draft_version_no integer, draft_updated_at timestamptz,
               widget_count integer, in_use boolean, can_edit boolean)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
begin
  perform config.dashboard_designer_gate(v_district);
  return query
  with scopes as (
    select db.id as dashboard_id, db.key, db.name_en, db.name_te, db.view_permission, db.priority, s.scope,
           case when s.scope = 'district' then v_district end as district_id
      from config.dashboards db
     cross join (values ('state'), ('district')) as s(scope)
     where db.placement = 'home' and db.deleted_at is null and db.record_status = 'active'
  ),
  lay as (
    select sc.*, l.id as layout_id,
           (select v.id from config.dashboard_layout_versions v where v.layout_id = l.id and v.status = 'published' and v.deleted_at is null) as pub_id,
           (select v.id from config.dashboard_layout_versions v where v.layout_id = l.id and v.status = 'draft' and v.deleted_at is null) as draft_id
      from scopes sc
      left join config.dashboard_layouts l on l.dashboard_id = sc.dashboard_id and l.district_id is not distinct from sc.district_id
                                          and l.deleted_at is null and l.record_status = 'active'
  )
  select x.key, x.name_en, x.name_te, x.view_permission, x.priority, x.scope, x.layout_id,
         x.pub_id, pv.version_no, pv.published_at, config.dashboard_person_name(pv.published_by),
         x.draft_id, dv.version_no, dv.updated_at,
         (select count(*)::integer from config.dashboard_layout_widgets w
           where w.version_id = coalesce(x.draft_id, x.pub_id) and w.deleted_at is null),
         case when x.scope = 'district' then x.pub_id is not null
              else not exists (select 1 from lay o where o.dashboard_id = x.dashboard_id and o.scope = 'district' and o.pub_id is not null) end,
         authz.can_design_dashboard(x.district_id)
    from lay x
    left join config.dashboard_layout_versions pv on pv.id = x.pub_id
    left join config.dashboard_layout_versions dv on dv.id = x.draft_id
   order by x.priority, x.key, (x.scope = 'district');
end;
$$;

comment on function portal.dashboard_design_overview(text) is 'Designer list: for every role default dashboard its state template and this district''s variant (layout null = none yet), with the published and draft versions, widget count, which one the district''s viewers see now (in_use) and whether the caller may change it (authz.can_design_dashboard). Needs dashboard.layout.manage in the district (or the Super Admin). Security invoker.';

create function portal.dashboard_design_layout(p_district_code text, p_layout_id uuid)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  l          config.dashboard_layouts%rowtype;
  db         config.dashboards%rowtype;
begin
  perform config.dashboard_designer_gate(v_district);
  select * into l from config.dashboard_layouts x
   where x.id = p_layout_id and x.deleted_at is null and (x.district_id is null or x.district_id = v_district);
  if not found then
    return null;
  end if;
  select * into db from config.dashboards x where x.id = l.dashboard_id;
  return jsonb_build_object(
    'id', l.id,
    'scope', case when l.district_id is null then 'state' else 'district' end,
    'row_version', l.row_version,
    'can_edit', authz.can_design_dashboard(l.district_id),
    'in_use', case when l.district_id is not null
                   then exists (select 1 from config.dashboard_layout_versions v where v.layout_id = l.id and v.status = 'published' and v.deleted_at is null)
                   else not exists (select 1 from config.dashboard_layouts o join config.dashboard_layout_versions v on v.layout_id = o.id
                                     where o.dashboard_id = l.dashboard_id and o.district_id = v_district and o.deleted_at is null
                                       and o.record_status = 'active' and v.status = 'published' and v.deleted_at is null) end,
    'dashboard', jsonb_build_object('key', db.key, 'template', db.template, 'name_en', db.name_en, 'name_te', db.name_te,
                                    'view_permission', db.view_permission),
    'versions', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', v.id, 'version_no', v.version_no, 'status', v.status, 'change_note', v.change_note,
               'based_on_version_no', b.version_no, 'based_on_scope', case when b.id is null then null when b.district_id is null then 'state' else 'district' end,
               'widget_count', (select count(*) from config.dashboard_layout_widgets w where w.version_id = v.id and w.deleted_at is null),
               'created_at', v.created_at, 'created_by_name', config.dashboard_person_name(v.created_by),
               'updated_at', v.updated_at, 'published_at', v.published_at, 'published_by_name', config.dashboard_person_name(v.published_by),
               'row_version', v.row_version)
             order by v.version_no desc)
        from config.dashboard_layout_versions v
        left join config.dashboard_layout_versions b on b.id = v.based_on_version_id
       where v.layout_id = l.id and v.deleted_at is null), '[]'::jsonb));
end;
$$;

comment on function portal.dashboard_design_layout(text, uuid) is 'One layout (the state template or this district''s variant) with its dashboard, whether the caller may change it, whether the district''s viewers see it now, and its versions newest first (drafts and superseded only for designers: RLS). null = not found here. Needs dashboard.layout.manage in the district. Security invoker.';

create function portal.dashboard_design_widgets(p_district_code text, p_version_id uuid)
returns table (id uuid, seq integer, kind text, size text, indicator_code text, of_indicator_code text, sub_indicator_codes text[],
               programme_code text, settings jsonb, title_en text, title_te text, body_en text, body_te text, row_version integer)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
begin
  perform config.dashboard_designer_gate(v_district);
  return query
  select w.id, w.seq, w.kind, w.size, w.indicator_code, w.of_indicator_code, w.sub_indicator_codes, w.programme_code, w.settings,
         w.title_en, w.title_te, w.body_en, w.body_te, w.row_version
    from config.dashboard_layout_widgets w
    join config.dashboard_layout_versions v on v.id = w.version_id
   where w.version_id = p_version_id and w.deleted_at is null and (v.district_id is null or v.district_id = v_district)
   order by w.seq;
end;
$$;

comment on function portal.dashboard_design_widgets(text, uuid) is 'The live widgets of a version (state template or this district''s variant) in order, for the designer (rows the caller may read: RLS). Security invoker.';

create function portal.dashboard_design_preview(p_district_code text, p_version_id uuid)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  v          config.dashboard_layout_versions%rowtype;
begin
  perform config.dashboard_designer_gate(v_district);
  v := config.dashboard_version_in(v_district, p_version_id);
  if v.id is null or v.deleted_at is not null then
    return null;
  end if;
  return (
    select jsonb_build_object(
      'key', db.key, 'template', db.template, 'name_en', db.name_en, 'name_te', db.name_te,
      'layout', jsonb_build_object('layout_id', l.id, 'version_id', v.id, 'version_no', v.version_no, 'status', v.status,
                                   'scope', case when l.district_id is null then 'state' else 'district' end),
      'widgets', config.dashboard_widgets_json(v.id))
      from config.dashboard_layouts l
      join config.dashboards db on db.id = l.dashboard_id
     where l.id = v.layout_id);
end;
$$;

comment on function portal.dashboard_design_preview(text, uuid) is 'A version (draft, published or superseded) drawn like the district home, for the designer''s live preview with the district''s real figures: {key, template, name, layout, widgets}. null = not found here. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Designer writes
-- ---------------------------------------------------------------------------------------------
create function portal.dashboard_design_start_draft(p_district_code text, p_layout_id uuid)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  l          config.dashboard_layouts%rowtype;
  v_pub      uuid;
  v_id       uuid;
begin
  perform config.dashboard_designer_gate(v_district);
  select * into l from config.dashboard_layouts x
   where x.id = p_layout_id and x.deleted_at is null and (x.district_id is null or x.district_id = v_district);
  if v_district is null or not found then
    raise exception using errcode = 'P0002', message = 'dashboards: layout not found';
  end if;
  if not authz.can_design_dashboard(l.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  select v.id into v_id from config.dashboard_layout_versions v where v.layout_id = l.id and v.status = 'draft' and v.deleted_at is null;
  if v_id is not null then
    return v_id; -- one draft per layout: open the existing one
  end if;
  select v.id into v_pub from config.dashboard_layout_versions v where v.layout_id = l.id and v.status = 'published' and v.deleted_at is null;
  insert into config.dashboard_layout_versions (layout_id, based_on_version_id) values (l.id, v_pub) returning id into v_id;
  if v_pub is not null then
    perform config.dashboard_copy_widgets(v_pub, v_id);
  end if;
  return v_id;
end;
$$;

comment on function portal.dashboard_design_start_draft(text, uuid) is 'Opens the draft of a layout: the existing one, else a new version copied from the published one. Needs authz.can_design_dashboard for the layout''s scope. Security invoker.';

create function portal.dashboard_design_create_variant(p_district_code text, p_dashboard_key text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  db         config.dashboards%rowtype;
  v_source   uuid;
  v_layout   uuid;
  v_first    uuid;
  v_copied   integer;
begin
  perform config.dashboard_designer_gate(v_district);
  if v_district is null or not authz.can_design_dashboard(v_district) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to design this district''s dashboards';
  end if;
  select * into db from config.dashboards x
   where x.key = p_dashboard_key and x.placement = 'home' and x.deleted_at is null and x.record_status = 'active';
  if not found then
    raise exception using errcode = 'P0002', message = 'dashboards: dashboard not found';
  end if;
  if exists (select 1 from config.dashboard_layouts x where x.dashboard_id = db.id and x.district_id = v_district and x.deleted_at is null) then
    raise exception using errcode = '22023', message = 'dashboards: this district already has its own layout (variant_exists)';
  end if;
  select v.id into v_source
    from config.dashboard_layouts x
    join config.dashboard_layout_versions v on v.layout_id = x.id and v.status = 'published' and v.deleted_at is null
   where x.dashboard_id = db.id and x.district_id is null and x.deleted_at is null and x.record_status = 'active';
  insert into config.dashboard_layouts (dashboard_id, district_id) values (db.id, v_district) returning id into v_layout;
  -- Version 1 = what the district sees today (the state template, or the configured widgets), published at once: no change
  -- is visible until the designer publishes version 2.
  insert into config.dashboard_layout_versions (layout_id, based_on_version_id, change_note)
  values (v_layout, v_source, 'Copied from the state template.')
  returning id into v_first;
  if v_source is not null then
    v_copied := config.dashboard_copy_widgets(v_source, v_first);
  else
    with ins as (
      insert into config.dashboard_layout_widgets (version_id, seq, kind, size, indicator_code, of_indicator_code, sub_indicator_codes,
                                                   programme_code, settings)
      select v_first, w.seq, w.kind, k.default_size, w.indicator_code, w.of_indicator_code, w.sub_indicator_codes, w.programme_code, w.settings
        from config.dashboard_widgets w
        join config.dashboard_widget_kinds k on k.code = w.kind
       where w.dashboard_id = db.id and w.deleted_at is null and w.record_status = 'active'
       order by w.seq
      returning 1)
    select count(*)::integer into v_copied from ins;
  end if;
  if v_copied > 0 then
    update config.dashboard_layout_versions set status = 'published' where id = v_first;
    perform portal.dashboard_design_start_draft(p_district_code, v_layout);
  end if;
  return v_layout;
end;
$$;

comment on function portal.dashboard_design_create_variant(text, text) is 'Starts this district''s own layout of a role default dashboard: version 1 is a published copy of what the district sees today (the state template), so nothing changes for viewers; version 2 is opened as the draft to edit. One variant per dashboard and district. Needs authz.can_design_dashboard(district). Security invoker.';

create function portal.dashboard_design_add_widget(p_district_code text, p_version_id uuid, p_kind text, p_size text,
  p_indicator_code text, p_of_indicator_code text, p_sub_indicator_codes jsonb, p_programme_code text, p_settings jsonb,
  p_title_en text, p_title_te text, p_body_en text, p_body_te text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  v          config.dashboard_layout_versions%rowtype;
  v_size     text;
  v_id       uuid;
begin
  perform config.dashboard_designer_gate(v_district);
  v := config.dashboard_version_in(v_district, p_version_id);
  if v_district is null or v.id is null or v.deleted_at is not null then
    raise exception using errcode = 'P0002', message = 'dashboards: version not found';
  end if;
  if not authz.can_design_dashboard(v.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  if v.status <> 'draft' then
    raise exception using errcode = '22023', message = 'dashboards: widgets are added to a draft (not_draft)';
  end if;
  select coalesce(nullif(btrim(p_size), ''), k.default_size) into v_size from config.dashboard_widget_kinds k where k.code = p_kind;
  insert into config.dashboard_layout_widgets (version_id, seq, kind, size, indicator_code, of_indicator_code, sub_indicator_codes,
                                               programme_code, settings, title_en, title_te, body_en, body_te)
  values (v.id,
          coalesce((select max(w.seq) from config.dashboard_layout_widgets w where w.version_id = v.id and w.deleted_at is null), 0) + 10,
          p_kind, coalesce(v_size, 'medium'), nullif(btrim(p_indicator_code), ''), nullif(btrim(p_of_indicator_code), ''),
          config.dashboard_text_array(p_sub_indicator_codes), nullif(btrim(p_programme_code), ''), coalesce(p_settings, '{}'::jsonb),
          p_title_en, p_title_te, p_body_en, p_body_te)
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.dashboard_design_add_widget(text, uuid, text, text, text, text, jsonb, text, jsonb, text, text, text, text) is 'Adds a widget at the end of a draft (size = the kind''s default when not given). The guard checks it against the catalogue and the registries (22023 with the problem code). Security invoker.';

create function portal.dashboard_design_update_widget(p_district_code text, p_widget_id uuid, p_row_version integer, p_size text,
  p_indicator_code text, p_of_indicator_code text, p_sub_indicator_codes jsonb, p_programme_code text, p_settings jsonb,
  p_title_en text, p_title_te text, p_body_en text, p_body_te text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  w          config.dashboard_layout_widgets%rowtype;
  v_version  integer;
begin
  perform config.dashboard_designer_gate(v_district);
  select x.* into w from config.dashboard_layout_widgets x
   where x.id = p_widget_id and x.deleted_at is null and (x.district_id is null or x.district_id = v_district);
  if v_district is null or not found then
    raise exception using errcode = 'P0002', message = 'dashboards: widget not found';
  end if;
  if not authz.can_design_dashboard(w.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  update config.dashboard_layout_widgets x
     set size = coalesce(nullif(btrim(p_size), ''), x.size),
         indicator_code = nullif(btrim(p_indicator_code), ''),
         of_indicator_code = nullif(btrim(p_of_indicator_code), ''),
         sub_indicator_codes = config.dashboard_text_array(p_sub_indicator_codes),
         programme_code = nullif(btrim(p_programme_code), ''),
         settings = coalesce(p_settings, '{}'::jsonb),
         title_en = p_title_en, title_te = p_title_te, body_en = p_body_en, body_te = p_body_te
   where x.id = w.id and x.row_version = coalesce(p_row_version, -1)
  returning x.row_version into v_version;
  if v_version is null then
    raise exception using errcode = '40001', message = 'dashboards: the widget changed in the meantime';
  end if;
  return v_version;
end;
$$;

comment on function portal.dashboard_design_update_widget(text, uuid, integer, text, text, text, jsonb, text, jsonb, text, text, text, text) is 'Changes a widget of a draft (size, indicators, programme, settings, title, note); row version must match (40001). The guard checks it again. Security invoker.';

create function portal.dashboard_design_move_widget(p_district_code text, p_widget_id uuid, p_direction text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  w          config.dashboard_layout_widgets%rowtype;
  n          config.dashboard_layout_widgets%rowtype;
begin
  perform config.dashboard_designer_gate(v_district);
  if p_direction is null or p_direction not in ('up', 'down') then
    raise exception using errcode = '22023', message = 'dashboards: direction must be up or down';
  end if;
  select x.* into w from config.dashboard_layout_widgets x
   where x.id = p_widget_id and x.deleted_at is null and (x.district_id is null or x.district_id = v_district);
  if v_district is null or not found then
    raise exception using errcode = 'P0002', message = 'dashboards: widget not found';
  end if;
  if not authz.can_design_dashboard(w.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  if p_direction = 'up' then
    select x.* into n from config.dashboard_layout_widgets x
     where x.version_id = w.version_id and x.deleted_at is null and x.seq < w.seq order by x.seq desc limit 1;
  else
    select x.* into n from config.dashboard_layout_widgets x
     where x.version_id = w.version_id and x.deleted_at is null and x.seq > w.seq order by x.seq limit 1;
  end if;
  if n.id is null then
    return w.seq; -- already first / last
  end if;
  -- Swap through a reserved place (unique order among live widgets is checked row by row).
  update config.dashboard_layout_widgets set seq = 1000000 where id = w.id;
  update config.dashboard_layout_widgets set seq = w.seq where id = n.id;
  update config.dashboard_layout_widgets set seq = n.seq where id = w.id;
  return n.seq;
end;
$$;

comment on function portal.dashboard_design_move_widget(text, uuid, text) is 'Moves a widget of a draft one place up or down (swaps the order with its neighbour; first / last stays). The guard refuses it outside a draft. Security invoker.';

create function portal.dashboard_design_remove_widget(p_district_code text, p_widget_id uuid)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  w          config.dashboard_layout_widgets%rowtype;
begin
  perform config.dashboard_designer_gate(v_district);
  select x.* into w from config.dashboard_layout_widgets x
   where x.id = p_widget_id and x.deleted_at is null and (x.district_id is null or x.district_id = v_district);
  if v_district is null or not found then
    raise exception using errcode = 'P0002', message = 'dashboards: widget not found';
  end if;
  if not authz.can_design_dashboard(w.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  update config.dashboard_layout_widgets set deleted_at = now() where id = w.id;
end;
$$;

comment on function portal.dashboard_design_remove_widget(text, uuid) is 'Removes a widget from a draft (soft delete; the guard refuses it outside a draft). Security invoker.';

create function portal.dashboard_design_publish(p_district_code text, p_version_id uuid, p_row_version integer, p_change_note text)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  v          config.dashboard_layout_versions%rowtype;
  v_note     text := nullif(btrim(p_change_note), '');
begin
  perform config.dashboard_designer_gate(v_district);
  v := config.dashboard_version_in(v_district, p_version_id);
  if v_district is null or v.id is null or v.deleted_at is not null then
    raise exception using errcode = 'P0002', message = 'dashboards: version not found';
  end if;
  if not authz.can_design_dashboard(v.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to publish this layout';
  end if;
  if v.status <> 'draft' then
    raise exception using errcode = '22023', message = 'dashboards: only a draft is published (not_draft)';
  end if;
  if v.row_version <> coalesce(p_row_version, -1) then
    raise exception using errcode = '40001', message = 'dashboards: the draft changed in the meantime';
  end if;
  if v_note is not null and length(v_note) > 500 then
    raise exception using errcode = '22023', message = 'dashboards: the change note is too long (note_length)';
  end if;
  update config.dashboard_layout_versions set status = 'superseded'
   where layout_id = v.layout_id and status = 'published' and deleted_at is null;
  update config.dashboard_layout_versions set status = 'published', change_note = coalesce(v_note, change_note) where id = v.id;
  return v.version_no;
end;
$$;

comment on function portal.dashboard_design_publish(text, uuid, integer, text) is 'Publishes a draft (needs a widget; row version must match, 40001): the published version before it becomes superseded, and the district''s viewers see the new one at once. Needs authz.can_design_dashboard. Security invoker.';

create function portal.dashboard_design_restore(p_district_code text, p_version_id uuid)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  v          config.dashboard_layout_versions%rowtype;
  v_new      uuid;
  v_no       integer;
begin
  perform config.dashboard_designer_gate(v_district);
  v := config.dashboard_version_in(v_district, p_version_id);
  if v_district is null or v.id is null or v.deleted_at is not null then
    raise exception using errcode = 'P0002', message = 'dashboards: version not found';
  end if;
  if not authz.can_design_dashboard(v.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  if v.status <> 'superseded' then
    raise exception using errcode = '22023', message = 'dashboards: only an earlier published version is restored (not_superseded)';
  end if;
  if exists (select 1 from config.dashboard_layout_versions x where x.layout_id = v.layout_id and x.status = 'draft' and x.deleted_at is null) then
    raise exception using errcode = '22023', message = 'dashboards: publish or discard the open draft first (draft_open)';
  end if;
  insert into config.dashboard_layout_versions (layout_id, based_on_version_id, change_note)
  values (v.layout_id, v.id, format('Restored version %s.', v.version_no))
  returning id, version_no into v_new, v_no;
  perform config.dashboard_copy_widgets(v.id, v_new);
  update config.dashboard_layout_versions set status = 'superseded'
   where layout_id = v.layout_id and status = 'published' and deleted_at is null;
  update config.dashboard_layout_versions set status = 'published' where id = v_new;
  return v_no;
end;
$$;

comment on function portal.dashboard_design_restore(text, uuid) is 'Rolls a layout back: copies an earlier (superseded) version into a new version and publishes it, so history is never rewritten. Refused while a draft is open. Needs authz.can_design_dashboard. Security invoker.';

create function portal.dashboard_design_discard(p_district_code text, p_version_id uuid, p_row_version integer)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := config.dashboard_district(p_district_code);
  v          config.dashboard_layout_versions%rowtype;
begin
  perform config.dashboard_designer_gate(v_district);
  v := config.dashboard_version_in(v_district, p_version_id);
  if v_district is null or v.id is null or v.deleted_at is not null then
    raise exception using errcode = 'P0002', message = 'dashboards: version not found';
  end if;
  if not authz.can_design_dashboard(v.district_id) then
    raise exception using errcode = '42501', message = 'dashboards: you are not allowed to change this layout';
  end if;
  if v.status <> 'draft' then
    raise exception using errcode = '22023', message = 'dashboards: only a draft is discarded (not_draft)';
  end if;
  update config.dashboard_layout_versions set deleted_at = now()
   where id = v.id and row_version = coalesce(p_row_version, -1);
  if not found then
    raise exception using errcode = '40001', message = 'dashboards: the draft changed in the meantime';
  end if;
end;
$$;

comment on function portal.dashboard_design_discard(text, uuid, integer) is 'Discards a draft (soft delete; its number is not reused). Row version must match (40001). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.dashboard_design_catalogue(), portal.dashboard_design_overview(text), portal.dashboard_design_layout(text, uuid),
  portal.dashboard_design_widgets(text, uuid), portal.dashboard_design_preview(text, uuid),
  portal.dashboard_design_start_draft(text, uuid), portal.dashboard_design_create_variant(text, text),
  portal.dashboard_design_add_widget(text, uuid, text, text, text, text, jsonb, text, jsonb, text, text, text, text),
  portal.dashboard_design_update_widget(text, uuid, integer, text, text, text, jsonb, text, jsonb, text, text, text, text),
  portal.dashboard_design_move_widget(text, uuid, text), portal.dashboard_design_remove_widget(text, uuid),
  portal.dashboard_design_publish(text, uuid, integer, text), portal.dashboard_design_restore(text, uuid),
  portal.dashboard_design_discard(text, uuid, integer)
  from public;
grant execute on function
  portal.dashboard_design_catalogue(), portal.dashboard_design_overview(text), portal.dashboard_design_layout(text, uuid),
  portal.dashboard_design_widgets(text, uuid), portal.dashboard_design_preview(text, uuid),
  portal.dashboard_design_start_draft(text, uuid), portal.dashboard_design_create_variant(text, text),
  portal.dashboard_design_add_widget(text, uuid, text, text, text, text, jsonb, text, jsonb, text, text, text, text),
  portal.dashboard_design_update_widget(text, uuid, integer, text, text, text, jsonb, text, jsonb, text, text, text, text),
  portal.dashboard_design_move_widget(text, uuid, text), portal.dashboard_design_remove_widget(text, uuid),
  portal.dashboard_design_publish(text, uuid, integer, text), portal.dashboard_design_restore(text, uuid),
  portal.dashboard_design_discard(text, uuid, integer)
  to authenticated, service_role;
