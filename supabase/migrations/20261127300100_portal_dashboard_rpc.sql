-- Module: dashboard + programmes · Staff functions of the PD dashboard slice 1 (DATABASE_DESIGN §14.1.1).
-- Production calls them through supabase-js `.schema('portal').rpc(...)` with the user's session; the local stand-in calls
-- the same functions in PGlite with the same request.jwt.claims (ADR-22). config and proj stay unexposed.
-- Every function here is SECURITY INVOKER: the RLS policies of config.*, proj.* and core.districts and the guard
-- proj.tg_aggregate_guard decide every row. Inputs are validated here as well as in the portal's Zod schemas.

-- ---------------------------------------------------------------------------------------------
-- Helper (schema proj; not exposed through the API)
-- ---------------------------------------------------------------------------------------------
create function proj.district_for(p_district_code text)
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
    raise exception using errcode = '42501', message = 'figures: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function proj.district_for(text) is 'District id for a district code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function proj.trust_rank(p_level core.trust_level)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case p_level when 'published' then 5 when 'approved' then 4 when 'verified' then 3
                      when 'reported' then 2 else 1 end;
$$;

comment on function proj.trust_rank(core.trust_level) is 'Order of the trust ladder (ADR-08): published 5, approved 4, verified 3, reported 2, reference 1.';

-- ---------------------------------------------------------------------------------------------
-- The role default dashboard of a district
-- ---------------------------------------------------------------------------------------------
create function portal.dashboard_home(p_district_code text)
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
        'widgets', coalesce((
          select jsonb_agg(jsonb_build_object(
                   'seq', w.seq, 'kind', w.kind, 'indicator_code', w.indicator_code, 'of_indicator_code', w.of_indicator_code,
                   'sub_indicator_codes', to_jsonb(w.sub_indicator_codes), 'programme_code', w.programme_code, 'settings', w.settings)
                 order by w.seq)
            from config.dashboard_widgets w
           where w.dashboard_id = db.id and w.deleted_at is null and w.record_status = 'active'), '[]'::jsonb))
        from config.dashboards db
       where db.deleted_at is null and db.record_status = 'active' and db.placement = 'home'
         and authz.can(db.view_permission, d.id, null)
       order by db.priority, db.key
       limit 1),
    'can', jsonb_build_object(
      'figures_read', authz.can('proj.aggregate.read', d.id, null),
      'figures_create', authz.can('proj.aggregate.create', d.id, null),
      'figures_verify', authz.can('proj.aggregate.verify', d.id, null)
    )
  )
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.dashboard_home(text) is 'The district home of the caller (security invoker): district, the role default dashboard (first active config.dashboards row by priority whose view_permission the caller holds district-wide; null = none, the portal shows its empty state) with its widgets, and what the caller may do with figures district-wide. null = district not visible.';

create function portal.dashboard_page(p_district_code text, p_template text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select (
    select jsonb_build_object(
      'key', db.key, 'template', db.template, 'name_en', db.name_en, 'name_te', db.name_te,
      'widgets', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'seq', w.seq, 'kind', w.kind, 'indicator_code', w.indicator_code, 'of_indicator_code', w.of_indicator_code,
                 'sub_indicator_codes', to_jsonb(w.sub_indicator_codes), 'programme_code', w.programme_code, 'settings', w.settings)
               order by w.seq)
          from config.dashboard_widgets w
         where w.dashboard_id = db.id and w.deleted_at is null and w.record_status = 'active'), '[]'::jsonb))
      from config.dashboards db
     where db.deleted_at is null and db.record_status = 'active' and db.placement = 'page'
       and db.template = p_template and authz.can(db.view_permission, d.id, null)
     order by db.priority, db.key
     limit 1)
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.dashboard_page(text, text) is 'A section page drawn from configuration (config.dashboards placement page) with the given template, if the caller holds its view permission in the district (security invoker); null otherwise. The portal knows templates (how to draw), the rows decide which indicators and programmes.';

