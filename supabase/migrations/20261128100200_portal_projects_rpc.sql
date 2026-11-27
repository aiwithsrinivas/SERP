-- Module: projects · Staff functions for the project spine and the women-entrepreneur pipeline (DATABASE_DESIGN §14.1.2).
-- Production calls them with supabase-js `.schema('portal').rpc(...)` under the user's session; the local stand-in calls
-- the same functions in PGlite with the same claims (ADR-22). The schema proj stays unexposed.
-- Every portal function is SECURITY INVOKER: RLS and the spine's guards decide every row and step. Inputs are validated
-- here as well as in the portal's Zod schemas; no SQL is built from input. Dates are IST.

create function proj.district_id(p_district_code text)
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
    raise exception using errcode = '42501', message = 'projects: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function proj.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

-- The mandal a place lies in (itself for a mandal; null for the district).
create function proj.mandal_of(p_district_id uuid, p_path extensions.ltree)
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
  select g.id from geo.geo_units g
   where g.district_id = p_district_id and g.level = 'mandal' and p_path operator(extensions.<@) g.path
   limit 1;
$$;

comment on function proj.mandal_of(uuid, extensions.ltree) is 'The LGD mandal whose path contains the given path (the mandal itself, or the mandal of a village); null for a district-level path. Security invoker (geo RLS).';

-- =============================================================================================
-- Reads
-- =============================================================================================
create function portal.proj_vocab()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'canonical', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name_en', c.name_en, 'name_te', c.name_te,
                                                               'description_en', c.description_en, 'reason_required', c.reason_required)
                                            order by c.sort_order)
                             from proj.canonical_statuses c where c.deleted_at is null and c.record_status = 'active'), '[]'::jsonb),
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'name_en', r.name_en, 'name_te', r.name_te,
                                                             'note_required', r.note_required) order by r.sort_order)
                           from proj.delay_reasons r where r.deleted_at is null and r.record_status = 'active'), '[]'::jsonb),
    'programmes', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'code', p.code, 'category_code', p.category_code,
                                                                'name_en', p.name_en, 'name_te', p.name_te) order by p.category_code, p.sort_order, p.code)
                              from proj.programmes p where p.deleted_at is null and p.record_status = 'active'), '[]'::jsonb));
$$;

comment on function portal.proj_vocab() is 'Canonical statuses, delay reasons and the programme registry (ids for the project and credit fund-line pickers) with their labels (platform configuration, members read). Security invoker.';

create function portal.proj_types(p_district_code text)
returns table (id uuid, code text, version integer, is_state boolean, name_en text, name_te text, description_en text,
               description_te text, category_code text, programme_id uuid, programme_code text, template jsonb,
               published_at timestamptz, enterprise_pipeline boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null)
  select t.id, t.code, t.version, t.district_id is null, t.name_en, t.name_te, t.description_en, t.description_te, t.category_code,
         t.programme_id, pr.code, t.template, t.published_at,
         exists (select 1 from jsonb_array_elements_text(coalesce(t.template #> '{unit,kinds}', '[]'::jsonb)) k where k = 'individual_enterprise')
    from proj.project_types t
    join d on t.district_id is null or t.district_id = d.id
    left join proj.programmes pr on pr.id = t.programme_id
   where t.status = 'published' and t.deleted_at is null
     and t.version = (select max(x.version) from proj.project_types x
                       where x.code = t.code and x.status = 'published' and x.deleted_at is null
                         and (x.district_id is null or x.district_id = d.id))
   order by t.name_en;
$$;

comment on function portal.proj_types(text) is 'Published project-type templates the district may use (state templates and its own), the latest published version per code, with the template and whether its units are individual enterprises (the pipeline view). Security invoker.';

create function portal.proj_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today),
  live as (
    select p.* from proj.projects p join d on p.district_id = d.id where p.deleted_at is null
  ),
  units as (
    select u.id, u.project_id, u.canonical_status,
           exists (select 1 from proj.stage_list(ty.template, 'unit') s where s.code = u.progress_stage_code and s.achieves) as achieved
      from proj.units u
      join live p on p.id = u.project_id
      join proj.project_types ty on ty.id = p.project_type_id
     where u.deleted_at is null
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'today', t.today,
    'projects', (select count(*) from live),
    'by_status', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name_en', c.name_en, 'name_te', c.name_te,
                                                               'n', (select count(*) from live l where l.canonical_status = c.code))
                                            order by c.sort_order)
                             from proj.canonical_statuses c where c.deleted_at is null), '[]'::jsonb),
    'by_programme', coalesce((select jsonb_agg(jsonb_build_object('programme_id', x.programme_id, 'code', x.code, 'name_en', x.name_en,
                                                                  'name_te', x.name_te, 'projects', x.projects, 'units', x.units,
                                                                  'achieved', x.achieved) order by x.name_en nulls last)
                                from (select l.programme_id, pr.code, pr.name_en, pr.name_te, count(distinct l.id) as projects,
                                             count(u.id) filter (where u.canonical_status <> 'cancelled') as units,
                                             count(u.id) filter (where u.achieved and u.canonical_status <> 'cancelled') as achieved
                                        from live l
                                        left join proj.programmes pr on pr.id = l.programme_id
                                        left join units u on u.project_id = l.id
                                       group by l.programme_id, pr.code, pr.name_en, pr.name_te) x), '[]'::jsonb),
    'units', (select jsonb_build_object('total', count(*) filter (where canonical_status <> 'cancelled'),
                                        'achieved', count(*) filter (where achieved and canonical_status <> 'cancelled')) from units),
    'pending_reviews', (select count(*) from proj.events e
                         where e.district_id = d.id and e.review_state = 'pending' and e.created_by is distinct from auth.uid()
                           and authz.can('proj.event.review', e.district_id, e.geo_path)),
    'pending_mine', (select count(*) from proj.events e
                      where e.district_id = d.id and e.review_state = 'pending' and e.created_by = auth.uid()),
    'delayed_milestones', (select count(*) from proj.milestones m
                            where m.district_id = d.id and m.deleted_at is null and m.planned_on is not null
                              and ((m.actual_on is null and m.planned_on < t.today) or m.actual_on > m.planned_on)),
    'can', jsonb_build_object(
        'create_district', authz.can('proj.project.create', d.id, null),
        'update_district', authz.can('proj.project.update', d.id, null),
        'review_district', authz.can('proj.event.review', d.id, null))
  )
    from d, t;
