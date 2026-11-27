-- Module: field · Staff functions for field visits, field reports, IFC consolidation and evidence (DATABASE_DESIGN §8.2).
-- Production calls them with supabase-js `.schema('portal').rpc(...)` under the user's session; the local stand-in calls
-- the same functions in PGlite with the same claims (ADR-22). The schemas config, data and field stay unexposed.
-- Every portal function is SECURITY INVOKER: RLS and the field guards decide every row and step. Inputs are validated
-- here as well as in the portal's Zod schemas (answers: @serp/db/forms); no SQL is built from input. Dates are IST.
-- The field app (PWA slice) calls the same functions: client_uuid makes every create idempotent (MOBILE_ARCHITECTURE §3).

create function field.district_id(p_district_code text)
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
    raise exception using errcode = '42501', message = 'field: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function field.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

-- Name of a visit / report subject as the caller may see it (security invoker: the subject table''s RLS decides).
create function field.subject_name(p_subject_type text, p_subject_id uuid)
returns table (name_en text, name_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select i.name_en, i.name_te from inst.institutions i where p_subject_type = 'institution' and i.id = p_subject_id
  union all
  select c.name_en || ' (' || c.cluster_code || ')', coalesce(c.name_te, c.name_en) || ' (' || c.cluster_code || ')'
    from ifc.clusters c where p_subject_type = 'ifc_cluster' and c.id = p_subject_id
  union all
  select c.name_en, c.name_te from chc.centres c where p_subject_type = 'chc_centre' and c.id = p_subject_id
  union all
  select u.code, u.code from proj.units u where p_subject_type = 'project_unit' and u.id = p_subject_id
  limit 1;
$$;

comment on function field.subject_name(text, uuid) is 'Display name of a subject the caller can read: institution name, IFC cluster name with its code, CHC centre name, or a project unit''s code (never a unit label, which may name a person). No row when the caller cannot read the subject. Security invoker.';

-- =============================================================================================
-- Reads
-- =============================================================================================
create function portal.field_forms(p_district_code text)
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
     and v.version = (select max(x.version) from config.form_versions x where x.form_key = f.key and x.status = 'published' and x.deleted_at is null)
   order by f.sort_order, f.title_en;
$$;

comment on function portal.field_forms(text) is 'Forms offered for new reports: active forms with their latest published version (definition included), and whether the caller holds the form''s submit permission anywhere (the place is checked on save). Rows only for a district the caller can see. Security invoker.';

create function portal.field_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id, x.code from core.districts x where x.code = p_district_code and x.deleted_at is null),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today),
  m as (select date_trunc('month', t.today)::date as month_start, t.today from t),
  cfg as (
    select coalesce((core.setting('field.report.review_due_days', d.id) #>> '{}')::integer, 7) as due_days,
           coalesce((core.setting('field.evidence.max_bytes', d.id) #>> '{}')::integer, 4194304) as max_bytes
      from d
  ),
  v as (select x.* from field.visits x join d on x.district_id = d.id where x.deleted_at is null),
  r as (
    select x.*, x.reporter_id = auth.uid() as mine,
           x.status = 'submitted' and x.reporter_id is distinct from auth.uid() and authz.can('field.report.verify', x.district_id, x.geo_path) as reviewable
      from field.reports x join d on x.district_id = d.id where x.deleted_at is null
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code),
    'today', m.today,
    'month_start', m.month_start,
    'review_due_days', cfg.due_days,
    'max_evidence_bytes', cfg.max_bytes,
    'visits_month', (select count(*) from v where v.visited_on >= m.month_start),
    'my_visits_month', (select count(*) from v where v.visited_on >= m.month_start and v.visitor_id = auth.uid()),
    'reports', jsonb_build_object(
      'draft', (select count(*) from r where r.status = 'draft'),
      'submitted', (select count(*) from r where r.status = 'submitted'),
      'accepted', (select count(*) from r where r.status = 'accepted'),
      'returned', (select count(*) from r where r.status = 'returned')),
    'mine', jsonb_build_object(
      'draft', (select count(*) from r where r.mine and r.status = 'draft'),
      'submitted', (select count(*) from r where r.mine and r.status = 'submitted'),
      'accepted', (select count(*) from r where r.mine and r.status = 'accepted'),
      'returned', (select count(*) from r where r.mine and r.status = 'returned')),
    'to_review', (select count(*) from r where r.reviewable),
    'overdue_review', (select count(*) from r where r.reviewable and (r.submitted_at at time zone 'Asia/Kolkata')::date <= m.today - cfg.due_days))
  from d cross join m cross join cfg;
$$;

comment on function portal.field_overview(text) is 'Field overview of a district as the caller sees it (RLS): visits this month (all visible and the caller''s own), reports by status (visible and own), reports the caller may review (sent, not their own, field.report.verify over the place) and how many of those wait longer than core.settings field.report.review_due_days, plus the evidence size limit (field.evidence.max_bytes). Null for a district the caller cannot see. Security invoker.';

create function portal.field_visits(p_district_code text, p_id uuid)
returns table (id uuid, visited_on date, purpose text, subject_type text, subject_id uuid, subject_name_en text, subject_name_te text,
               geo_unit_id uuid, place_level text, place_name_en text, place_name_te text, mandal_id uuid, mandal_name_en text,
               mandal_name_te text, notes text, location_consent boolean, location_precision text, latitude numeric, longitude numeric,
               accuracy_m numeric, visitor_name text, is_mine boolean, evidence_count bigint, task_id uuid, source text,
               created_at timestamptz, row_version integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select v.id, v.visited_on, v.purpose, v.subject_type, v.subject_id, sn.name_en, sn.name_te, v.geo_unit_id, g.level, g.name_en, g.name_te,
         mg.id, mg.name_en, mg.name_te, v.notes, v.location_consent, v.location_precision, v.latitude, v.longitude, v.accuracy_m,
         case when v.visitor_id = auth.uid() or authz.can_read_profile(v.visitor_id) then pf.full_name end,
         v.visitor_id is not distinct from auth.uid(),
         (select count(*) from field.evidence e where e.visit_id = v.id and e.deleted_at is null),
         v.task_id, v.source, v.created_at, v.row_version
    from field.visits v
    join core.districts d on d.id = v.district_id
    left join geo.geo_units g on g.id = v.geo_unit_id
    left join geo.geo_units mg on mg.id = proj.mandal_of(v.district_id, v.geo_path)
    left join iam.profiles pf on pf.id = v.visitor_id
    left join lateral field.subject_name(v.subject_type, v.subject_id) sn on true
   where d.code = p_district_code and v.deleted_at is null and (p_id is null or v.id = p_id)
   order by v.visited_on desc, v.created_at desc
   limit 1000;
$$;

comment on function portal.field_visits(text, uuid) is 'Visits of a district the caller can see (RLS: their own, or field.visit.read over the place), newest first, or one visit: place and mandal, subject name (when readable), notes, location (only when consented), visitor name (when the profile is readable), evidence count. Latest 1000. Security invoker.';

create function portal.field_reports(p_district_code text, p_id uuid, p_scope text)
returns table (id uuid, kind text, form_key text, form_title_en text, form_title_te text, is_sample boolean, version integer, status text,
               period_start date, period_end date, subject_type text, subject_id uuid, subject_name_en text, subject_name_te text,
               geo_unit_id uuid, place_level text, place_name_en text, place_name_te text, mandal_id uuid, mandal_name_en text,
               mandal_name_te text, reporter_name text, is_mine boolean, can_review boolean, submitted_at timestamptz,
               first_submitted_at timestamptz, reviewed_at timestamptz, reviewer_name text, review_note text, days_waiting integer,
               overdue boolean, evidence_count bigint, links_count bigint, task_id uuid, visit_id uuid, source text,
               created_at timestamptz, updated_at timestamptz, row_version integer)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id, x.code from core.districts x where x.code = p_district_code and x.deleted_at is null),
  t as (select (now() at time zone 'Asia/Kolkata')::date as today),
  cfg as (select coalesce((core.setting('field.report.review_due_days', d.id) #>> '{}')::integer, 7) as due_days from d),
  r as (
    select x.*, x.reporter_id is not distinct from auth.uid() as mine,
           x.status = 'submitted' and x.reporter_id is distinct from auth.uid() and authz.can('field.report.verify', x.district_id, x.geo_path) as reviewable,
           case when x.status = 'submitted' then t.today - (x.submitted_at at time zone 'Asia/Kolkata')::date end as waiting
      from field.reports x join d on x.district_id = d.id cross join t
     where x.deleted_at is null and (p_id is null or x.id = p_id)
  )
  select r.id, r.kind, r.form_key, f.title_en, f.title_te, f.is_sample, r.version, r.status, r.period_start, r.period_end, r.subject_type,
         r.subject_id, sn.name_en, sn.name_te, r.geo_unit_id, g.level, g.name_en, g.name_te, mg.id, mg.name_en, mg.name_te,
         case when r.mine or authz.can_read_profile(r.reporter_id) then pf.full_name end,
         r.mine, r.reviewable, r.submitted_at, r.first_submitted_at, r.reviewed_at,
         case when r.reviewed_by = auth.uid() or authz.can_read_profile(r.reviewed_by) then rv.full_name end,
         r.review_note, r.waiting, coalesce(r.waiting >= cfg.due_days, false),
         (select count(*) from field.evidence e where e.report_id = r.id and e.deleted_at is null),
         (select count(*) from field.report_links l where l.report_id = r.id and l.deleted_at is null),
         r.task_id, r.visit_id, r.source, r.created_at, r.updated_at, r.row_version
    from r
    cross join cfg
    join config.forms f on f.key = r.form_key
    left join geo.geo_units g on g.id = r.geo_unit_id
    left join geo.geo_units mg on mg.id = proj.mandal_of(r.district_id, r.geo_path)
    left join iam.profiles pf on pf.id = r.reporter_id
    left join iam.profiles rv on rv.id = r.reviewed_by
    left join lateral field.subject_name(r.subject_type, r.subject_id) sn on true
   where coalesce(p_scope, 'all') = 'all' or (p_scope = 'mine' and r.mine) or (p_scope = 'review' and r.reviewable)
   order by case when r.status = 'submitted' then r.submitted_at end asc nulls last, r.updated_at desc
   limit 1000;
$$;

comment on function portal.field_reports(text, uuid, text) is 'Field reports of a district the caller can see (RLS: their own, or field.report.read over the place), or one report. p_scope: all | mine | review (sent, not the caller''s own, and the caller holds field.report.verify over the place: the review queue, oldest first). With form title, version, status, period, subject and place names, reporter and reviewer names (when readable), days waiting and overdue (core.settings field.report.review_due_days), evidence and link counts. Latest 1000. Security invoker.';

create function portal.field_report(p_district_code text, p_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with r as (
    select x.* from field.reports x join core.districts d on d.id = x.district_id
     where d.code = p_district_code and x.id = p_id and x.deleted_at is null
  ),
  s as (select y.* from data.form_submissions y join r on y.id = r.form_submission_id),
  fv as (select v.* from config.form_versions v join s on v.id = s.form_version_id),
  chain as (
    with recursive c as (
      select y.id, y.previous_id, y.form_version, y.answers, y.state, y.finalized_at, 1 as depth
        from data.form_submissions y join r on y.id = r.form_submission_id
      union all
      select p.id, p.previous_id, p.form_version, p.answers, p.state, p.finalized_at, c.depth + 1
        from data.form_submissions p join c on p.id = c.previous_id
       where c.depth < 100
    )
    select * from c
  ),
  linked as (
    select lr.*, ls.answers, ls.form_version_id
      from field.report_links l
      join r on l.report_id = r.id
      join field.reports lr on lr.id = l.linked_report_id
      join data.form_submissions ls on ls.id = lr.form_submission_id
     where l.deleted_at is null
  ),
  figures as (
    select lv.form_key, (fd.value ->> 'key') as key, fd.value as field, fd.sn, fd.fn,
           sum(case when fd.value ->> 'type' in ('number', 'count') and jsonb_typeof(l.answers -> (fd.value ->> 'key')) = 'number'
                    then (l.answers ->> (fd.value ->> 'key'))::numeric end) as total,
           count(*) filter (where fd.value ->> 'type' = 'yes_no' and (l.answers -> (fd.value ->> 'key')) = 'true'::jsonb) as yes_count,
           count(*) filter (where l.answers ? (fd.value ->> 'key') and jsonb_typeof(l.answers -> (fd.value ->> 'key')) <> 'null') as answered,
           count(*) as reports
      from linked l
      join config.form_versions lv on lv.id = l.form_version_id
      cross join lateral (
        select f.value, s2.sn, f.fn
          from jsonb_array_elements(lv.definition -> 'sections') with ordinality s2(value, sn)
          cross join lateral jsonb_array_elements(s2.value -> 'fields') with ordinality f(value, fn)
      ) fd
     where fd.value ->> 'type' in ('number', 'count', 'yes_no')
     group by lv.form_key, fd.value, fd.sn, fd.fn
  )
  select jsonb_build_object(
    'id', r.id,
    'form_version_id', s.form_version_id,
    'definition', fv.definition,
    'form_version', fv.version,
    'answers', s.answers,
    'submission_state', s.state,
    'last_return_note', (select e.note from field.report_events e where e.report_id = r.id and e.kind = 'returned'
                          order by e.occurred_at desc limit 1),
    'versions', coalesce((select jsonb_agg(jsonb_build_object('submission_id', c.id, 'form_version', c.form_version, 'state', c.state,
                                                               'finalized_at', c.finalized_at, 'answers', c.answers) order by c.depth)
                            from chain c), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(jsonb_build_object('kind', e.kind, 'version', e.version, 'note', e.note, 'occurred_at', e.occurred_at,
                                                             'actor_name', case when e.actor_id = auth.uid() or authz.can_read_profile(e.actor_id)
                                                                                then ap.full_name end,
                                                             'by_me', e.actor_id is not distinct from auth.uid())
                                         order by e.occurred_at desc, e.created_at desc)
                          from field.report_events e left join iam.profiles ap on ap.id = e.actor_id
                         where e.report_id = r.id), '[]'::jsonb),
    'links', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'form_key', l.form_key, 'period_start', l.period_start,
                                                            'period_end', l.period_end, 'place_name_en', g.name_en, 'place_name_te', g.name_te,
                                                            'reporter_name', case when authz.can_read_profile(l.reporter_id) then pf.full_name end)
                                        order by l.period_start, g.name_en)
                         from linked l left join geo.geo_units g on g.id = l.geo_unit_id left join iam.profiles pf on pf.id = l.reporter_id),
                      '[]'::jsonb),
    'figures', coalesce((select jsonb_agg(jsonb_build_object('form_key', x.form_key, 'key', x.key, 'type', x.field ->> 'type',
                                                              'label_en', x.field ->> 'label_en', 'label_te', x.field ->> 'label_te',
                                                              'unit_en', x.field ->> 'unit_en', 'unit_te', x.field ->> 'unit_te',
                                                              'total', case when x.field ->> 'type' = 'yes_no' then x.yes_count else x.total end,
                                                              'answered', x.answered, 'reports', x.reports)
                                          order by x.form_key, x.sn, x.fn)
                           from figures x), '[]'::jsonb))
  from r join s on true join fv on true;
$$;

comment on function portal.field_report(text, uuid) is 'One report for its record page (RLS decides; null when not visible): the definition of the form version the answers were given against, the current answers and state, the reviewer''s last reason for a return ("You asked"), every version of the answers (newest first), the history (field.report_events, actor names when readable) and, for an IFC report, the linked CRP reports and the consolidated figures summed from their answers (numbers and counts summed, yes/no answers counted as yes; nothing typed again). Security invoker.';

create function portal.field_link_candidates(p_district_code text, p_report_id uuid)
returns table (id uuid, form_key text, form_title_en text, form_title_te text, period_start date, period_end date, place_name_en text,
               place_name_te text, subject_name_en text, subject_name_te text, reporter_name text, accepted_at timestamptz, linked boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  with ifc as (
    select x.* from field.reports x join core.districts d on d.id = x.district_id
     where d.code = p_district_code and x.id = p_report_id and x.kind = 'ifc_consolidated' and x.deleted_at is null
  )
  select r.id, r.form_key, f.title_en, f.title_te, r.period_start, r.period_end, g.name_en, g.name_te, sn.name_en, sn.name_te,
         case when authz.can_read_profile(r.reporter_id) then pf.full_name end, r.reviewed_at,
         exists (select 1 from field.report_links l where l.report_id = ifc.id and l.linked_report_id = r.id and l.deleted_at is null)
    from ifc
    join field.reports r on r.district_id = ifc.district_id and r.kind = 'field_report' and r.status = 'accepted' and r.deleted_at is null
     and r.period_start >= ifc.period_start and r.period_end <= ifc.period_end
    join config.forms f on f.key = r.form_key
    left join geo.geo_units g on g.id = r.geo_unit_id
    left join iam.profiles pf on pf.id = r.reporter_id
    left join lateral field.subject_name(r.subject_type, r.subject_id) sn on true
   where r.geo_path operator(extensions.<@) ifc.geo_path
      or (ifc.subject_type = 'ifc_cluster' and (
            (r.subject_type = 'ifc_cluster' and r.subject_id = ifc.subject_id)
            or exists (select 1 from ifc.cluster_areas a join geo.geo_units ag on ag.id = a.area_unit_id
                        where a.cluster_id = ifc.subject_id and a.deleted_at is null and r.geo_path operator(extensions.<@) ag.path)))
   order by r.period_start, g.name_en, r.id;
$$;

comment on function portal.field_link_candidates(text, uuid) is 'Accepted field reports an IFC report may pull in: same district, period inside the IFC report''s period, and located in the IFC report''s place, or (for a cluster) about the same cluster or located in one of its covered areas (ifc.cluster_areas); with whether each is already linked. Only reports the caller can read (security invoker: RLS). Security invoker.';

create function portal.field_evidence(p_district_code text, p_visit_id uuid, p_report_id uuid, p_id uuid)
returns table (id uuid, visit_id uuid, report_id uuid, mime_type text, bytes integer, sha256 text, caption text, captured_at timestamptz,
               location_consent boolean, location_precision text, latitude numeric, longitude numeric, storage_bucket text,
               storage_path text, stored_at timestamptz, created_at timestamptz, is_mine boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.id, e.visit_id, e.report_id, e.mime_type, e.bytes, e.sha256, e.caption, e.captured_at, e.location_consent, e.location_precision,
         e.latitude, e.longitude, e.storage_bucket, e.storage_path, e.stored_at, e.created_at, e.created_by is not distinct from auth.uid()
    from field.evidence e
    join core.districts d on d.id = e.district_id
   where d.code = p_district_code and e.deleted_at is null
     and (p_id is null or e.id = p_id)
     and (p_visit_id is null or e.visit_id = p_visit_id)
     and (p_report_id is null or e.report_id = p_report_id)
     and (p_id is not null or p_visit_id is not null or p_report_id is not null)
   order by e.created_at
   limit 200;
$$;

comment on function portal.field_evidence(text, uuid, uuid, uuid) is 'Evidence files of a visit or a report, or one file by id (RLS: the uploader, or field.evidence.read over the place): type, size, SHA-256, caption, capture time, location when consented, storage path and whether the bytes have arrived. At least one of the three ids is required. Security invoker.';

create function portal.field_subject_options(p_district_code text, p_subject_type text, p_search text)
returns table (id uuid, name_en text, name_te text, place_name_en text, place_name_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  s as (select replace(replace(replace(btrim(coalesce(p_search, '')), '\', '\\'), '%', '\%'), '_', '\_') as q)
  select o.id, o.name_en, o.name_te, g.name_en, g.name_te
    from (
      select c.id, c.name_en || ' (' || c.cluster_code || ')' as name_en, coalesce(c.name_te, c.name_en) || ' (' || c.cluster_code || ')' as name_te,
             c.geo_unit_id, c.district_id
        from ifc.clusters c where p_subject_type = 'ifc_cluster' and c.deleted_at is null and c.record_status = 'active'
      union all
      select c.id, c.name_en, c.name_te, c.geo_unit_id, c.district_id
        from chc.centres c where p_subject_type = 'chc_centre' and c.deleted_at is null and c.record_status = 'active'
      union all
      select u.id, u.code, u.code, u.geo_unit_id, u.district_id
        from proj.units u where p_subject_type = 'project_unit' and u.deleted_at is null and u.record_status = 'active'
    ) o
    join d on o.district_id = d.id
    cross join s
    left join geo.geo_units g on g.id = o.geo_unit_id
   where s.q = '' or o.name_en ilike '%' || s.q || '%' or coalesce(o.name_te, '') ilike '%' || s.q || '%'
   order by o.name_en, o.id
   limit 50;
$$;

comment on function portal.field_subject_options(text, text, text) is 'Subjects a visit or report may name, for the pickers (institutions use portal.inst_link_options with link role field_subject): IFC clusters (name and code), CHC centres, or project units (code only; a unit label may name a person). Only records the caller can read (RLS); search on the name (LIKE wildcards escaped); at most 50. Security invoker.';

-- =============================================================================================
-- Writes
-- =============================================================================================
create function portal.field_save_visit(
  p_district_code text, p_id uuid, p_row_version integer, p_geo_unit_id uuid, p_subject_type text, p_subject_id uuid, p_visited_on date,
  p_purpose text, p_notes text, p_location_consent boolean, p_location_precision text, p_latitude numeric, p_longitude numeric,
  p_accuracy_m numeric, p_task_id uuid, p_source text, p_client_uuid uuid)
returns table (saved_id uuid, duplicate boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_prev     record;
  v_id       uuid;
  v_type     text := nullif(btrim(coalesce(p_subject_type, '')), '');
  v_geo      uuid;
begin
  if p_id is null and p_client_uuid is not null then
    select v.id, v.visitor_id into v_prev from field.visits v where v.client_uuid = p_client_uuid;
    if found then
      if v_prev.visitor_id is distinct from auth.uid() then
        raise exception using errcode = '23505', message = 'field: this visit was already received';
      end if;
      return query select v_prev.id, true;
      return;
    end if;
  end if;
  v_geo := coalesce(field.subject_geo(v_district, v_type, case when v_type is null then null else p_subject_id end), p_geo_unit_id);
  if v_geo is null then
    raise exception using errcode = '22023', message = 'field: choose the place of the visit';
  end if;
  if p_id is null then
    insert into field.visits as v (district_id, geo_unit_id, visited_on, purpose, subject_type, subject_id, notes, location_consent,
                                   location_precision, latitude, longitude, accuracy_m, task_id, source, client_uuid)
    values (v_district, v_geo, coalesce(p_visited_on, (now() at time zone 'Asia/Kolkata')::date), p_purpose, v_type,
            case when v_type is null then null else p_subject_id end, nullif(btrim(p_notes), ''), coalesce(p_location_consent, false),
            coalesce(nullif(p_location_precision, ''), 'none'), p_latitude, p_longitude, p_accuracy_m, p_task_id,
            coalesce(nullif(p_source, ''), 'portal'), p_client_uuid)
    returning v.id into v_id;
    return query select v_id, false;
    return;
  end if;
  update field.visits as v
     set geo_unit_id = v_geo, visited_on = coalesce(p_visited_on, v.visited_on), purpose = p_purpose, subject_type = v_type,
         subject_id = case when v_type is null then null else p_subject_id end, notes = nullif(btrim(p_notes), ''),
         location_consent = coalesce(p_location_consent, false), location_precision = coalesce(nullif(p_location_precision, ''), 'none'),
         latitude = p_latitude, longitude = p_longitude, accuracy_m = p_accuracy_m, task_id = coalesce(p_task_id, v.task_id)
   where v.id = p_id and v.district_id = v_district and (p_row_version is null or v.row_version = p_row_version)
  returning v.id into v_id;
  if v_id is null then
    if exists (select 1 from field.visits v where v.id = p_id and v.district_id = v_district and v.visitor_id is distinct from auth.uid()) then
      raise exception using errcode = '42501', message = 'field: only the visitor changes a visit';
    end if;
    if exists (select 1 from field.visits v where v.id = p_id and v.district_id = v_district) then
      raise exception using errcode = '40001', message = 'field: someone else saved this visit first; open it again';
    end if;
    raise exception using errcode = 'P0002', message = 'field: visit not found in your scope';
  end if;
  return query select v_id, false;
end;
$$;

comment on function portal.field_save_visit(text, uuid, integer, uuid, text, uuid, date, text, text, boolean, text, numeric, numeric, numeric, uuid, text, uuid) is 'Records a visit (p_id null) or corrects one of the caller''s own visits (optimistic row_version). The place is the subject''s own place when a subject is named, else p_geo_unit_id. The guard checks permission, date, subject and location consent. Idempotent on client_uuid: a retry by the same visitor returns the first visit (duplicate = true). Security invoker.';

create function portal.field_save_report(
  p_district_code text, p_id uuid, p_row_version integer, p_form_version_id uuid, p_geo_unit_id uuid, p_subject_type text,
  p_subject_id uuid, p_period_start date, p_period_end date, p_answers jsonb, p_submit boolean, p_task_id uuid, p_visit_id uuid,
  p_source text, p_client_uuid uuid)
returns table (report_id uuid, status text, version integer, duplicate boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_submit   boolean := coalesce(p_submit, false);
  v_state    text := case when coalesce(p_submit, false) then 'final' else 'draft' end;
  v_type     text := nullif(btrim(coalesce(p_subject_type, '')), '');
  v_subject  uuid := case when nullif(btrim(coalesce(p_subject_type, '')), '') is null then null else p_subject_id end;
  v_source   text := coalesce(nullif(p_source, ''), 'portal');
  v_answers  jsonb := coalesce(p_answers, '{}'::jsonb);
  v_geo      uuid;
  v_prev     record;
  v_rep      record;
  v_sub      record;
  v_sub_id   uuid;
  v_out      record;
begin
  -- Idempotency (offline outbox): a new report by client_uuid, a correction by the submission's client_uuid.
  if p_client_uuid is not null then
    if p_id is null then
      select r.id, r.status, r.version, r.reporter_id into v_prev from field.reports r where r.client_uuid = p_client_uuid;
    else
      select r.id, r.status, r.version, r.reporter_id into v_prev
        from data.form_submissions s join field.reports r on r.form_submission_id = s.id
       where s.client_uuid = p_client_uuid and r.id = p_id;
    end if;
    if found then
      if v_prev.reporter_id is distinct from auth.uid() then
        raise exception using errcode = '23505', message = 'field: this report was already received';
      end if;
      return query select v_prev.id, v_prev.status, v_prev.version, true;
      return;
    end if;
  end if;
  if p_period_start is null or p_period_end is null then
    raise exception using errcode = '22023', message = 'field: choose the period of the report';
  end if;
  if jsonb_typeof(v_answers) <> 'object' then
    raise exception using errcode = '22023', message = 'forms: answers are a JSON object';
  end if;
  v_geo := coalesce(field.subject_geo(v_district, v_type, v_subject), p_geo_unit_id);
  if v_geo is null then
    raise exception using errcode = '22023', message = 'field: choose the place the report is about';
  end if;

  if p_id is null then
    if p_form_version_id is null then
      raise exception using errcode = '22023', message = 'field: choose the form';
    end if;
    insert into data.form_submissions as s (form_version_id, district_id, geo_unit_id, answers, state, source_system)
    values (p_form_version_id, v_district, v_geo, v_answers, v_state, v_source)
    returning s.id into v_sub_id;
    insert into field.reports as r (district_id, geo_unit_id, form_submission_id, subject_type, subject_id, period_start, period_end,
                                    status, task_id, visit_id, source, client_uuid, source_system)
    values (v_district, v_geo, v_sub_id, v_type, v_subject, p_period_start, p_period_end, case when v_submit then 'submitted' else 'draft' end,
            p_task_id, p_visit_id, v_source, p_client_uuid, v_source)
    returning r.id, r.status, r.version into v_out;
    return query select v_out.id, v_out.status, v_out.version, false;
    return;
  end if;

  select r.id, r.status, r.row_version, r.form_submission_id into v_rep
    from field.reports r where r.id = p_id and r.district_id = v_district and r.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'field: report not found in your scope';
  end if;
  if p_row_version is not null and v_rep.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'field: someone else saved this report first; open it again';
  end if;
  if v_rep.status not in ('draft', 'returned') then
    raise exception using errcode = '22023', message = 'field: a report waiting for review or accepted is not changed';
  end if;
  select s.id, s.state, s.form_version_id into v_sub from data.form_submissions s where s.id = v_rep.form_submission_id;
  if v_sub.state = 'draft' then
    update data.form_submissions as s set answers = v_answers, state = v_state, geo_unit_id = v_geo where s.id = v_sub.id
    returning s.id into v_sub_id;
    if v_sub_id is null then
      raise exception using errcode = '42501', message = 'field: only the reporter changes a report';
    end if;
  else
    insert into data.form_submissions as s (form_version_id, district_id, geo_unit_id, answers, state, previous_id, client_uuid, source_system)
    values (v_sub.form_version_id, v_district, v_geo, v_answers, v_state, v_sub.id, p_client_uuid, v_source)
    returning s.id into v_sub_id;
  end if;
  update field.reports as r
     set form_submission_id = v_sub_id, geo_unit_id = v_geo, subject_type = v_type, subject_id = v_subject,
         period_start = p_period_start, period_end = p_period_end,
         status = case when v_submit then 'submitted' else r.status end,
         task_id = coalesce(p_task_id, r.task_id), visit_id = coalesce(p_visit_id, r.visit_id)
   where r.id = p_id and r.row_version = v_rep.row_version
  returning r.id, r.status, r.version into v_out;
  if v_out.id is null then
    raise exception using errcode = '40001', message = 'field: someone else saved this report first; open it again';
  end if;
  return query select v_out.id, v_out.status, v_out.version, false;
end;
$$;

comment on function portal.field_save_report(text, uuid, integer, uuid, uuid, text, uuid, date, date, jsonb, boolean, uuid, uuid, text, uuid) is 'Saves a report as a draft or sends it (p_submit). New (p_id null): the answers of the chosen published form version and the header in one step. A draft: its answers are updated. A returned report: the correction is a new submission version linked to the returned one (previous_id) and the report shows version + 1; it stays "returned" until sent. The database checks the answers against the form version (drafts: types and limits; sent: required answers too), the permission over the place, the subject and the workflow. Idempotent on client_uuid (new report: the report''s; correction: the new version''s): a retry by the same reporter returns the first result (duplicate = true). Security invoker.';

create function portal.field_review_report(p_district_code text, p_id uuid, p_decision text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_state    text;
begin
  if p_decision is null or p_decision not in ('accept', 'return') then
    raise exception using errcode = '22023', message = 'field: the decision is accept or return';
  end if;
  if not exists (select 1 from field.reports r where r.id = p_id and r.district_id = v_district and r.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'field: report not found in your scope';
  end if;
  if not exists (select 1 from field.reports r where r.id = p_id and r.status = 'submitted') then
    raise exception using errcode = '22023', message = 'field: only a sent report is accepted or returned';
  end if;
  update field.reports as r
     set status = case when p_decision = 'accept' then 'accepted' else 'returned' end,
         review_note = nullif(btrim(p_note), '')
   where r.id = p_id
  returning r.status into v_state;
  if v_state is null then
    raise exception using errcode = '42501', message = 'field: reviewing needs field.report.verify';
  end if;
  return v_state;
end;
$$;

comment on function portal.field_review_report(text, uuid, text, text) is 'Accepts or returns one sent report (returning needs a reason). The guard requires field.report.verify over the report''s place and a reviewer other than the reporter; acceptance makes the report and its answers verified. Security invoker.';

create function portal.field_set_links(p_district_code text, p_report_id uuid, p_linked jsonb)
returns integer
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_ids      uuid[];
  v_n        integer;
begin
  if p_linked is null or jsonb_typeof(p_linked) <> 'array' or jsonb_array_length(p_linked) > 500
     or exists (select 1 from jsonb_array_elements(p_linked) e where jsonb_typeof(e) <> 'string'
                                                                  or (e #>> '{}') !~ '^[0-9a-fA-F-]{36}$') then
    raise exception using errcode = '22023', message = 'field: the reports to pull in are a list of report ids';
  end if;
  if not exists (select 1 from field.reports r where r.id = p_report_id and r.district_id = v_district and r.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'field: report not found in your scope';
  end if;
  if not exists (select 1 from field.reports r where r.id = p_report_id and r.reporter_id = auth.uid()) then
    raise exception using errcode = '42501', message = 'field: only the author of the IFC report changes its links';
  end if;
  select coalesce(array_agg(distinct (e #>> '{}')::uuid), '{}') into v_ids from jsonb_array_elements(p_linked) e;
  update field.report_links as l set deleted_at = now()
   where l.report_id = p_report_id and l.deleted_at is null and not (l.linked_report_id = any (v_ids));
  insert into field.report_links (report_id, linked_report_id, district_id)
  select p_report_id, x.id, v_district
    from unnest(v_ids) as x(id)
   where not exists (select 1 from field.report_links l where l.report_id = p_report_id and l.linked_report_id = x.id and l.deleted_at is null);
  select count(*) into v_n from field.report_links l where l.report_id = p_report_id and l.deleted_at is null;
  return v_n;
end;
$$;

comment on function portal.field_set_links(text, uuid, jsonb) is 'Sets which accepted field reports an IFC report pulls in (a JSON array of report ids: missing ones are added, others removed with deleted_at). The guard checks the author, the IFC report''s state, and each report''s kind, acceptance, district and period. Returns the number of linked reports. Security invoker.';

create function portal.field_add_evidence(
  p_district_code text, p_visit_id uuid, p_report_id uuid, p_mime_type text, p_bytes integer, p_sha256 text, p_caption text,
  p_captured_at timestamptz, p_location_consent boolean, p_location_precision text, p_latitude numeric, p_longitude numeric,
  p_accuracy_m numeric, p_client_uuid uuid)
returns table (evidence_id uuid, storage_bucket text, storage_path text, stored boolean, duplicate boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_prev     record;
  v_row      record;
begin
  if p_client_uuid is not null then
    select e.id, e.storage_bucket, e.storage_path, e.stored_at, e.created_by into v_prev from field.evidence e where e.client_uuid = p_client_uuid;
    if found then
      if v_prev.created_by is distinct from auth.uid() then
        raise exception using errcode = '23505', message = 'field: this file was already received';
      end if;
      return query select v_prev.id, v_prev.storage_bucket, v_prev.storage_path, v_prev.stored_at is not null, true;
      return;
    end if;
  end if;
  if field.evidence_extension(p_mime_type) is null then
    raise exception using errcode = '22023', message = 'field: only photos (JPEG, PNG, WebP) and PDFs are kept';
  end if;
  insert into field.evidence as e (district_id, visit_id, report_id, mime_type, bytes, sha256, caption, captured_at, location_consent,
                                   location_precision, latitude, longitude, accuracy_m, client_uuid)
  values (v_district, p_visit_id, p_report_id, p_mime_type, p_bytes, lower(p_sha256), nullif(btrim(p_caption), ''), p_captured_at,
          coalesce(p_location_consent, false), coalesce(nullif(p_location_precision, ''), 'none'), p_latitude, p_longitude, p_accuracy_m,
          p_client_uuid)
  returning e.id, e.storage_bucket, e.storage_path, e.district_id into v_row;
  if v_row.district_id <> v_district then
    raise exception using errcode = '23514', message = 'field: the visit or report is in another district';
  end if;
  return query select v_row.id, v_row.storage_bucket, v_row.storage_path, false, false;
end;
$$;

comment on function portal.field_add_evidence(text, uuid, uuid, text, integer, text, text, timestamptz, boolean, text, numeric, numeric, numeric, uuid) is 'Registers an evidence file before its bytes are uploaded: the guard checks the parent (the caller''s own visit or report, not accepted), the MIME allow-list, the size limit and location consent, and sets the storage path district/<code>/field/<yyyy>/<mm>/<id>.<ext>. The caller then uploads the bytes to that path (Storage policy: authz.field_evidence_object insert) and calls portal.field_confirm_evidence. Idempotent on client_uuid. Security invoker.';

-- Whether an object is in a bucket (Supabase Storage). Security definer: the storage select policy hides an evidence object
-- until it is confirmed, so the confirming user cannot see it themselves. Static SQL, parameterised; null without a storage schema.
create function field.storage_object_exists(p_bucket text, p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if to_regclass('storage.objects') is null then
    return null;
  end if;
  return exists (select 1 from storage.objects o where o.bucket_id = p_bucket and o.name = p_name);
end;
$$;

comment on function field.storage_object_exists(text, text) is 'True when Supabase Storage holds the object (bucket, name); null where there is no storage schema (PGlite stand-in). Security definer, used only by portal.field_confirm_evidence after the caller''s evidence row was found through RLS.';

create function portal.field_confirm_evidence(p_district_code text, p_id uuid)
returns timestamptz
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := field.district_id(p_district_code);
  v_row      record;
  v_at       timestamptz;
begin
  select e.id, e.storage_bucket, e.storage_path, e.stored_at into v_row
    from field.evidence e where e.id = p_id and e.district_id = v_district and e.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'field: file not found in your scope';
  end if;
  if v_row.stored_at is not null then
    return v_row.stored_at;
  end if;
  -- On Supabase the object must be in the bucket (static SQL, parameterised); the stand-in's file store confirms after writing.
  if field.storage_object_exists(v_row.storage_bucket, v_row.storage_path) is false then
    raise exception using errcode = '22023', message = 'field: the file has not arrived yet';
  end if;
  update field.evidence as e set stored_at = now() where e.id = p_id returning e.stored_at into v_at;
  if v_at is null then
    raise exception using errcode = '42501', message = 'field: only the uploader confirms a file';
  end if;
  return v_at;
end;
$$;

comment on function portal.field_confirm_evidence(text, uuid) is 'Marks an evidence file as stored once its bytes are in the bucket (on Supabase the storage.objects row must exist). Only the uploader (guard + RLS). Returns the stored time; calling it again returns the same time. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- field.subject_geo becomes callable by signed-in users from these security-invoker functions: it is security definer
-- (it must see the subject to place the record) and returns only a geography id of the same district.
-- ---------------------------------------------------------------------------------------------
grant execute on function field.subject_geo(uuid, text, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  field.district_id(text), field.subject_name(text, uuid), field.storage_object_exists(text, text),
  portal.field_forms(text), portal.field_overview(text), portal.field_visits(text, uuid), portal.field_reports(text, uuid, text),
  portal.field_report(text, uuid), portal.field_link_candidates(text, uuid), portal.field_evidence(text, uuid, uuid, uuid),
  portal.field_subject_options(text, text, text),
  portal.field_save_visit(text, uuid, integer, uuid, text, uuid, date, text, text, boolean, text, numeric, numeric, numeric, uuid, text, uuid),
  portal.field_save_report(text, uuid, integer, uuid, uuid, text, uuid, date, date, jsonb, boolean, uuid, uuid, text, uuid),
  portal.field_review_report(text, uuid, text, text), portal.field_set_links(text, uuid, jsonb),
  portal.field_add_evidence(text, uuid, uuid, text, integer, text, text, timestamptz, boolean, text, numeric, numeric, numeric, uuid),
  portal.field_confirm_evidence(text, uuid)
  from public;
grant execute on function
  field.district_id(text), field.subject_name(text, uuid), field.storage_object_exists(text, text),
  portal.field_forms(text), portal.field_overview(text), portal.field_visits(text, uuid), portal.field_reports(text, uuid, text),
  portal.field_report(text, uuid), portal.field_link_candidates(text, uuid), portal.field_evidence(text, uuid, uuid, uuid),
  portal.field_subject_options(text, text, text),
  portal.field_save_visit(text, uuid, integer, uuid, text, uuid, date, text, text, boolean, text, numeric, numeric, numeric, uuid, text, uuid),
  portal.field_save_report(text, uuid, integer, uuid, uuid, text, uuid, date, date, jsonb, boolean, uuid, uuid, text, uuid),
  portal.field_review_report(text, uuid, text, text), portal.field_set_links(text, uuid, jsonb),
  portal.field_add_evidence(text, uuid, uuid, text, integer, text, text, timestamptz, boolean, text, numeric, numeric, numeric, uuid),
  portal.field_confirm_evidence(text, uuid)
  to authenticated, service_role;