-- ---------------------------------------------------------------------------------------------
-- Resolved figures (one per key) for a district and for the state
-- ---------------------------------------------------------------------------------------------
create function portal.dashboard_values(p_district_code text)
returns table (scope text, report_id uuid, indicator_code text, programme_code text, sector_code text, value numeric,
               target_value numeric, achieved_value numeric, unit text, trust_level text, source_system text,
               source_note_en text, source_note_te text, as_of date, captured_on date, period_label text,
               quality_flag text, quality_note_en text, verified_at timestamptz, alternatives jsonb)
language sql
stable
security invoker
set search_path = ''
as $$
  with dist as (
    select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null
  ),
  candidates as (
    select case when r.district_id is null then 'state' else 'district' end as scope,
           r.id, r.indicator_code, p.code as programme_code, r.sector_code, r.value, r.target_value, r.achieved_value,
           r.unit, r.trust_level, r.source_system, r.source_note_en, r.source_note_te, r.as_of, r.captured_on,
           r.period_label, r.quality_flag, r.quality_note_en, r.verified_at, r.created_at, false as from_register
      from proj.aggregate_reports r
      left join proj.programmes p on p.id = r.programme_id
     where r.deleted_at is null and r.record_status = 'active' and r.geo_unit_id is null
       and (r.district_id is null or r.district_id = (select id from dist))
       and exists (select 1 from dist)
    union all
    select 'district', null::uuid, v.indicator_code, v.programme_code, v.sector_code, v.value, null, null, i.unit,
           'reported'::core.trust_level, 'register', v.source_note_en, null, v.as_of, v.as_of, null, null, null, null,
           now(), true
      from dist
      cross join lateral proj.register_indicator_values(dist.id) v
      join config.indicators i on i.code = v.indicator_code and i.method = 'register' and i.deleted_at is null
  ),
  ranked as (
    select c.*,
           row_number() over (
             partition by c.scope, c.indicator_code, c.programme_code, c.sector_code
             order by c.from_register desc,
                      (c.trust_level in ('verified', 'approved', 'published')) desc,
                      c.as_of desc,
                      proj.trust_rank(c.trust_level) desc,
                      c.source_system,
                      c.created_at desc,
                      c.id) as rn
      from candidates c
  )
  select w.scope, w.id, w.indicator_code, w.programme_code, w.sector_code, w.value, w.target_value, w.achieved_value,
         w.unit, w.trust_level::text, w.source_system, w.source_note_en, w.source_note_te, w.as_of, w.captured_on,
         w.period_label, w.quality_flag, w.quality_note_en, w.verified_at,
         coalesce((
           select jsonb_agg(jsonb_build_object('report_id', o.id, 'value', o.value, 'target_value', o.target_value,
                                               'achieved_value', o.achieved_value, 'trust_level', o.trust_level,
                                               'source_system', o.source_system, 'as_of', o.as_of)
                            order by o.rn)
             from ranked o
            where o.rn > 1 and o.scope = w.scope and o.indicator_code = w.indicator_code
              and o.programme_code is not distinct from w.programme_code
              and o.sector_code is not distinct from w.sector_code), '[]'::jsonb)
    from ranked w
   where w.rn = 1
   order by w.scope, w.indicator_code, w.programme_code nulls first, w.sector_code nulls first;
$$;

comment on function portal.dashboard_values(text) is 'The figure each tile shows, per scope (district / state) x indicator x programme x sector, from the rows the caller may read (security invoker): a register value first (indicators with method register), else verified-or-better, then latest as_of, then higher trust, then source_system, then newest. The other live rows of the same key are returned as alternatives (sources that disagree are shown, not hidden). report_id is the drill-through target.';