$$;

comment on function portal.proj_overview(text) is 'Projects overview of a district (security invoker; rows the caller can see): projects by canonical status and by programme with units and units achieved (cancelled left out), pending events the caller may review (never their own), their own pending events, delayed milestones and district-wide can flags. null = district not visible.';

create function portal.proj_projects(p_district_code text, p_id uuid)
returns table (id uuid, code text, name_en text, name_te text, description text, source_reference text, sanctioned_on date,
               start_date date, sanctioned_amount numeric, details jsonb, project_type_id uuid, type_code text, type_version integer,
               type_name_en text, type_name_te text, template jsonb, programme_id uuid, programme_code text, programme_name_en text,
               programme_name_te text, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text, mandal_id uuid,
               mandal_name_en text, mandal_name_te text, stage_code text, canonical_status text, progress_stage_code text,
               stage_changed_at timestamptz, last_event_at timestamptz, units_total bigint, units_achieved bigint,
               pending_events bigint, milestones_total bigint, milestones_reached bigint, milestones_late bigint,
               next_milestone_name_en text, next_milestone_name_te text, next_milestone_on date, owner_name text,
               trust_level text, row_version integer, created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select p.id, p.code, p.name_en, p.name_te, p.description, p.source_reference, p.sanctioned_on, p.start_date, p.sanctioned_amount,
         p.details, p.project_type_id, ty.code, ty.version, ty.name_en, ty.name_te, ty.template, p.programme_id, pr.code, pr.name_en,
         pr.name_te, p.geo_unit_id, g.level, g.name_en, g.name_te, m.id, m.name_en, m.name_te, p.stage_code, p.canonical_status,
         p.progress_stage_code, p.stage_changed_at, p.last_event_at,
         (select count(*) from proj.units u where u.project_id = p.id and u.deleted_at is null and u.canonical_status <> 'cancelled'),
         (select count(*) from proj.units u where u.project_id = p.id and u.deleted_at is null and u.canonical_status <> 'cancelled'
             and exists (select 1 from proj.stage_list(ty.template, 'unit') s where s.code = u.progress_stage_code and s.achieves)),
         (select count(*) from proj.events e where e.project_id = p.id and e.review_state = 'pending'),
         (select count(*) from proj.milestones ms where ms.project_id = p.id and ms.unit_id is null and ms.deleted_at is null),
         (select count(*) from proj.milestones ms where ms.project_id = p.id and ms.unit_id is null and ms.deleted_at is null and ms.actual_on is not null),
         (select count(*) from proj.milestones ms where ms.project_id = p.id and ms.unit_id is null and ms.deleted_at is null
             and ms.planned_on is not null and ((ms.actual_on is null and ms.planned_on < t.today) or ms.actual_on > ms.planned_on)),
         nm.name_en, nm.name_te, nm.planned_on,
         (select pf.full_name from proj.assignments a join iam.profiles pf on pf.id = a.assignee_user_id
           where a.project_id = p.id and a.role = 'owner' and a.leg_id is null and a.unit_id is null and a.deleted_at is null
             and a.valid_from <= t.today and (a.valid_to is null or a.valid_to > t.today) limit 1),
         p.trust_level::text, p.row_version, p.created_at, p.updated_at, ub.full_name
    from proj.projects p
    join core.districts d on d.id = p.district_id
    join proj.project_types ty on ty.id = p.project_type_id
    cross join t
    left join proj.programmes pr on pr.id = p.programme_id
    left join geo.geo_units g on g.id = p.geo_unit_id
    left join geo.geo_units m on m.district_id = p.district_id and m.level = 'mandal' and p.geo_path operator(extensions.<@) m.path
    left join iam.profiles ub on ub.id = p.updated_by
    left join lateral (select ms.name_en, ms.name_te, ms.planned_on from proj.milestones ms
                        where ms.project_id = p.id and ms.unit_id is null and ms.deleted_at is null and ms.actual_on is null
                        order by ms.seq limit 1) nm on true
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
     and (p_id is null or p.id = p_id)
   order by p.created_at desc;
$$;

comment on function portal.proj_projects(text, uuid) is 'Projects of a district the caller can see (id null = all, newest first; else one): type and pinned template, programme, place and mandal, stage, units and units achieved (cancelled left out), pending events, project milestones reached / late and the next one, current owner, trust. Security invoker.';

create function portal.proj_legs(p_district_code text, p_project_id uuid)
returns table (id uuid, seq smallint, key text, name_en text, name_te text, category_code text, is_lead boolean, status text, owner_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.id, l.seq, l.key, l.name_en, l.name_te, l.category_code, l.is_lead, l.status,
         (select pf.full_name from proj.assignments a join iam.profiles pf on pf.id = a.assignee_user_id
           where a.leg_id = l.id and a.role = 'owner' and a.unit_id is null and a.deleted_at is null
             and a.valid_from <= (now() at time zone 'Asia/Kolkata')::date
             and (a.valid_to is null or a.valid_to > (now() at time zone 'Asia/Kolkata')::date) limit 1)
    from proj.legs l
    join core.districts d on d.id = l.district_id
   where d.code = p_district_code and l.project_id = p_project_id and l.deleted_at is null
   order by l.seq;
$$;

comment on function portal.proj_legs(text, uuid) is 'Legs of one project in order, with lead flag, status and the current leg owner. Security invoker.';

create function portal.proj_milestones(p_district_code text, p_project_id uuid, p_unit_id uuid)
returns table (id uuid, unit_id uuid, leg_id uuid, leg_name_en text, leg_name_te text, code text, name_en text, name_te text,
               stage_code text, seq smallint, planned_on date, actual_on date, state text, days_late integer,
               delay_reason_code text, delay_reason_name_en text, delay_reason_name_te text, delay_note text,
               reached_event_id uuid, row_version integer)
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select m.id, m.unit_id, m.leg_id, l.name_en, l.name_te, m.code, m.name_en, m.name_te, m.stage_code, m.seq, m.planned_on, m.actual_on,
         case when m.actual_on is not null and m.planned_on is not null and m.actual_on > m.planned_on then 'reached_late'
              when m.actual_on is not null then 'reached'
              when m.planned_on is null then 'no_plan'
              when m.planned_on < t.today then 'overdue'
              else 'upcoming' end,
         case when m.planned_on is null then null
              when m.actual_on is not null then greatest(m.actual_on - m.planned_on, 0)
              else greatest(t.today - m.planned_on, 0) end,
         m.delay_reason_code, r.name_en, r.name_te, m.delay_note, m.reached_event_id, m.row_version
    from proj.milestones m
    join core.districts d on d.id = m.district_id
    cross join t
    left join proj.legs l on l.id = m.leg_id
    left join proj.delay_reasons r on r.code = m.delay_reason_code
   where d.code = p_district_code and m.project_id = p_project_id and m.deleted_at is null
     and m.unit_id is not distinct from p_unit_id
   order by m.seq;
$$;

comment on function portal.proj_milestones(text, uuid, uuid) is 'Milestones of a project (unit id null) or of one unit: planned vs actual, state (reached, reached_late, overdue, upcoming, no_plan), days late and the delay reason. Security invoker.';

create function portal.proj_events(p_district_code text, p_project_id uuid, p_unit_id uuid)
returns table (id uuid, unit_id uuid, unit_code text, leg_id uuid, leg_name_en text, leg_name_te text, to_leg_id uuid,
               to_leg_name_en text, to_leg_name_te text, kind text, from_stage text, to_stage text, from_canonical text,
               to_canonical text, reason_code text, reason_name_en text, reason_name_te text, note text, quantities jsonb,
               occurred_at timestamptz, recorded_at timestamptz, source text, review_state text, author_name text,
               created_by_me boolean, reviewed_by_name text, reviewed_at timestamptz, review_note text)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.id, e.unit_id, u.code, e.leg_id, l.name_en, l.name_te, e.to_leg_id, tl.name_en, tl.name_te, e.kind, e.from_stage, e.to_stage,
         e.from_canonical, e.to_canonical, e.reason_code, r.name_en, r.name_te, e.note, e.quantities, e.occurred_at, e.recorded_at,
         e.source, e.review_state,
         case when e.created_by = auth.uid() or authz.can_read_profile(e.created_by) then ap.full_name end,
         e.created_by is not distinct from auth.uid(),
         case when e.reviewed_by = auth.uid() or authz.can_read_profile(e.reviewed_by) then rp.full_name end,
         e.reviewed_at, e.review_note
    from proj.events e
    join core.districts d on d.id = e.district_id
    left join proj.units u on u.id = e.unit_id
    left join proj.legs l on l.id = e.leg_id
    left join proj.legs tl on tl.id = e.to_leg_id
    left join proj.delay_reasons r on r.code = e.reason_code
    left join iam.profiles ap on ap.id = e.created_by
    left join iam.profiles rp on rp.id = e.reviewed_by
   where d.code = p_district_code and e.project_id = p_project_id
     and (p_unit_id is null or e.unit_id = p_unit_id)
   order by e.occurred_at desc, e.recorded_at desc
   limit 500;
$$;

comment on function portal.proj_events(text, uuid, uuid) is 'Timeline of a project (unit id null: the project and the units the caller can see) or of one unit, newest first: kind, stages, reason, note, figures, review state, author and reviewer names when the caller may read the profile. Latest 500. Security invoker.';

create function portal.proj_assignments(p_district_code text, p_project_id uuid)
returns table (id uuid, leg_id uuid, leg_name_en text, leg_name_te text, unit_id uuid, unit_code text, assignee_user_id uuid,
               assignee_name text, role text, valid_from date, valid_to date, is_current boolean, note text, row_version integer)
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select a.id, a.leg_id, l.name_en, l.name_te, a.unit_id, u.code, a.assignee_user_id,
         case when a.assignee_user_id = auth.uid() or authz.can_read_profile(a.assignee_user_id) then pf.full_name end,
         a.role, a.valid_from, a.valid_to, a.valid_from <= t.today and (a.valid_to is null or a.valid_to > t.today), a.note, a.row_version
    from proj.assignments a
    join core.districts d on d.id = a.district_id
    cross join t
    left join proj.legs l on l.id = a.leg_id
    left join proj.units u on u.id = a.unit_id
    left join iam.profiles pf on pf.id = a.assignee_user_id
   where d.code = p_district_code and a.project_id = p_project_id and a.deleted_at is null
   order by (a.valid_from <= t.today and (a.valid_to is null or a.valid_to > t.today)) desc,
            array_position(array['owner', 'reviewer', 'updater', 'watcher'], a.role), a.valid_from desc;
$$;

comment on function portal.proj_assignments(text, uuid) is 'Assignments of a project (owner, updater, reviewer, watcher; current first) with the person''s name when the caller may read the profile. Security invoker.';

create function portal.proj_links(p_district_code text, p_project_id uuid, p_unit_id uuid)
returns table (id uuid, unit_id uuid, object_type text, object_id uuid, object_name_en text, object_name_te text, object_code text,
               object_kind text, role text, members_covered integer, valid_from date, valid_to date, is_current boolean, note text)
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select k.id, k.unit_id, k.object_type,
         coalesce(k.object_geo_unit_id, k.institution_id, k.ifc_cluster_id, k.chc_centre_id, k.programme_id),
         coalesce(g.name_en, i.name_en, c.name_en, h.name_en, pr.name_en),
         coalesce(g.name_te, i.name_te, c.name_te, h.name_te, pr.name_te),
         coalesce(g.lgd_code, i.official_code, c.cluster_code, pr.code),
         coalesce(g.level, i.type_code),
         k.role, k.members_covered, k.valid_from, k.valid_to, k.valid_to is null or k.valid_to > t.today, k.note
    from proj.links k
    join core.districts d on d.id = k.district_id
    cross join t
    left join geo.geo_units g on g.id = k.object_geo_unit_id
    left join inst.institutions i on i.id = k.institution_id and i.deleted_at is null
    left join ifc.clusters c on c.id = k.ifc_cluster_id and c.deleted_at is null
    left join chc.centres h on h.id = k.chc_centre_id and h.deleted_at is null
    left join proj.programmes pr on pr.id = k.programme_id
   where d.code = p_district_code and k.project_id = p_project_id and k.deleted_at is null
     and k.unit_id is not distinct from p_unit_id
   order by (k.valid_to is null or k.valid_to > t.today) desc, k.object_type, k.role, k.valid_from desc;
$$;

comment on function portal.proj_links(text, uuid, uuid) is 'Typed links of a project (unit id null) or one unit: object (place, institution, IFC cluster, CHC centre, programme) with its name and code when the caller can read it (RLS of that register), role, members covered, dates and whether current. Security invoker.';

create function portal.proj_units(p_district_code text, p_project_id uuid, p_id uuid, p_type_code text)
returns table (id uuid, project_id uuid, project_code text, project_name_en text, project_name_te text, type_code text, leg_id uuid,
               code text, unit_kind text, label text, sector_code text, sector_name_en text, sector_name_te text, sector_group text,
               activity_en text, activity_te text, is_new_enterprise boolean, investment_amount numeric, credit_amount numeric,
               credit_programme_id uuid, credit_programme_code text, credit_programme_name_en text, credit_programme_name_te text,
               start_date date, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text, mandal_id uuid,
               mandal_name_en text, mandal_name_te text, stage_code text, stage_name_en text, stage_name_te text,
               canonical_status text, progress_stage_code text, achieved boolean, stage_changed_at timestamptz,
               last_event_at timestamptz, shg_link_id uuid, shg_id uuid, shg_name_en text, shg_name_te text, shg_code text,
               pending_events bigint, milestones_late bigint, trust_level text, row_version integer, created_at timestamptz,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with t as (select (now() at time zone 'Asia/Kolkata')::date as today)
  select u.id, u.project_id, p.code, p.name_en, p.name_te, ty.code, u.leg_id, u.code, u.unit_kind, u.label, u.sector_code,
         sec ->> 'name_en', sec ->> 'name_te', sec ->> 'group', u.activity_en, u.activity_te, u.is_new_enterprise, u.investment_amount,
         u.credit_amount, u.credit_programme_id, cp.code, cp.name_en, cp.name_te, u.start_date, u.geo_unit_id, g.level, g.name_en,
         g.name_te, m.id, m.name_en, m.name_te, u.stage_code, st.name_en, st.name_te, u.canonical_status, u.progress_stage_code,
         coalesce(ach.achieves, false), u.stage_changed_at, u.last_event_at, shg.link_id, shg.inst_id, shg.name_en, shg.name_te,
         shg.official_code,
         (select count(*) from proj.events e where e.unit_id = u.id and e.review_state = 'pending'),
         (select count(*) from proj.milestones ms where ms.unit_id = u.id and ms.deleted_at is null and ms.planned_on is not null
             and ((ms.actual_on is null and ms.planned_on < t.today) or ms.actual_on > ms.planned_on)),
         u.trust_level::text, u.row_version, u.created_at, u.updated_at, ub.full_name
    from proj.units u
    join core.districts d on d.id = u.district_id
    join proj.projects p on p.id = u.project_id and p.deleted_at is null
    join proj.project_types ty on ty.id = p.project_type_id
    cross join t
    left join lateral (select s from jsonb_array_elements(coalesce(ty.template #> '{unit,sectors}', '[]'::jsonb)) s
                        where s ->> 'code' = u.sector_code limit 1) sx(sec) on true
    left join lateral (select s.name_en, s.name_te from proj.stage_list(ty.template, 'unit') s where s.code = u.stage_code) st on true
    left join lateral (select s.achieves from proj.stage_list(ty.template, 'unit') s where s.code = u.progress_stage_code) ach on true
    left join proj.programmes cp on cp.id = u.credit_programme_id
    left join geo.geo_units g on g.id = u.geo_unit_id
    left join geo.geo_units m on m.district_id = u.district_id and m.level = 'mandal' and u.geo_path operator(extensions.<@) m.path
    left join iam.profiles ub on ub.id = u.updated_by
    left join lateral (select k.id as link_id, k.institution_id as inst_id, i.name_en, i.name_te, i.official_code
                         from proj.links k left join inst.institutions i on i.id = k.institution_id and i.deleted_at is null
                        where k.unit_id = u.id and k.role = 'enterprise_shg' and k.deleted_at is null
                          and (k.valid_to is null or k.valid_to > t.today)
                        order by k.valid_from desc limit 1) shg on true
   where d.code = p_district_code and d.deleted_at is null and u.deleted_at is null
     and (p_project_id is null or u.project_id = p_project_id)
     and (p_id is null or u.id = p_id)
     and (p_type_code is null or ty.code = p_type_code)
   order by u.created_at desc;
$$;

comment on function portal.proj_units(text, uuid, uuid, text) is 'Units the caller can see (RLS: proj.unit.read over the unit''s place): of one project, one unit, or every unit of the projects of a template code (the pipeline list). Stage names, sector (name and farm / non-farm group) from the pinned template, place and mandal, credit fund line, the current SHG link of an individual enterprise (name and code when readable), pending events and late milestones. No personal data exists. Security invoker.';

create function portal.proj_review_queue(p_district_code text)
returns table (id uuid, project_id uuid, project_code text, project_name_en text, project_name_te text, unit_id uuid, unit_code text,
               kind text, from_stage text, to_stage text, from_name_en text, from_name_te text, to_name_en text, to_name_te text,
               reason_code text, reason_name_en text, reason_name_te text, note text, quantities jsonb, occurred_at timestamptz,
               recorded_at timestamptz, leg_name_en text, to_leg_name_en text, author_name text, place_name_en text, place_name_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.id, e.project_id, p.code, p.name_en, p.name_te, e.unit_id, u.code, e.kind, e.from_stage, e.to_stage,
         fs.name_en, fs.name_te, ts.name_en, ts.name_te, e.reason_code, r.name_en, r.name_te, e.note, e.quantities, e.occurred_at,
         e.recorded_at, l.name_en, tl.name_en,
         case when authz.can_read_profile(e.created_by) then ap.full_name end, g.name_en, g.name_te
    from proj.events e
    join core.districts d on d.id = e.district_id
    join proj.projects p on p.id = e.project_id
    join proj.project_types ty on ty.id = p.project_type_id
    left join proj.units u on u.id = e.unit_id
    left join lateral (select s.name_en, s.name_te from proj.stage_list(ty.template, case when e.unit_id is null then 'project' else 'unit' end) s
                        where s.code = e.from_stage) fs on true
    left join lateral (select s.name_en, s.name_te from proj.stage_list(ty.template, case when e.unit_id is null then 'project' else 'unit' end) s
                        where s.code = e.to_stage) ts on true
    left join proj.delay_reasons r on r.code = e.reason_code
    left join proj.legs l on l.id = e.leg_id
    left join proj.legs tl on tl.id = e.to_leg_id
    left join iam.profiles ap on ap.id = e.created_by
    left join geo.geo_units g on g.id = e.geo_unit_id
   where d.code = p_district_code and e.review_state = 'pending'
     and e.created_by is distinct from auth.uid()
     and authz.can('proj.event.review', e.district_id, e.geo_path)
   order by e.recorded_at;
$$;

comment on function portal.proj_review_queue(text) is 'Pending events of the district the caller may review: proj.event.review over the event''s place and not their own (separation of duties), oldest first, with project, unit, stage names, reason, note, figures and the author''s name when readable. Security invoker.';

create function portal.proj_pipeline(p_district_code text, p_type_code text, p_mandal_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  ty as (
    select t.* from proj.project_types t join d on t.district_id is null or t.district_id = d.id
     where t.code = p_type_code and t.status = 'published' and t.deleted_at is null
     order by t.version desc limit 1
  ),
  mandal as (select g.path from geo.geo_units g join d on g.district_id = d.id where g.id = p_mandal_id and g.level = 'mandal'),
  units as (
    select u.id, u.stage_code, u.canonical_status, u.sector_code, u.is_new_enterprise, u.geo_path, u.district_id,
           proj.stage_seq(pt.template, 'unit', u.progress_stage_code) as pseq,
           exists (select 1 from proj.stage_list(pt.template, 'unit') s where s.code = u.progress_stage_code and s.achieves) as achieved,
           (select s ->> 'group' from jsonb_array_elements(coalesce(pt.template #> '{unit,sectors}', '[]'::jsonb)) s
             where s ->> 'code' = u.sector_code limit 1) as sector_group
      from proj.units u
      join d on u.district_id = d.id
      join proj.projects p on p.id = u.project_id and p.deleted_at is null
      join proj.project_types pt on pt.id = p.project_type_id and pt.code = p_type_code
     where u.deleted_at is null
       and (p_mandal_id is null or u.geo_path operator(extensions.<@) (select m.path from mandal m))
  ),
  live as (select * from units where canonical_status <> 'cancelled')
  select case when not exists (select 1 from ty) then null else jsonb_build_object(
    'type', (select jsonb_build_object('id', ty.id, 'code', ty.code, 'version', ty.version, 'name_en', ty.name_en, 'name_te', ty.name_te,
                                       'description_en', ty.description_en, 'sources_en', ty.template ->> 'sources_en',
                                       'sectors', coalesce(ty.template #> '{unit,sectors}', '[]'::jsonb)) from ty),
    'stages', coalesce((select jsonb_agg(jsonb_build_object('code', s.code, 'name_en', s.name_en, 'name_te', s.name_te,
                                                            'canonical', s.canonical, 'exception', s.is_exception, 'achieves', s.achieves,
                                                            'description_en', (select x ->> 'description_en' from jsonb_array_elements(ty.template -> 'unit_stages') x where x ->> 'code' = s.code limit 1),
                                                            'at', (select count(*) from units u where u.stage_code = s.code),
                                                            'reached', case when s.is_exception then null
                                                                            else (select count(*) from live u where u.pseq >= s.seq) end)
                                         order by s.ord)
                          from ty cross join lateral proj.stage_list(ty.template, 'unit') s), '[]'::jsonb),
    'totals', (select jsonb_build_object('units', count(*), 'achieved', count(*) filter (where achieved),
                                         'farm', count(*) filter (where sector_group = 'farm'),
                                         'non_farm', count(*) filter (where sector_group = 'non_farm'),
                                         'new', count(*) filter (where is_new_enterprise), 'existing', count(*) filter (where is_new_enterprise = false),
                                         'farm_achieved', count(*) filter (where sector_group = 'farm' and achieved),
                                         'non_farm_achieved', count(*) filter (where sector_group = 'non_farm' and achieved)) from live),
    'cancelled', (select count(*) from units where canonical_status = 'cancelled'),
    'by_sector', coalesce((select jsonb_agg(jsonb_build_object('code', x.sector_code, 'n', x.n, 'achieved', x.a) order by x.n desc, x.sector_code)
                             from (select sector_code, count(*) as n, count(*) filter (where achieved) as a from live group by sector_code) x), '[]'::jsonb),
    'by_mandal', coalesce((select jsonb_agg(jsonb_build_object('mandal_id', x.id, 'name_en', x.name_en, 'name_te', x.name_te, 'n', x.n, 'achieved', x.a)
                                            order by x.name_en)
                             from (select g.id, g.name_en, g.name_te, count(u.id) as n, count(u.id) filter (where u.achieved) as a
                                     from live u
                                     join geo.geo_units g on g.district_id = u.district_id and g.level = 'mandal' and u.geo_path operator(extensions.<@) g.path
                                    group by g.id, g.name_en, g.name_te) x), '[]'::jsonb),
    'projects', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'code', p.code, 'name_en', p.name_en, 'name_te', p.name_te,
                                                              'geo_unit_id', p.geo_unit_id) order by p.created_at)
                            from proj.projects p join d on p.district_id = d.id join proj.project_types pt on pt.id = p.project_type_id
                           where pt.code = p_type_code and p.deleted_at is null and p.canonical_status not in ('closed', 'cancelled')), '[]'::jsonb)
  ) end;
$$;

comment on function portal.proj_pipeline(text, text, uuid) is 'Pipeline view of one template code in a district (optionally one mandal): the unit stages of the latest published version with units currently AT each stage and units that REACHED it (cumulative, as SERP counts; cancelled units left out and counted separately), totals with farm / non-farm (sector group) and new / existing splits, by sector, by mandal, and the open projects of the type (for adding units). Rows the caller can see (RLS). null = no such published type. Security invoker.';

-- =============================================================================================
-- Writes
-- =============================================================================================
create function portal.proj_save_project(
  p_district_code text, p_id uuid, p_row_version integer, p_project_type_id uuid, p_programme_id uuid, p_name_en text,
  p_name_te text, p_geo_unit_id uuid, p_description text, p_source_reference text, p_sanctioned_on date, p_start_date date,
  p_sanctioned_amount numeric, p_details jsonb, p_owner_user_id uuid)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_old      record;
  v_id       uuid;
begin
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'projects: the English project name is required';
  end if;
  if p_start_date is null then
    raise exception using errcode = '22023', message = 'projects: the start date is required';
  end if;
  if p_geo_unit_id is null or not exists (
       select 1 from geo.geo_units g where g.id = p_geo_unit_id and g.district_id = v_district and g.level in ('district', 'mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'projects: the place must be the district, or a current mandal or village of it in your scope';
  end if;
  if p_details is not null and jsonb_typeof(p_details) <> 'object' then
    raise exception using errcode = '22023', message = 'projects: details must be an object';
  end if;

  if p_id is null then
    if p_project_type_id is null then
      raise exception using errcode = '22023', message = 'projects: pick a project type';
    end if;
    insert into proj.projects as p (district_id, geo_unit_id, project_type_id, programme_id, name_en, name_te, description, source_reference,
                                    sanctioned_on, start_date, sanctioned_amount, details)
    values (v_district, p_geo_unit_id, p_project_type_id, p_programme_id, btrim(p_name_en), nullif(btrim(p_name_te), ''),
            nullif(btrim(p_description), ''), nullif(btrim(p_source_reference), ''), p_sanctioned_on, p_start_date, p_sanctioned_amount,
            coalesce(p_details, '{}'::jsonb))
    returning p.id into v_id;
    if p_owner_user_id is not null then
      insert into proj.assignments (project_id, district_id, assignee_user_id, role) values (v_id, v_district, p_owner_user_id, 'owner');
    end if;
    return query select v_id;
    return;
  end if;

  select p.row_version, p.district_id into v_old from proj.projects p where p.id = p_id and p.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'projects: project not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'projects: someone else changed this project; reload it';
  end if;
  return query
    update proj.projects as p
       set name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), programme_id = p_programme_id, geo_unit_id = p_geo_unit_id,
           description = nullif(btrim(p_description), ''), source_reference = nullif(btrim(p_source_reference), ''),
           sanctioned_on = p_sanctioned_on, start_date = p_start_date, sanctioned_amount = p_sanctioned_amount,
           details = coalesce(p_details, '{}'::jsonb)
     where p.id = p_id
    returning p.id;
  if not found then
    raise exception using errcode = '42501', message = 'projects: you cannot change this project';
  end if;
end;
$$;

comment on function portal.proj_save_project(text, uuid, integer, uuid, uuid, text, text, uuid, text, text, date, date, numeric, jsonb, uuid) is 'Creates (id null) a project from a published template (legs and milestones follow from it; an optional owner assignment is added) or changes the editable fields (the type is fixed). The place must be the district or a current mandal / village the caller reaches; row_version mismatch = 40001. Stages move only through events. Security invoker.';

create function portal.proj_save_unit(
  p_district_code text, p_id uuid, p_row_version integer, p_project_id uuid, p_unit_kind text, p_label text, p_geo_unit_id uuid,
  p_sector_code text, p_activity_en text, p_activity_te text, p_is_new_enterprise boolean, p_investment_amount numeric,
  p_credit_amount numeric, p_credit_programme_id uuid, p_start_date date, p_shg_institution_id uuid)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_old      record;
  v_id       uuid;
  v_link     record;
begin
  if not exists (select 1 from proj.projects p where p.id = p_project_id and p.district_id = v_district and p.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'projects: project not found in your scope';
  end if;
  if p_geo_unit_id is null or not exists (
       select 1 from geo.geo_units g where g.id = p_geo_unit_id and g.district_id = v_district and g.level in ('mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'units: the place must be a current mandal or village of this district in your scope';
  end if;

  if p_id is null then
    if p_unit_kind is null then
      raise exception using errcode = '22023', message = 'units: the kind of unit is required';
    end if;
    if p_unit_kind = 'individual_enterprise' and p_shg_institution_id is null then
      raise exception using errcode = '22023', message = 'units: an individual enterprise needs its SHG';
    end if;
    insert into proj.units as u (project_id, district_id, geo_unit_id, unit_kind, label, sector_code, activity_en, activity_te,
                                 is_new_enterprise, investment_amount, credit_amount, credit_programme_id, start_date)
    values (p_project_id, v_district, p_geo_unit_id, p_unit_kind, nullif(btrim(p_label), ''), nullif(btrim(p_sector_code), ''),
            nullif(btrim(p_activity_en), ''), nullif(btrim(p_activity_te), ''), p_is_new_enterprise, p_investment_amount, p_credit_amount,
            p_credit_programme_id, coalesce(p_start_date, v_today))
    returning u.id into v_id;
    if p_shg_institution_id is not null then
      insert into proj.links (project_id, unit_id, district_id, object_type, institution_id, role)
      values (p_project_id, v_id, v_district, 'institution', p_shg_institution_id,
              case when p_unit_kind = 'individual_enterprise' then 'enterprise_shg' else 'beneficiary' end);
    end if;
    return query select v_id;
    return;
  end if;

  select u.row_version, u.district_id, u.project_id, u.unit_kind into v_old from proj.units u where u.id = p_id and u.deleted_at is null;
  if not found or v_old.district_id <> v_district or v_old.project_id <> p_project_id then
    raise exception using errcode = 'P0002', message = 'units: unit not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'units: someone else changed this unit; reload it';
  end if;
  update proj.units as u
     set label = nullif(btrim(p_label), ''), geo_unit_id = p_geo_unit_id, sector_code = nullif(btrim(p_sector_code), ''),
         activity_en = nullif(btrim(p_activity_en), ''), activity_te = nullif(btrim(p_activity_te), ''),
         is_new_enterprise = p_is_new_enterprise, investment_amount = p_investment_amount, credit_amount = p_credit_amount,
         credit_programme_id = p_credit_programme_id, start_date = coalesce(p_start_date, u.start_date)
   where u.id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'units: you cannot change this unit';
  end if;
  -- The SHG of an individual enterprise: a changed SHG ends the current link and adds the new one (history kept).
  if v_old.unit_kind = 'individual_enterprise' and p_shg_institution_id is not null then
    select k.id, k.institution_id, k.valid_from into v_link from proj.links k
     where k.unit_id = p_id and k.role = 'enterprise_shg' and k.deleted_at is null and (k.valid_to is null or k.valid_to > v_today)
     order by k.valid_from desc limit 1;
    if v_link.id is null or v_link.institution_id <> p_shg_institution_id then
      if v_link.id is not null then
        update proj.links set valid_to = greatest(v_today, v_link.valid_from) where id = v_link.id;
      end if;
      insert into proj.links (project_id, unit_id, district_id, object_type, institution_id, role)
      values (p_project_id, p_id, v_district, 'institution', p_shg_institution_id, 'enterprise_shg');
    end if;
  end if;
  return query select p_id;
end;
$$;

comment on function portal.proj_save_unit(text, uuid, integer, uuid, text, text, uuid, text, text, text, boolean, numeric, numeric, uuid, date, uuid) is 'Adds (id null) or changes a unit of a project. The place must be a current mandal or village the caller reaches, inside the project''s place (guard). An individual enterprise needs its SHG (link role enterprise_shg, checked by proj.tg_link_guard: same district, readable, an SHG type with proj_enterprise_shg); a changed SHG ends the current link. Other kinds may name a beneficiary institution. row_version mismatch = 40001. Security invoker.';

create function portal.proj_record_event(
  p_district_code text, p_project_id uuid, p_unit_id uuid, p_leg_id uuid, p_kind text, p_to_stage text, p_occurred_on date,
  p_note text, p_reason_code text, p_quantities jsonb, p_to_leg_id uuid, p_client_uuid uuid)
returns table (event_id uuid, review_state text, duplicate boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_at       timestamptz;
  v_prev     record;
  v_id       uuid;
  v_state    text;
begin
  if p_client_uuid is not null then
    select e.id, e.review_state, e.created_by into v_prev from proj.events e where e.client_uuid = p_client_uuid;
    if found then
      if v_prev.created_by is distinct from auth.uid() then
        raise exception using errcode = '23505', message = 'events: this update was already recorded';
      end if;
      return query select v_prev.id, v_prev.review_state, true;
      return;
    end if;
  end if;
  if not exists (select 1 from proj.projects p where p.id = p_project_id and p.district_id = v_district and p.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'projects: project not found in your scope';
  end if;
  if p_unit_id is not null and not exists (select 1 from proj.units u where u.id = p_unit_id and u.project_id = p_project_id and u.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'units: unit not found in your scope';
  end if;
  if p_kind is null or p_kind not in ('status_change', 'progress_update', 'issue', 'handover') then
    raise exception using errcode = '22023', message = 'events: unknown kind of update';
  end if;
  if p_occurred_on > v_today then
    raise exception using errcode = '22023', message = 'events: the date cannot be in the future';
  end if;
  v_at := case when p_occurred_on is null or p_occurred_on = v_today then now()
               else (p_occurred_on::timestamp + time '12:00') at time zone 'Asia/Kolkata' end;

  insert into proj.events as e (project_id, unit_id, leg_id, to_leg_id, district_id, kind, to_stage, reason_code, note, quantities, occurred_at,
                                client_uuid)
  values (p_project_id, p_unit_id, p_leg_id, p_to_leg_id, v_district, p_kind, nullif(btrim(p_to_stage), ''), nullif(btrim(p_reason_code), ''),
          nullif(btrim(p_note), ''), coalesce(p_quantities, '{}'::jsonb), v_at, p_client_uuid)
  returning e.id, e.review_state into v_id, v_state;
  return query select v_id, v_state, false;
end;
$$;

comment on function portal.proj_record_event(text, uuid, uuid, uuid, text, text, date, text, text, jsonb, uuid, uuid) is 'Records a tracking event (status_change | progress_update | issue | handover) for a project or one of its units; the guard checks permission, the stage order, reasons and delay reasons and decides the review state (auto_accepted with proj.event.review, else pending). A date other than today is stored as noon IST. Idempotent on client_uuid: a retry by the same author returns the first event (duplicate = true). Security invoker.';

create function portal.proj_review_event(p_district_code text, p_id uuid, p_decision text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_state    text;
begin
  if p_decision is null or p_decision not in ('accept', 'return') then
    raise exception using errcode = '22023', message = 'events: the decision is accept or return';
  end if;
  if not exists (select 1 from proj.events e where e.id = p_id and e.district_id = v_district) then
    raise exception using errcode = 'P0002', message = 'events: update not found in your scope';
  end if;
  update proj.events as e
     set review_state = case when p_decision = 'accept' then 'accepted' else 'returned' end,
         review_note = nullif(btrim(p_note), '')
   where e.id = p_id
  returning e.review_state into v_state;
  if v_state is null then
    raise exception using errcode = '42501', message = 'events: reviewing needs proj.event.review';
  end if;
  return v_state;
end;
$$;

comment on function portal.proj_review_event(text, uuid, text, text) is 'Accepts or returns one pending event (returning needs a note). The guard requires proj.event.review over the event''s place and a reviewer other than the author, and re-checks a stage move against the current stage; acceptance applies it (proj.tg_event_apply). Security invoker.';

create function portal.proj_set_delay_reason(p_district_code text, p_milestone_id uuid, p_reason_code text, p_note text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_done     uuid;
begin
  if not exists (select 1 from proj.milestones m where m.id = p_milestone_id and m.district_id = v_district and m.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'milestones: milestone not found in your scope';
  end if;
  update proj.milestones m
     set delay_reason_code = nullif(btrim(p_reason_code), ''), delay_note = nullif(btrim(p_note), '')
   where m.id = p_milestone_id
  returning m.id into v_done;
  if v_done is null then
    raise exception using errcode = '42501', message = 'milestones: you cannot change this milestone';
  end if;
  return true;
end;
$$;

comment on function portal.proj_set_delay_reason(text, uuid, text, text) is 'Sets (or clears) the delay reason and note of a late or overdue milestone (proj.project.update, or proj.unit.update for unit milestones; the guard refuses a milestone that is not late). Security invoker.';

create function portal.proj_save_assignment(
  p_district_code text, p_id uuid, p_row_version integer, p_project_id uuid, p_leg_id uuid, p_unit_id uuid, p_assignee_user_id uuid,
  p_role text, p_valid_from date, p_valid_to date, p_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_old      record;
begin
  if p_role is null or p_role not in ('owner', 'updater', 'reviewer', 'watcher') then
    raise exception using errcode = '22023', message = 'assignments: unknown role';
  end if;
  if p_valid_to is not null and p_valid_from is not null and p_valid_to < p_valid_from then
    raise exception using errcode = '22023', message = 'assignments: the end date is before the start date';
  end if;
  if p_id is null then
    if not exists (select 1 from proj.projects p where p.id = p_project_id and p.district_id = v_district and p.deleted_at is null) then
      raise exception using errcode = 'P0002', message = 'projects: project not found in your scope';
    end if;
    if p_assignee_user_id is null then
      raise exception using errcode = '22023', message = 'assignments: pick a person';
    end if;
    return query
      insert into proj.assignments as a (project_id, leg_id, unit_id, district_id, assignee_user_id, role, valid_from, valid_to, note)
      values (p_project_id, p_leg_id, p_unit_id, v_district, p_assignee_user_id, p_role,
              coalesce(p_valid_from, (now() at time zone 'Asia/Kolkata')::date), p_valid_to, nullif(btrim(p_note), ''))
      returning a.id;
    return;
  end if;
  select a.row_version, a.district_id, a.project_id into v_old from proj.assignments a where a.id = p_id and a.deleted_at is null;
  if not found or v_old.district_id <> v_district or v_old.project_id <> p_project_id then
    raise exception using errcode = 'P0002', message = 'assignments: assignment not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'assignments: someone else changed this assignment; reload it';
  end if;
  return query
    update proj.assignments as a
       set role = p_role, valid_from = coalesce(p_valid_from, a.valid_from), valid_to = p_valid_to, note = nullif(btrim(p_note), '')
     where a.id = p_id
    returning a.id;
  if not found then
    raise exception using errcode = '42501', message = 'assignments: you cannot change this assignment';
  end if;
end;
$$;

comment on function portal.proj_save_assignment(text, uuid, integer, uuid, uuid, uuid, uuid, text, date, date, text) is 'Adds (id null) or changes an assignment (owner, updater, reviewer, watcher) of a project, leg or unit; ending one = setting valid_to. The guard checks the person has a current role in the district and that a subject has one owner per day. proj.project.update (RLS). Security invoker.';

create function portal.proj_add_link(
  p_district_code text, p_project_id uuid, p_unit_id uuid, p_object_type text, p_object_id uuid, p_role text, p_members_covered integer,
  p_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
begin
  if not exists (select 1 from proj.projects p where p.id = p_project_id and p.district_id = v_district and p.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'projects: project not found in your scope';
  end if;
  if p_object_type is null or p_object_type not in ('geo_unit', 'institution', 'ifc_cluster', 'chc_centre', 'programme') or p_object_id is null then
    raise exception using errcode = '22023', message = 'links: pick what to link';
  end if;
  return query
    insert into proj.links as k (project_id, unit_id, district_id, object_type, object_geo_unit_id, institution_id, ifc_cluster_id,
                                 chc_centre_id, programme_id, role, members_covered, note)
    values (p_project_id, p_unit_id, v_district, p_object_type,
            case when p_object_type = 'geo_unit' then p_object_id end, case when p_object_type = 'institution' then p_object_id end,
            case when p_object_type = 'ifc_cluster' then p_object_id end, case when p_object_type = 'chc_centre' then p_object_id end,
            case when p_object_type = 'programme' then p_object_id end, p_role,
            case when p_object_type = 'institution' then p_members_covered end, nullif(btrim(p_note), ''))
    returning k.id;
end;
$$;

comment on function portal.proj_add_link(text, uuid, uuid, text, uuid, text, integer, text) is 'Links a project (unit id null) or unit to a place, institution, IFC cluster, CHC centre or programme in a role; proj.tg_link_guard checks the role, the district, that the caller can read the object and (institutions) the type''s link role proj_<role>. Duplicate current links are refused (23505). Security invoker.';

create function portal.proj_end_link(p_district_code text, p_id uuid)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_id(p_district_code);
  v_done     uuid;
begin
  update proj.links k set valid_to = greatest((now() at time zone 'Asia/Kolkata')::date, k.valid_from)
   where k.id = p_id and k.district_id = v_district and k.deleted_at is null and k.valid_to is null
  returning k.id into v_done;
  if v_done is null then
    raise exception using errcode = '42501', message = 'links: you cannot end this link';
  end if;
  return true;
end;
$$;

comment on function portal.proj_end_link(text, uuid) is 'Ends a current link today (valid_to; the link stays as history). proj.project.update, or proj.unit.update for unit links (RLS). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  proj.district_id(text), proj.mandal_of(uuid, extensions.ltree),
  portal.proj_vocab(), portal.proj_types(text), portal.proj_overview(text), portal.proj_projects(text, uuid), portal.proj_legs(text, uuid),
  portal.proj_milestones(text, uuid, uuid), portal.proj_events(text, uuid, uuid), portal.proj_assignments(text, uuid),
  portal.proj_links(text, uuid, uuid), portal.proj_units(text, uuid, uuid, text), portal.proj_review_queue(text),
  portal.proj_pipeline(text, text, uuid),
  portal.proj_save_project(text, uuid, integer, uuid, uuid, text, text, uuid, text, text, date, date, numeric, jsonb, uuid),
  portal.proj_save_unit(text, uuid, integer, uuid, text, text, uuid, text, text, text, boolean, numeric, numeric, uuid, date, uuid),
  portal.proj_record_event(text, uuid, uuid, uuid, text, text, date, text, text, jsonb, uuid, uuid),
  portal.proj_review_event(text, uuid, text, text), portal.proj_set_delay_reason(text, uuid, text, text),
  portal.proj_save_assignment(text, uuid, integer, uuid, uuid, uuid, uuid, text, date, date, text),
  portal.proj_add_link(text, uuid, uuid, text, uuid, text, integer, text), portal.proj_end_link(text, uuid)
  from public;
grant execute on function
  proj.district_id(text), proj.mandal_of(uuid, extensions.ltree),
  portal.proj_vocab(), portal.proj_types(text), portal.proj_overview(text), portal.proj_projects(text, uuid), portal.proj_legs(text, uuid),
  portal.proj_milestones(text, uuid, uuid), portal.proj_events(text, uuid, uuid), portal.proj_assignments(text, uuid),
  portal.proj_links(text, uuid, uuid), portal.proj_units(text, uuid, uuid, text), portal.proj_review_queue(text),
  portal.proj_pipeline(text, text, uuid),
  portal.proj_save_project(text, uuid, integer, uuid, uuid, text, text, uuid, text, text, date, date, numeric, jsonb, uuid),
  portal.proj_save_unit(text, uuid, integer, uuid, text, text, uuid, text, text, text, boolean, numeric, numeric, uuid, date, uuid),
  portal.proj_record_event(text, uuid, uuid, uuid, text, text, date, text, text, jsonb, uuid, uuid),
  portal.proj_review_event(text, uuid, text, text), portal.proj_set_delay_reason(text, uuid, text, text),
  portal.proj_save_assignment(text, uuid, integer, uuid, uuid, uuid, uuid, text, date, date, text),
  portal.proj_add_link(text, uuid, uuid, text, uuid, text, integer, text), portal.proj_end_link(text, uuid)
  to authenticated, service_role;