create function portal.dashboard_indicators()
returns table (code text, category_code text, name_en text, name_te text, definition_en text, definition_te text,
               definition_note_en text, unit text, shape text, target_label_en text, target_label_te text,
               achieved_label_en text, achieved_label_te text, direction text, dimension text, method text, sort_order integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select i.code, i.category_code, i.name_en, i.name_te, i.definition_en, i.definition_te, i.definition_note_en, i.unit,
         i.shape, i.target_label_en, i.target_label_te, i.achieved_label_en, i.achieved_label_te, i.direction, i.dimension,
         i.method, i.sort_order
    from config.indicators i
   where i.deleted_at is null and i.record_status = 'active'
   order by i.category_code, i.sort_order, i.code;
$$;

comment on function portal.dashboard_indicators() is 'The live indicator registry (config.indicators; members only through RLS). Security invoker.';

create function portal.dashboard_programmes()
returns table (code text, category_code text, name_en text, name_te text, full_name_en text, name_confirmed boolean,
               name_note_en text, sort_order integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.code, p.category_code, p.name_en, p.name_te, p.full_name_en, p.name_confirmed, p.name_note_en, p.sort_order
    from proj.programmes p
   where p.deleted_at is null and p.record_status = 'active'
   order by p.category_code, p.sort_order, p.code;
$$;

comment on function portal.dashboard_programmes() is 'The live programme registry (proj.programmes; members only through RLS). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Aggregate figures: list / one row, record a reported figure, verify
-- ---------------------------------------------------------------------------------------------
create function portal.aggregate_reports(p_district_code text, p_scope text, p_id uuid)
returns table (scope text, id uuid, indicator_code text, programme_code text, sector_code text, value numeric,
               target_value numeric, achieved_value numeric, unit text, as_of date, captured_on date, period_label text,
               source_system text, source_note_en text, source_note_te text, quality_flag text, quality_note_en text,
               trust_level text, row_version integer, created_at timestamptz, created_by_name text, created_by_me boolean,
               verified_at timestamptz, verified_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select case when r.district_id is null then 'state' else 'district' end, r.id, r.indicator_code, p.code, r.sector_code,
         r.value, r.target_value, r.achieved_value, r.unit, r.as_of, r.captured_on, r.period_label, r.source_system,
         r.source_note_en, r.source_note_te, r.quality_flag, r.quality_note_en, r.trust_level::text, r.row_version,
         r.created_at,
         case when r.created_by = auth.uid() or authz.can_read_profile(r.created_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.created_by) end,
         r.created_by is not null and r.created_by = auth.uid(),
         r.verified_at,
         case when r.verified_by = auth.uid() or authz.can_read_profile(r.verified_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.verified_by) end
    from proj.aggregate_reports r
    join core.districts d on d.code = p_district_code and d.deleted_at is null
    left join proj.programmes p on p.id = r.programme_id
   where r.deleted_at is null
     and (r.district_id = d.id or r.district_id is null)
     and (p_id is not null
          or (coalesce(p_scope, 'district') = 'district' and r.district_id = d.id)
          or (p_scope = 'state' and r.district_id is null)
          or p_scope = 'all')
     and (p_id is null or r.id = p_id)
   order by (r.district_id is null), r.indicator_code, p.sort_order nulls first, r.sector_code nulls first, r.as_of desc,
            r.created_at desc;
$$;

comment on function portal.aggregate_reports(text, text, uuid) is 'Figures of a district (scope district, default), of the state (state) or both (all), or one row (id; district or state), the rows the caller may read (security invoker). Creator and verifier names only when the caller may read that profile or is that person; created_by_me drives the separation of duties in the screen.';

create function portal.aggregate_create(p_district_code text, p_indicator_code text, p_programme_code text,
                                        p_sector_code text, p_value numeric, p_target_value numeric,
                                        p_achieved_value numeric, p_as_of date, p_period_label text,
                                        p_source_note_en text, p_source_note_te text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district  uuid := proj.district_for(p_district_code);
  v_programme uuid;
  v_id        uuid;
  v_note      text := nullif(btrim(p_source_note_en), '');
begin
  if not authz.can('proj.aggregate.create', v_district, null) then
    raise exception using errcode = '42501', message = 'figures: recording a figure needs proj.aggregate.create';
  end if;
  if p_indicator_code is null or not exists (select 1 from config.indicators i where i.code = p_indicator_code and i.deleted_at is null) then
    raise exception using errcode = '22023', message = 'figures: not a known indicator';
  end if;
  if nullif(btrim(p_programme_code), '') is not null then
    select p.id into v_programme from proj.programmes p where p.code = btrim(p_programme_code) and p.deleted_at is null;
    if v_programme is null then
      raise exception using errcode = '22023', message = 'figures: not a known programme';
    end if;
  end if;
  if p_as_of is null then
    raise exception using errcode = '22023', message = 'figures: the as-of date is required';
  end if;
  if v_note is null then
    raise exception using errcode = '22023', message = 'figures: every figure needs its source (English)';
  end if;
  insert into proj.aggregate_reports (district_id, indicator_code, programme_id, sector_code, value, target_value,
                                      achieved_value, unit, as_of, period_label, captured_on, source_note_en,
                                      source_note_te, trust_level, source_system)
  values (v_district, p_indicator_code, v_programme, nullif(btrim(p_sector_code), ''), p_value, p_target_value,
          p_achieved_value, 'count', p_as_of, nullif(btrim(p_period_label), ''),
          (now() at time zone 'Asia/Kolkata')::date, v_note, nullif(btrim(p_source_note_te), ''), 'reported', 'portal')
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.aggregate_create(text, text, text, text, numeric, numeric, numeric, date, text, text, text) is 'Records a district-level reported figure (proj.aggregate.create; RLS and proj.tg_aggregate_guard check it again: shape, programme/sector, unit from the indicator, values, no future as-of date). The source note is required. Security invoker.';

create function portal.aggregate_verify(p_district_code text, p_id uuid, p_row_version integer)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_for(p_district_code);
  v_row      proj.aggregate_reports%rowtype;
begin
  select * into v_row from proj.aggregate_reports r
   where r.id = p_id and r.district_id = v_district and r.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'figures: figure not found in your scope';
  end if;
  if not authz.can('proj.aggregate.verify', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'figures: verifying needs proj.aggregate.verify';
  end if;
  if v_row.trust_level <> 'reported' then
    raise exception using errcode = '22023', message = 'figures: only a reported figure can be verified';
  end if;
  if v_row.created_by is not distinct from auth.uid() then
    raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you recorded';
  end if;
  update proj.aggregate_reports r set trust_level = 'verified'
   where r.id = p_id and r.row_version = coalesce(p_row_version, -1);
  if not found then
    raise exception using errcode = '40001', message = 'figures: the figure changed in the meantime';
  end if;
  return 'verified';
end;
$$;

comment on function portal.aggregate_verify(text, uuid, integer) is 'reported -> verified (proj.aggregate.verify; not the creator; row_version must match, else 40001). Permission first (42501), then the state (22023); the guard trigger enforces it again and stamps verified_by/at from the session. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  proj.district_for(text), proj.trust_rank(core.trust_level),
  portal.dashboard_home(text), portal.dashboard_page(text, text), portal.dashboard_values(text), portal.dashboard_indicators(),
  portal.dashboard_programmes(), portal.aggregate_reports(text, text, uuid),
  portal.aggregate_create(text, text, text, text, numeric, numeric, numeric, date, text, text, text),
  portal.aggregate_verify(text, uuid, integer)
  from public;
grant execute on function
  proj.district_for(text), proj.trust_rank(core.trust_level),
  portal.dashboard_home(text), portal.dashboard_page(text, text), portal.dashboard_values(text), portal.dashboard_indicators(),
  portal.dashboard_programmes(), portal.aggregate_reports(text, text, uuid),
  portal.aggregate_create(text, text, text, text, numeric, numeric, numeric, date, text, text, text),
  portal.aggregate_verify(text, uuid, integer)
  to authenticated, service_role;
