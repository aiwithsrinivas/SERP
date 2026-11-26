-- Modules: chc + ifc · Staff functions for Custom Hiring Centres and Integrated Farming Clusters (DATABASE_DESIGN
-- §14.4.1, §14.5.1). Production calls them with supabase-js `.schema('portal').rpc(...)` under the user's session; the
-- local stand-in calls the same functions in PGlite with the same claims (ADR-22). chc and ifc stay unexposed.
-- Every portal function is SECURITY INVOKER: RLS and the trust guard decide every row. The two history helpers are the
-- only security-definer functions: they read audit.events (no user grants) for one record the caller may read.
-- Inputs are validated here as well as in the portal's Zod schemas; no SQL is built from input. Dates are IST.

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
create function chc.district_id(p_district_code text)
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
    raise exception using errcode = '42501', message = 'chc: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function chc.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function ifc.district_id(p_district_code text)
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
    raise exception using errcode = '42501', message = 'ifc: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function ifc.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function ifc.quarter_progress(p_cluster_id uuid, p_from date, p_to date)
returns table (lines bigint, progress numeric, progress_verified numeric)
language sql
stable
security invoker
set search_path = ''
as $$
  with l as (
    select p.id, p.target_value,
           coalesce((select sum(a.value) from ifc.achievements a where a.plan_line_id = p.id and a.deleted_at is null), 0) as done,
           coalesce((select sum(a.value) from ifc.achievements a
                      where a.plan_line_id = p.id and a.deleted_at is null and a.trust_level = 'verified'), 0) as done_verified
      from ifc.plan_lines p
     where p.cluster_id = p_cluster_id and p.deleted_at is null
       and p.period_month between p_from and p_to
  )
  select count(*),
         round(avg(least(l.done / l.target_value, 1)) filter (where l.target_value > 0), 4),
         round(avg(least(l.done_verified / l.target_value, 1)) filter (where l.target_value > 0), 4)
    from l;
$$;

comment on function ifc.quarter_progress(uuid, date, date) is 'Plan progress of a cluster over plan lines whose month lies in [from, to]: the average of achieved / target per line, capped at 1 (lines with a zero target are left out), for all achievements and for verified ones only. Security invoker.';

create function chc.centre_history(p_centre_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with c as (
    select x.id from chc.centres x where x.id = p_centre_id and authz.can('chc.centre.read', x.district_id, x.geo_path)
  ),
  items as (
    select 'centre'::text as t, 'chc.centres'::text as entity, c.id from c
    union all select 'equipment', 'chc.equipment', e.id from chc.equipment e join c on e.centre_id = c.id
    union all select 'rate', 'chc.rate_cards', r.id from chc.rate_cards r join c on r.centre_id = c.id
    union all select 'hire', 'chc.bookings', b.id from chc.bookings b join c on b.centre_id = c.id
    union all select 'maintenance', 'chc.maintenance', m.id from chc.maintenance m join c on m.centre_id = c.id
  ),
  ev as (
    select i.t, i.id, e.at, e.action, e.after, e.actor_user_id, e.entity_type, e.entity_id
      from items i
      join audit.events e on e.entity_type = i.entity and e.entity_id = i.id::text
     where e.action in ('insert', 'update')
  ),
  typed as (
    select ev.*,
           case when ev.action = 'insert' then 'created'
                when ev.after ? 'deleted_at' and ev.after ->> 'deleted_at' is not null then 'removed'
                when ev.after ->> 'trust_level' = 'verified' then 'verified'
                else 'edited' end as kind
      from ev
  )
  select t.t, t.id, t.at, t.kind,
         case when t.kind = 'edited'
              then array(select k from jsonb_object_keys(t.after) k
                          where k not in ('trust_level', 'verified_by', 'verified_at', 'geo_path', 'deleted_at', 'geo_unit_id')
                          order by k)
              else '{}'::text[] end,
         case when t.kind = 'removed' then
           (select n.after ->> 'reason' from audit.events n
             where n.action = 'chc_entry_removed' and n.entity_type = t.entity_type and n.entity_id = t.entity_id
             order by n.at desc limit 1) end,
         case when t.actor_user_id = auth.uid() or authz.can_read_profile(t.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = t.actor_user_id) end
    from typed t
   order by t.at desc, t.action desc
   limit 300;
$$;

comment on function chc.centre_history(uuid) is 'Security definer (audit.events has no user grants). Events of one centre the caller holds chc.centre.read for, and of its equipment, rate cards, hires and maintenance entries: created, edited (changed column names only, never values), verified, removed (with the reason). Actor names only when the caller may read the profile or is the actor. Latest 300.';

create function ifc.cluster_history(p_cluster_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with c as (
    select x.id from ifc.clusters x where x.id = p_cluster_id and authz.can('ifc.cluster.read', x.district_id, x.geo_path)
  ),
  items as (
    select 'cluster'::text as t, 'ifc.clusters'::text as entity, c.id from c
    union all select 'area', 'ifc.cluster_areas', a.id from ifc.cluster_areas a join c on a.cluster_id = c.id
    union all select 'plan_line', 'ifc.plan_lines', p.id from ifc.plan_lines p join c on p.cluster_id = c.id
    union all select 'achievement', 'ifc.achievements', a.id from ifc.achievements a join c on a.cluster_id = c.id
    union all select 'lsc', 'ifc.lscs', l.id from ifc.lscs l join c on l.cluster_id = c.id
    union all select 'lsc_service', 'ifc.lsc_services', s.id from ifc.lsc_services s join c on s.cluster_id = c.id
  ),
  ev as (
    select i.t, i.id, e.at, e.action, e.after, e.actor_user_id, e.entity_type, e.entity_id
      from items i
      join audit.events e on e.entity_type = i.entity and e.entity_id = i.id::text
     where e.action in ('insert', 'update')
  ),
  typed as (
    select ev.*,
           case when ev.action = 'insert' then 'created'
                when ev.after ? 'deleted_at' and ev.after ->> 'deleted_at' is not null then 'removed'
                when ev.after ->> 'trust_level' = 'verified' then 'verified'
                else 'edited' end as kind
      from ev
  )
  select t.t, t.id, t.at, t.kind,
         case when t.kind = 'edited'
              then array(select k from jsonb_object_keys(t.after) k
                          where k not in ('trust_level', 'verified_by', 'verified_at', 'geo_path', 'deleted_at', 'geo_unit_id', 'cluster_id')
                          order by k)
              else '{}'::text[] end,
         case when t.kind = 'removed' then
           (select n.after ->> 'reason' from audit.events n
             where n.action = 'ifc_entry_removed' and n.entity_type = t.entity_type and n.entity_id = t.entity_id
             order by n.at desc limit 1) end,
         case when t.actor_user_id = auth.uid() or authz.can_read_profile(t.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = t.actor_user_id) end
    from typed t
   order by t.at desc, t.action desc
   limit 300;
$$;

comment on function ifc.cluster_history(uuid) is 'Security definer (audit.events has no user grants). Events of one cluster the caller holds ifc.cluster.read for, and of its areas, plan lines, achievements, LSC and service entries: created, edited (column names only), verified, removed (with the reason). Actor names only when the caller may read the profile or is the actor. Latest 300.';

revoke execute on function chc.district_id(text), ifc.district_id(text), ifc.quarter_progress(uuid, date, date),
  chc.centre_history(uuid), ifc.cluster_history(uuid) from public;
grant execute on function chc.district_id(text), ifc.district_id(text), ifc.quarter_progress(uuid, date, date),
  chc.centre_history(uuid), ifc.cluster_history(uuid) to authenticated, service_role;

-- =============================================================================================
-- CHC
-- =============================================================================================
create function portal.chc_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  t as (
    select (now() at time zone 'Asia/Kolkata')::date as today
  ),
  p as (
    select t.today, date_trunc('month', t.today)::date as month_start,
           make_date(extract(year from t.today)::int - (extract(month from t.today) < 4)::int, 4, 1) as fy_start
      from t
  ),
  live as (
    select c.* from chc.centres c join d on c.district_id = d.id where c.deleted_at is null
  ),
  eq as (
    select e.* from chc.equipment e join live c on c.id = e.centre_id where e.deleted_at is null
  ),
  hires as (
    select b.* from chc.bookings b join live c on c.id = b.centre_id where b.deleted_at is null and b.status = 'completed'
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'period', jsonb_build_object('today', p.today, 'month_start', p.month_start, 'fy_start', p.fy_start),
    'centres', (select jsonb_build_object(
        'total', count(*),
        'proposed', count(*) filter (where status = 'proposed'),
        'operational', count(*) filter (where status = 'operational'),
        'not_operational', count(*) filter (where status = 'not_operational'),
        'closed', count(*) filter (where status = 'closed'),
        'verified', count(*) filter (where trust_level = 'verified')) from live),
    'equipment', (select jsonb_build_object(
        'total', count(*), 'working', count(*) filter (where is_working), 'not_working', count(*) filter (where not is_working)) from eq),
    'not_working_reasons', coalesce((
        select jsonb_agg(jsonb_build_object('reason', r.reason, 'n', r.n) order by r.n desc, r.reason)
          from (select eq.not_working_reason as reason, count(*) as n from eq where not eq.is_working group by 1) r), '[]'::jsonb),
    'hires', jsonb_build_object(
        'month', (select jsonb_build_object('count', count(*), 'charges', coalesce(sum(charges), 0), 'revenue', coalesce(sum(amount_received), 0))
                    from hires where hire_date between p.month_start and p.today),
        'year', (select jsonb_build_object('count', count(*), 'charges', coalesce(sum(charges), 0), 'revenue', coalesce(sum(amount_received), 0))
                   from hires where hire_date between p.fy_start and p.today)),
    'by_mandal', coalesce((
        select jsonb_agg(jsonb_build_object('mandal_id', m.mandal_id, 'name_en', m.name_en, 'name_te', m.name_te, 'centres', m.centres,
                                            'equipment', m.equipment, 'working', m.working) order by m.name_en)
          from (select g.id as mandal_id, g.name_en, g.name_te, count(distinct c.id) as centres,
                       count(e.id) as equipment, count(e.id) filter (where e.is_working) as working
                  from live c
                  join geo.geo_units g on g.district_id = c.district_id and g.level = 'mandal' and c.geo_path operator(extensions.<@) g.path
                  left join eq e on e.centre_id = c.id
                 group by g.id, g.name_en, g.name_te) m), '[]'::jsonb),
    'can', jsonb_build_object(
        'create_district', authz.can('chc.centre.create', d.id, null),
        'update_district', authz.can('chc.centre.update', d.id, null),
        'verify_district', authz.can('chc.centre.verify', d.id, null))
  )
    from d, p;
$$;

comment on function portal.chc_overview(text) is 'CHC overview of a district (security invoker; rows the caller can see): centres by status, equipment working / not working with reasons, completed hires with charges and revenue this month and this financial year (IST), centres per mandal and district-wide can flags. null = district not visible.';

create function portal.chc_centres(p_district_code text, p_id uuid)
returns table (id uuid, name_en text, name_te text, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text,
               mandal_id uuid, mandal_name_en text, mandal_name_te text, managed_by_kind text, managed_by_institution_id uuid,
               opened_on date, committee_formed_on date, committee_size smallint, committee_note text, status text, notes text,
               equipment_total bigint, equipment_working bigint, hires_month bigint, revenue_month numeric, revenue_year numeric,
               trust_level text, verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with p as (
    select (now() at time zone 'Asia/Kolkata')::date as today
  )
  select c.id, c.name_en, c.name_te, c.geo_unit_id, g.level, g.name_en, g.name_te, m.id, m.name_en, m.name_te,
         c.managed_by_kind, c.managed_by_institution_id, c.opened_on, c.committee_formed_on, c.committee_size, c.committee_note,
         c.status, c.notes,
         (select count(*) from chc.equipment e where e.centre_id = c.id and e.deleted_at is null),
         (select count(*) from chc.equipment e where e.centre_id = c.id and e.deleted_at is null and e.is_working),
         (select count(*) from chc.bookings b where b.centre_id = c.id and b.deleted_at is null and b.status = 'completed'
             and b.hire_date between date_trunc('month', p.today)::date and p.today),
         (select coalesce(sum(b.amount_received), 0) from chc.bookings b where b.centre_id = c.id and b.deleted_at is null
             and b.status = 'completed' and b.hire_date between date_trunc('month', p.today)::date and p.today),
         (select coalesce(sum(b.amount_received), 0) from chc.bookings b where b.centre_id = c.id and b.deleted_at is null
             and b.status = 'completed'
             and b.hire_date between make_date(extract(year from p.today)::int - (extract(month from p.today) < 4)::int, 4, 1) and p.today),
         c.trust_level::text, c.verified_at, vb.full_name, coalesce(c.updated_by, c.created_by) = auth.uid(), c.row_version,
         c.created_at, c.updated_at, ub.full_name
    from chc.centres c
    join core.districts d on d.id = c.district_id
    cross join p
    left join geo.geo_units g on g.id = c.geo_unit_id
    left join geo.geo_units m on m.district_id = c.district_id and m.level = 'mandal' and c.geo_path operator(extensions.<@) m.path
    left join iam.profiles vb on vb.id = c.verified_by
    left join iam.profiles ub on ub.id = c.updated_by
   where d.code = p_district_code and d.deleted_at is null and c.deleted_at is null
     and (p_id is null or c.id = p_id)
   order by m.name_en nulls last, c.name_en;
$$;

comment on function portal.chc_centres(text, uuid) is 'Centres of a district the caller can see (id null = all, else one) with place and mandal names, equipment counts, completed hires this month, revenue this month and this financial year, and trust. Security invoker.';

create function portal.chc_equipment(p_district_code text, p_centre_id uuid)
returns table (id uuid, centre_id uuid, equipment_type text, label text, make text, model text, specification text,
               registration_no text, purchase_value numeric, purchased_on date, condition text, is_working boolean,
               not_working_reason text, not_working_note text, unit_id uuid, hires_total bigint, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.id, e.centre_id, e.equipment_type, e.label, e.make, e.model, e.specification, e.registration_no, e.purchase_value,
         e.purchased_on, e.condition, e.is_working, e.not_working_reason, e.not_working_note, e.unit_id,
         (select count(*) from chc.bookings b where b.equipment_id = e.id and b.deleted_at is null and b.status = 'completed'),
         e.trust_level::text, e.verified_at, vb.full_name, coalesce(e.updated_by, e.created_by) = auth.uid(), e.row_version,
         e.updated_at, ub.full_name
    from chc.equipment e
    join core.districts d on d.id = e.district_id
    left join iam.profiles vb on vb.id = e.verified_by
    left join iam.profiles ub on ub.id = e.updated_by
   where d.code = p_district_code and e.centre_id = p_centre_id and e.deleted_at is null
   order by e.is_working, e.equipment_type, e.label;
$$;

comment on function portal.chc_equipment(text, uuid) is 'Equipment of one centre (live rows, not working first). Security invoker.';

create function portal.chc_rates(p_district_code text, p_centre_id uuid)
returns table (id uuid, centre_id uuid, equipment_type text, charge_unit text, rate numeric, market_rate numeric,
               effective_from date, effective_to date, approved_note text, in_force boolean, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.id, r.centre_id, r.equipment_type, r.charge_unit, r.rate, r.market_rate, r.effective_from, r.effective_to, r.approved_note,
         (now() at time zone 'Asia/Kolkata')::date between r.effective_from and coalesce(r.effective_to, 'infinity'::date),
         r.trust_level::text, r.verified_at, vb.full_name, coalesce(r.updated_by, r.created_by) = auth.uid(), r.row_version,
         r.updated_at, ub.full_name
    from chc.rate_cards r
    join core.districts d on d.id = r.district_id
    left join iam.profiles vb on vb.id = r.verified_by
    left join iam.profiles ub on ub.id = r.updated_by
   where d.code = p_district_code and r.centre_id = p_centre_id and r.deleted_at is null
   order by r.equipment_type, r.charge_unit, r.effective_from desc;
$$;

comment on function portal.chc_rates(text, uuid) is 'Rate card of one centre (live rows) with whether each rate is in force today (IST). Security invoker.';

create function portal.chc_hires(p_district_code text, p_centre_id uuid)
returns table (id uuid, centre_id uuid, equipment_id uuid, equipment_label text, equipment_type text, hire_date date,
               quantity numeric, charge_unit text, rate numeric, charges numeric, amount_received numeric, requester_name text,
               requester_village_id uuid, village_name_en text, village_name_te text, status text, notes text, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select b.id, b.centre_id, b.equipment_id, e.label, e.equipment_type, b.hire_date, b.quantity, b.charge_unit, b.rate, b.charges,
         b.amount_received, b.requester_name, b.requester_village_id, v.name_en, v.name_te, b.status, b.notes, b.trust_level::text,
         b.verified_at, vb.full_name, coalesce(b.updated_by, b.created_by) = auth.uid(), b.row_version, b.updated_at, ub.full_name
    from chc.bookings b
    join core.districts d on d.id = b.district_id
    left join chc.equipment e on e.id = b.equipment_id
    left join geo.geo_units v on v.id = b.requester_village_id
    left join iam.profiles vb on vb.id = b.verified_by
    left join iam.profiles ub on ub.id = b.updated_by
   where d.code = p_district_code and b.centre_id = p_centre_id and b.deleted_at is null
   order by b.hire_date desc, b.created_at desc;
$$;

comment on function portal.chc_hires(text, uuid) is 'Hire log of one centre (live rows, newest first) with the implement and the hirer''s village. No phone numbers exist. Security invoker.';

create function portal.chc_maintenance(p_district_code text, p_centre_id uuid)
returns table (id uuid, centre_id uuid, equipment_id uuid, equipment_label text, kind text, started_on date, completed_on date,
               downtime_days numeric, cost numeric, description text, done_by text, trust_level text, verified_at timestamptz,
               verified_by_name text, last_changed_by_me boolean, row_version integer, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.id, m.centre_id, m.equipment_id, e.label, m.kind, m.started_on, m.completed_on, m.downtime_days, m.cost, m.description,
         m.done_by, m.trust_level::text, m.verified_at, vb.full_name, coalesce(m.updated_by, m.created_by) = auth.uid(),
         m.row_version, m.updated_at, ub.full_name
    from chc.maintenance m
    join core.districts d on d.id = m.district_id
    left join chc.equipment e on e.id = m.equipment_id
    left join iam.profiles vb on vb.id = m.verified_by
    left join iam.profiles ub on ub.id = m.updated_by
   where d.code = p_district_code and m.centre_id = p_centre_id and m.deleted_at is null
   order by m.started_on desc, m.created_at desc;
$$;

comment on function portal.chc_maintenance(text, uuid) is 'Service and repair log of one centre (live rows, newest first). Security invoker.';

create function portal.chc_save_centre(
  p_district_code text, p_id uuid, p_row_version integer, p_name_en text, p_name_te text, p_geo_unit_id uuid,
  p_managed_by_kind text, p_opened_on date, p_committee_formed_on date, p_committee_size integer, p_committee_note text,
  p_status text, p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_old      record;
begin
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'chc: the English centre name is required';
  end if;
  if p_status is null or p_status not in ('proposed', 'operational', 'not_operational', 'closed') then
    raise exception using errcode = '22023', message = 'chc: unknown centre status';
  end if;
  if p_managed_by_kind is not null and p_managed_by_kind not in ('fpo', 'vo', 'ms', 'other') then
    raise exception using errcode = '22023', message = 'chc: unknown managing institution kind';
  end if;
  if p_geo_unit_id is null or not exists (
       select 1 from geo.geo_units g
        where g.id = p_geo_unit_id and g.district_id = v_district and g.level in ('mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'chc: the location must be a current mandal or village of this district in your scope';
  end if;
  if p_opened_on > v_today or p_committee_formed_on > v_today then
    raise exception using errcode = '22023', message = 'chc: a date is in the future';
  end if;

  if p_id is null then
    return query
      insert into chc.centres as c (district_id, geo_unit_id, name_en, name_te, managed_by_kind, opened_on, committee_formed_on,
                                    committee_size, committee_note, status, notes)
      values (v_district, p_geo_unit_id, btrim(p_name_en), nullif(btrim(p_name_te), ''), p_managed_by_kind, p_opened_on,
              p_committee_formed_on, p_committee_size, nullif(btrim(p_committee_note), ''), p_status, nullif(btrim(p_notes), ''))
      returning c.id;
    return;
  end if;

  select c.row_version, c.district_id into v_old from chc.centres c where c.id = p_id and c.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'chc: centre not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'chc: someone else changed this entry; reload it';
  end if;
  return query
    update chc.centres as c
       set name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), geo_unit_id = p_geo_unit_id,
           managed_by_kind = p_managed_by_kind, opened_on = p_opened_on, committee_formed_on = p_committee_formed_on,
           committee_size = p_committee_size, committee_note = nullif(btrim(p_committee_note), ''), status = p_status,
           notes = nullif(btrim(p_notes), '')
     where c.id = p_id
    returning c.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this centre';
  end if;
end;
$$;

comment on function portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text) is 'Registers (id null) or changes a centre. The location must be a current mandal or village of the district that the caller reaches; dates not in the future; row_version mismatch = 40001. Any change puts the centre back to reported. Security invoker.';

-- Shared check for child rows: the centre exists in this district and the caller can see it.
create function chc.live_centre(p_district uuid, p_centre_id uuid)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not exists (select 1 from chc.centres c where c.id = p_centre_id and c.district_id = p_district and c.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'chc: centre not found in your scope';
  end if;
end;
$$;

comment on function chc.live_centre(uuid, uuid) is 'Raises P0002 unless the centre is a live centre of the district visible to the caller (security invoker).';

create function portal.chc_save_equipment(
  p_district_code text, p_id uuid, p_row_version integer, p_centre_id uuid, p_equipment_type text, p_label text, p_make text,
  p_model text, p_specification text, p_registration_no text, p_purchase_value numeric, p_purchased_on date, p_condition text,
  p_is_working boolean, p_not_working_reason text, p_not_working_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_working  boolean := coalesce(p_is_working, true);
  v_reason   text := case when coalesce(p_is_working, true) then null else nullif(btrim(p_not_working_reason), '') end;
  v_note     text := case when coalesce(p_is_working, true) then null else nullif(btrim(p_not_working_note), '') end;
  v_old      record;
begin
  perform chc.live_centre(v_district, p_centre_id);
  if p_equipment_type is null or p_equipment_type !~ '^[a-z][a-z0-9_]{1,39}$' then
    raise exception using errcode = '22023', message = 'chc: unknown equipment type';
  end if;
  if nullif(btrim(p_label), '') is null then
    raise exception using errcode = '22023', message = 'chc: the equipment label is required';
  end if;
  if not v_working and (v_reason is null or v_reason !~ '^[a-z][a-z0-9_]{1,39}$') then
    raise exception using errcode = '22023', message = 'chc: say why the implement is not working';
  end if;
  if p_purchased_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'chc: a date is in the future';
  end if;

  if p_id is null then
    return query
      insert into chc.equipment as e (centre_id, district_id, equipment_type, label, make, model, specification, registration_no,
                                      purchase_value, purchased_on, condition, is_working, not_working_reason, not_working_note)
      values (p_centre_id, v_district, p_equipment_type, btrim(p_label), nullif(btrim(p_make), ''), nullif(btrim(p_model), ''),
              nullif(btrim(p_specification), ''), upper(nullif(btrim(p_registration_no), '')), p_purchase_value, p_purchased_on,
              p_condition, v_working, v_reason, v_note)
      returning e.id;
    return;
  end if;

  select e.row_version, e.centre_id into v_old from chc.equipment e where e.id = p_id and e.deleted_at is null and e.district_id = v_district;
  if not found or v_old.centre_id <> p_centre_id then
    raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'chc: someone else changed this entry; reload it';
  end if;
  return query
    update chc.equipment as e
       set equipment_type = p_equipment_type, label = btrim(p_label), make = nullif(btrim(p_make), ''), model = nullif(btrim(p_model), ''),
           specification = nullif(btrim(p_specification), ''), registration_no = upper(nullif(btrim(p_registration_no), '')),
           purchase_value = p_purchase_value, purchased_on = p_purchased_on, condition = p_condition, is_working = v_working,
           not_working_reason = v_reason, not_working_note = v_note
     where e.id = p_id
    returning e.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.chc_save_equipment(text, uuid, integer, uuid, text, text, text, text, text, text, numeric, date, text, boolean, text, text) is 'Adds (id null) or changes an implement of a centre. Not working needs a reason; working clears it. row_version mismatch = 40001. Security invoker.';

create function portal.chc_save_rate(
  p_district_code text, p_id uuid, p_row_version integer, p_centre_id uuid, p_equipment_type text, p_charge_unit text,
  p_rate numeric, p_market_rate numeric, p_effective_from date, p_effective_to date, p_approved_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_old      record;
  v_id       uuid;
begin
  perform chc.live_centre(v_district, p_centre_id);
  if p_equipment_type is null or p_equipment_type !~ '^[a-z][a-z0-9_]{1,39}$' then
    raise exception using errcode = '22023', message = 'chc: unknown equipment type';
  end if;
  if p_charge_unit is null or p_charge_unit not in ('hour', 'acre', 'day', 'trip') then
    raise exception using errcode = '22023', message = 'chc: unknown charge unit';
  end if;
  if p_rate is null or p_rate <= 0 or p_effective_from is null then
    raise exception using errcode = '22023', message = 'chc: the rate and its start date are required';
  end if;
  if p_effective_to is not null and p_effective_to < p_effective_from then
    raise exception using errcode = '22023', message = 'chc: the rate ends before it starts';
  end if;

  if p_id is not null then
    select r.row_version, r.centre_id into v_old from chc.rate_cards r where r.id = p_id and r.deleted_at is null and r.district_id = v_district;
    if not found or v_old.centre_id <> p_centre_id then
      raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
    end if;
    if p_row_version is not null and v_old.row_version <> p_row_version then
      raise exception using errcode = '40001', message = 'chc: someone else changed this entry; reload it';
    end if;
  else
    -- A new rate replaces the open-ended rate of the same type and unit that started earlier.
    update chc.rate_cards r
       set effective_to = p_effective_from - 1
     where r.centre_id = p_centre_id and r.equipment_type = p_equipment_type and r.charge_unit = p_charge_unit
       and r.deleted_at is null and r.effective_to is null and r.effective_from < p_effective_from;
  end if;

  if exists (select 1 from chc.rate_cards r
              where r.centre_id = p_centre_id and r.equipment_type = p_equipment_type and r.charge_unit = p_charge_unit
                and r.deleted_at is null and (p_id is null or r.id <> p_id)
                and daterange(r.effective_from, r.effective_to, '[]') && daterange(p_effective_from, p_effective_to, '[]')) then
    raise exception using errcode = '22023', message = 'chc: the rate period overlaps another rate for this equipment type and unit';
  end if;

  if p_id is null then
    insert into chc.rate_cards as r (centre_id, district_id, equipment_type, charge_unit, rate, market_rate, effective_from,
                                     effective_to, approved_note)
    values (p_centre_id, v_district, p_equipment_type, p_charge_unit, p_rate, p_market_rate, p_effective_from, p_effective_to,
            nullif(btrim(p_approved_note), ''))
    returning r.id into v_id;
    return query select v_id;
    return;
  end if;
  return query
    update chc.rate_cards as r
       set equipment_type = p_equipment_type, charge_unit = p_charge_unit, rate = p_rate, market_rate = p_market_rate,
           effective_from = p_effective_from, effective_to = p_effective_to, approved_note = nullif(btrim(p_approved_note), '')
     where r.id = p_id
    returning r.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.chc_save_rate(text, uuid, integer, uuid, text, text, numeric, numeric, date, date, text) is 'Adds or changes a rate of a centre. A new rate closes the open-ended earlier rate of the same equipment type and unit (the day before it starts); periods may not overlap otherwise. Security invoker.';

create function portal.chc_save_hire(
  p_district_code text, p_id uuid, p_row_version integer, p_centre_id uuid, p_equipment_id uuid, p_hire_date date,
  p_quantity numeric, p_charge_unit text, p_rate numeric, p_charges numeric, p_amount_received numeric, p_requester_name text,
  p_requester_village_id uuid, p_status text, p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_type     text;
  v_rate     numeric := p_rate;
  v_charges  numeric := p_charges;
  v_old      record;
begin
  perform chc.live_centre(v_district, p_centre_id);
  select e.equipment_type into v_type from chc.equipment e
   where e.id = p_equipment_id and e.centre_id = p_centre_id and e.deleted_at is null;
  if v_type is null and (p_id is null or not exists (select 1 from chc.bookings b where b.id = p_id and b.equipment_id = p_equipment_id)) then
    raise exception using errcode = '22023', message = 'chc: choose an implement of this centre';
  end if;
  if p_hire_date is null or p_hire_date > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'chc: the hire date is required and not in the future';
  end if;
  if p_quantity is null or p_quantity <= 0 or p_charge_unit is null or p_charge_unit not in ('hour', 'acre', 'day', 'trip') then
    raise exception using errcode = '22023', message = 'chc: the quantity and its unit are required';
  end if;
  if coalesce(p_status, 'completed') not in ('completed', 'cancelled') then
    raise exception using errcode = '22023', message = 'chc: unknown hire status';
  end if;
  if p_requester_village_id is not null and not exists (
       select 1 from geo.geo_units g where g.id = p_requester_village_id and g.district_id = v_district and g.level = 'village'
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'chc: the village must be a current village of this district';
  end if;
  if v_rate is null and v_type is not null then
    select r.rate into v_rate from chc.rate_cards r
     where r.centre_id = p_centre_id and r.equipment_type = v_type and r.charge_unit = p_charge_unit and r.deleted_at is null
       and p_hire_date between r.effective_from and coalesce(r.effective_to, 'infinity'::date)
     order by r.effective_from desc limit 1;
  end if;
  if v_charges is null then
    if v_rate is null then
      raise exception using errcode = '22023', message = 'chc: enter the charges (no rate in force for this implement and unit)';
    end if;
    v_charges := round(p_quantity * v_rate, 2);
  end if;
  if v_charges < 0 or coalesce(p_amount_received, 0) < 0 then
    raise exception using errcode = '22023', message = 'chc: amounts cannot be negative';
  end if;

  if p_id is null then
    return query
      insert into chc.bookings as b (centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, rate, charges,
                                     amount_received, requester_name, requester_village_id, status, notes)
      values (p_centre_id, p_equipment_id, v_district, p_hire_date, p_quantity, p_charge_unit, v_rate, v_charges,
              coalesce(p_amount_received, 0), nullif(btrim(p_requester_name), ''), p_requester_village_id,
              coalesce(p_status, 'completed'), nullif(btrim(p_notes), ''))
      returning b.id;
    return;
  end if;

  select b.row_version, b.centre_id into v_old from chc.bookings b where b.id = p_id and b.deleted_at is null and b.district_id = v_district;
  if not found or v_old.centre_id <> p_centre_id then
    raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'chc: someone else changed this entry; reload it';
  end if;
  return query
    update chc.bookings as b
       set equipment_id = p_equipment_id, hire_date = p_hire_date, quantity = p_quantity, charge_unit = p_charge_unit, rate = v_rate,
           charges = v_charges, amount_received = coalesce(p_amount_received, 0), requester_name = nullif(btrim(p_requester_name), ''),
           requester_village_id = p_requester_village_id, status = coalesce(p_status, 'completed'), notes = nullif(btrim(p_notes), '')
     where b.id = p_id
    returning b.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.chc_save_hire(text, uuid, integer, uuid, uuid, date, numeric, text, numeric, numeric, numeric, text, uuid, text, text) is 'Adds or changes a hire log entry: implement of the same centre, date not in the future, quantity + unit; the rate in force is used when none is entered and charges default to quantity x rate. Hirer: name and LGD village only. Security invoker.';

create function portal.chc_save_maintenance(
  p_district_code text, p_id uuid, p_row_version integer, p_centre_id uuid, p_equipment_id uuid, p_kind text,
  p_started_on date, p_completed_on date, p_downtime_days numeric, p_cost numeric, p_description text, p_done_by text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_down     numeric := coalesce(p_downtime_days, (p_completed_on - p_started_on)::numeric);
  v_old      record;
begin
  perform chc.live_centre(v_district, p_centre_id);
  if not exists (select 1 from chc.equipment e where e.id = p_equipment_id and e.centre_id = p_centre_id) then
    raise exception using errcode = '22023', message = 'chc: choose an implement of this centre';
  end if;
  if p_kind is null or p_kind not in ('service', 'repair') then
    raise exception using errcode = '22023', message = 'chc: unknown maintenance kind';
  end if;
  if p_started_on is null or p_started_on > v_today or p_completed_on > v_today then
    raise exception using errcode = '22023', message = 'chc: a date is in the future';
  end if;
  if p_completed_on is not null and p_completed_on < p_started_on then
    raise exception using errcode = '22023', message = 'chc: the work ends before it starts';
  end if;
  if nullif(btrim(p_description), '') is null then
    raise exception using errcode = '22023', message = 'chc: describe the work';
  end if;

  if p_id is null then
    return query
      insert into chc.maintenance as m (centre_id, equipment_id, district_id, kind, started_on, completed_on, downtime_days, cost,
                                        description, done_by)
      values (p_centre_id, p_equipment_id, v_district, p_kind, p_started_on, p_completed_on, v_down, p_cost, btrim(p_description),
              nullif(btrim(p_done_by), ''))
      returning m.id;
    return;
  end if;

  select m.row_version, m.centre_id into v_old from chc.maintenance m where m.id = p_id and m.deleted_at is null and m.district_id = v_district;
  if not found or v_old.centre_id <> p_centre_id then
    raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'chc: someone else changed this entry; reload it';
  end if;
  return query
    update chc.maintenance as m
       set equipment_id = p_equipment_id, kind = p_kind, started_on = p_started_on, completed_on = p_completed_on,
           downtime_days = v_down, cost = p_cost, description = btrim(p_description), done_by = nullif(btrim(p_done_by), '')
     where m.id = p_id
    returning m.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.chc_save_maintenance(text, uuid, integer, uuid, uuid, text, date, date, numeric, numeric, text, text) is 'Adds or changes a service / repair entry of an implement of the centre; downtime defaults to completed - started. Security invoker.';

create function portal.chc_verify(p_district_code text, p_item_type text, p_id uuid)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_row      record;
begin
  if p_item_type is null or p_item_type not in ('centre', 'equipment', 'rate', 'hire', 'maintenance') then
    raise exception using errcode = '22023', message = 'chc: unknown entry type';
  end if;
  select x.district_id, x.geo_path, x.trust_level into v_row
    from (select 'centre'::text as t, c.id, c.district_id, c.geo_path, c.trust_level::text, c.deleted_at from chc.centres c
          union all select 'equipment', e.id, e.district_id, e.geo_path, e.trust_level::text, e.deleted_at from chc.equipment e
          union all select 'rate', r.id, r.district_id, r.geo_path, r.trust_level::text, r.deleted_at from chc.rate_cards r
          union all select 'hire', b.id, b.district_id, b.geo_path, b.trust_level::text, b.deleted_at from chc.bookings b
          union all select 'maintenance', m.id, m.district_id, m.geo_path, m.trust_level::text, m.deleted_at from chc.maintenance m) x
   where x.t = p_item_type and x.id = p_id and x.deleted_at is null and x.district_id = v_district;
  if not found then
    raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
  end if;
  if not authz.can('chc.centre.verify', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'chc: verifying needs chc.centre.verify';
  end if;
  if v_row.trust_level <> 'reported' then
    raise exception using errcode = '22023', message = 'trust: only a reported entry can be verified';
  end if;
  case p_item_type
    when 'centre' then update chc.centres set trust_level = 'verified' where id = p_id;
    when 'equipment' then update chc.equipment set trust_level = 'verified' where id = p_id;
    when 'rate' then update chc.rate_cards set trust_level = 'verified' where id = p_id;
    when 'hire' then update chc.bookings set trust_level = 'verified' where id = p_id;
    else update chc.maintenance set trust_level = 'verified' where id = p_id;
  end case;
  return 'verified';
end;
$$;

comment on function portal.chc_verify(text, text, uuid) is 'Verifies one reported CHC entry (centre, equipment, rate, hire, maintenance): chc.centre.verify over the row (42501), status reported (22023); the trust guard refuses verifying your own last change. Security invoker.';

create function portal.chc_remove(p_district_code text, p_item_type text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
  v_row      record;
begin
  if p_item_type is null or p_item_type not in ('equipment', 'rate', 'hire', 'maintenance') then
    raise exception using errcode = '22023', message = 'chc: this entry type cannot be removed';
  end if;
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'chc: a reason (up to 500 characters) is required';
  end if;
  select x.district_id, x.geo_path, x.entity into v_row
    from (select 'equipment'::text as t, 'chc.equipment'::text as entity, e.id, e.district_id, e.geo_path, e.deleted_at from chc.equipment e
          union all select 'rate', 'chc.rate_cards', r.id, r.district_id, r.geo_path, r.deleted_at from chc.rate_cards r
          union all select 'hire', 'chc.bookings', b.id, b.district_id, b.geo_path, b.deleted_at from chc.bookings b
          union all select 'maintenance', 'chc.maintenance', m.id, m.district_id, m.geo_path, m.deleted_at from chc.maintenance m) x
   where x.t = p_item_type and x.id = p_id and x.deleted_at is null and x.district_id = v_district;
  if not found then
    raise exception using errcode = 'P0002', message = 'chc: entry not found in your scope';
  end if;
  if not authz.can('chc.centre.update', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'chc: removing needs chc.centre.update';
  end if;
  case p_item_type
    when 'equipment' then update chc.equipment set deleted_at = now() where id = p_id;
    when 'rate' then update chc.rate_cards set deleted_at = now() where id = p_id;
    when 'hire' then update chc.bookings set deleted_at = now() where id = p_id;
    else update chc.maintenance set deleted_at = now() where id = p_id;
  end case;
  perform audit.log_event('chc_entry_removed', v_row.entity, p_id::text, v_district, jsonb_build_object('reason', v_reason));
  return true;
end;
$$;

comment on function portal.chc_remove(text, text, uuid, text) is 'Soft-deletes a wrong equipment, rate, hire or maintenance entry (chc.centre.update) with a reason written to the audit log (chc_entry_removed). Centres are closed by status instead. Security invoker.';

create function portal.chc_history(p_district_code text, p_centre_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.* from chc.centre_history(p_centre_id) h
   where exists (select 1 from chc.centres c join core.districts d on d.id = c.district_id
                  where c.id = p_centre_id and d.code = p_district_code);
$$;

comment on function portal.chc_history(text, uuid) is 'History of one centre and its registers from the audit log (wrapper over chc.centre_history; the centre must belong to the district and be visible). Security invoker.';

-- =============================================================================================
-- IFC
-- =============================================================================================
create function portal.ifc_overview(p_district_code text, p_quarter_start date)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  q as (
    select date_trunc('quarter', coalesce(p_quarter_start, (now() at time zone 'Asia/Kolkata')::date))::date as q_start
  ),
  qq as (
    select q.q_start, (q.q_start + interval '3 months' - interval '1 day')::date as q_end from q
  ),
  live as (
    select c.* from ifc.clusters c join d on c.district_id = d.id where c.deleted_at is null
  ),
  lsc as (
    select c.id as cluster_id, l.status from live c
      left join ifc.lscs l on l.cluster_id = c.id and l.deleted_at is null
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'quarter', jsonb_build_object('start', qq.q_start, 'end', qq.q_end),
    'clusters', (select jsonb_build_object(
        'total', count(*), 'phase_i', count(*) filter (where phase = 'I'), 'phase_ii', count(*) filter (where phase = 'II'),
        'target_households', coalesce(sum(target_households), 0), 'covered_households', coalesce(sum(covered_households), 0),
        'with_covered_count', count(covered_households), 'verified', count(*) filter (where trust_level = 'verified')) from live),
    'lsc', (select jsonb_build_object(
        'not_started', count(*) filter (where status is null or status = 'not_started'),
        'premises_identified', count(*) filter (where status = 'premises_identified'),
        'operational', count(*) filter (where status = 'operational')) from lsc),
    'by_mandal', coalesce((
        select jsonb_agg(jsonb_build_object('mandal_id', m.id, 'name_en', m.name_en, 'name_te', m.name_te, 'clusters', m.n,
                                            'phase_i', m.p1, 'phase_ii', m.p2, 'target_households', m.target,
                                            'covered_households', m.covered) order by m.name_en)
          from (select g.id, g.name_en, g.name_te, count(*) as n, count(*) filter (where c.phase = 'I') as p1,
                       count(*) filter (where c.phase = 'II') as p2, coalesce(sum(c.target_households), 0) as target,
                       coalesce(sum(c.covered_households), 0) as covered
                  from live c join geo.geo_units g on g.id = c.geo_unit_id
                 group by g.id, g.name_en, g.name_te) m), '[]'::jsonb),
    'progress', coalesce((
        select jsonb_agg(jsonb_build_object('cluster_id', c.id, 'cluster_code', c.cluster_code, 'name_en', c.name_en, 'name_te', c.name_te,
                                            'phase', c.phase, 'lines', pr.lines, 'progress', pr.progress,
                                            'progress_verified', pr.progress_verified) order by c.cluster_code)
          from live c cross join lateral ifc.quarter_progress(c.id, qq.q_start, qq.q_end) pr), '[]'::jsonb),
    'can', jsonb_build_object(
        'create_district', authz.can('ifc.cluster.create', d.id, null),
        'update_district', authz.can('ifc.cluster.update', d.id, null),
        'verify_district', authz.can('ifc.cluster.verify', d.id, null))
  )
    from d, qq;
$$;

comment on function portal.ifc_overview(text, date) is 'IFC overview of a district (security invoker; rows the caller can see): clusters by phase and per primary mandal with target and covered households, LSCs by status (no LSC = not started), plan vs achievement of the quarter (default: current quarter, IST) per cluster, and can flags. null = district not visible.';

create function portal.ifc_clusters(p_district_code text, p_id uuid)
returns table (id uuid, cluster_code text, name_en text, name_te text, phase text, geo_unit_id uuid, mandal_name_en text,
               mandal_name_te text, linked_fpo_institution_id uuid, target_households integer, covered_households integer,
               covered_as_of date, covered_source text, notes text, areas bigint, lsc_id uuid, lsc_status text,
               quarter_lines bigint, quarter_progress numeric, quarter_progress_verified numeric, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select date_trunc('quarter', (now() at time zone 'Asia/Kolkata')::date)::date as q_start
  )
  select c.id, c.cluster_code, c.name_en, c.name_te, c.phase, c.geo_unit_id, g.name_en, g.name_te, c.linked_fpo_institution_id,
         c.target_households, c.covered_households, c.covered_as_of, c.covered_source, c.notes,
         (select count(*) from ifc.cluster_areas a where a.cluster_id = c.id and a.deleted_at is null),
         l.id, l.status, pr.lines, pr.progress, pr.progress_verified,
         c.trust_level::text, c.verified_at, vb.full_name, coalesce(c.updated_by, c.created_by) = auth.uid(), c.row_version,
         c.created_at, c.updated_at, ub.full_name
    from ifc.clusters c
    join core.districts d on d.id = c.district_id
    cross join q
    left join geo.geo_units g on g.id = c.geo_unit_id
    left join ifc.lscs l on l.cluster_id = c.id and l.deleted_at is null
    left join iam.profiles vb on vb.id = c.verified_by
    left join iam.profiles ub on ub.id = c.updated_by
    cross join lateral ifc.quarter_progress(c.id, q.q_start, (q.q_start + interval '3 months' - interval '1 day')::date) pr
   where d.code = p_district_code and d.deleted_at is null and c.deleted_at is null
     and (p_id is null or c.id = p_id)
   order by c.cluster_code;
$$;

comment on function portal.ifc_clusters(text, uuid) is 'Clusters of a district the caller can see (id null = all, else one) with primary mandal, LSC status, area count, the current quarter''s plan progress and trust. Security invoker.';

create function portal.ifc_areas(p_district_code text, p_cluster_id uuid)
returns table (id uuid, area_unit_id uuid, level text, name_en text, name_te text, parent_name_en text, parent_name_te text,
               trust_level text, created_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select a.id, a.area_unit_id, g.level, g.name_en, g.name_te, pg.name_en, pg.name_te, a.trust_level::text, a.created_at
    from ifc.cluster_areas a
    join core.districts d on d.id = a.district_id
    left join geo.geo_units g on g.id = a.area_unit_id
    left join geo.geo_units pg on pg.id = g.parent_id
   where d.code = p_district_code and a.cluster_id = p_cluster_id and a.deleted_at is null
   order by g.level, pg.name_en nulls first, g.name_en;
$$;

comment on function portal.ifc_areas(text, uuid) is 'Further mandals and villages a cluster covers (live rows) with their names. Security invoker.';

create function portal.ifc_plan(p_district_code text, p_cluster_id uuid, p_from date, p_to date)
returns table (id uuid, cluster_id uuid, activity_en text, activity_te text, category text, funding_source text, period_month date,
               target_value numeric, target_unit text, achieved numeric, achieved_verified numeric, entries bigint, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.cluster_id, p.activity_en, p.activity_te, p.category, p.funding_source, p.period_month, p.target_value, p.target_unit,
         coalesce((select sum(a.value) from ifc.achievements a where a.plan_line_id = p.id and a.deleted_at is null), 0),
         coalesce((select sum(a.value) from ifc.achievements a where a.plan_line_id = p.id and a.deleted_at is null
                     and a.trust_level = 'verified'), 0),
         (select count(*) from ifc.achievements a where a.plan_line_id = p.id and a.deleted_at is null),
         p.trust_level::text, p.verified_at, vb.full_name, coalesce(p.updated_by, p.created_by) = auth.uid(), p.row_version,
         p.updated_at, ub.full_name
    from ifc.plan_lines p
    join core.districts d on d.id = p.district_id
    left join iam.profiles vb on vb.id = p.verified_by
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and p.cluster_id = p_cluster_id and p.deleted_at is null
     and (p_from is null or p.period_month >= date_trunc('month', p_from)::date)
     and (p_to is null or p.period_month <= p_to)
   order by p.category, p.activity_en, p.funding_source nulls first, p.period_month;
$$;

comment on function portal.ifc_plan(text, uuid, date, date) is 'Action plan lines of a cluster whose month lies in [from, to] (null = open), with achieved totals (all and verified only) and entry counts. Security invoker.';

create function portal.ifc_achievements(p_district_code text, p_cluster_id uuid)
returns table (id uuid, plan_line_id uuid, activity_en text, activity_te text, period_month date, target_unit text, achieved_on date,
               value numeric, source_note text, notes text, trust_level text, verified_at timestamptz, verified_by_name text,
               last_changed_by_me boolean, row_version integer, created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select a.id, a.plan_line_id, p.activity_en, p.activity_te, p.period_month, p.target_unit, a.achieved_on, a.value, a.source_note,
         a.notes, a.trust_level::text, a.verified_at, vb.full_name, coalesce(a.updated_by, a.created_by) = auth.uid(), a.row_version,
         a.created_at, a.updated_at, ub.full_name
    from ifc.achievements a
    join core.districts d on d.id = a.district_id
    left join ifc.plan_lines p on p.id = a.plan_line_id
    left join iam.profiles vb on vb.id = a.verified_by
    left join iam.profiles ub on ub.id = a.updated_by
   where d.code = p_district_code and a.cluster_id = p_cluster_id and a.deleted_at is null
   order by a.achieved_on desc, a.created_at desc;
$$;

comment on function portal.ifc_achievements(text, uuid) is 'Achievement entries of a cluster (live rows, newest first) with their plan line, source and trust. Security invoker.';

create function portal.ifc_lsc(p_district_code text, p_cluster_id uuid)
returns table (id uuid, cluster_id uuid, name_en text, name_te text, status text, services text[], location_unit_id uuid,
               location_name_en text, location_name_te text, location_note text, opened_on date, service_entries bigint,
               households_served bigint, trust_level text, verified_at timestamptz, verified_by_name text, last_changed_by_me boolean,
               row_version integer, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.id, l.cluster_id, l.name_en, l.name_te, l.status, l.services, l.location_unit_id, g.name_en, g.name_te, l.location_note,
         l.opened_on,
         (select count(*) from ifc.lsc_services s where s.lsc_id = l.id and s.deleted_at is null),
         (select coalesce(sum(s.households_served), 0) from ifc.lsc_services s where s.lsc_id = l.id and s.deleted_at is null),
         l.trust_level::text, l.verified_at, vb.full_name, coalesce(l.updated_by, l.created_by) = auth.uid(), l.row_version,
         l.updated_at, ub.full_name
    from ifc.lscs l
    join core.districts d on d.id = l.district_id
    left join geo.geo_units g on g.id = l.location_unit_id
    left join iam.profiles vb on vb.id = l.verified_by
    left join iam.profiles ub on ub.id = l.updated_by
   where d.code = p_district_code and l.cluster_id = p_cluster_id and l.deleted_at is null;
$$;

comment on function portal.ifc_lsc(text, uuid) is 'The live LSC of a cluster (zero or one row) with its location and service-log totals. Security invoker.';

create function portal.ifc_lsc_services(p_district_code text, p_cluster_id uuid)
returns table (id uuid, lsc_id uuid, service text, served_on date, households_served integer, value_inr numeric, description text,
               trust_level text, verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.id, s.lsc_id, s.service, s.served_on, s.households_served, s.value_inr, s.description, s.trust_level::text, s.verified_at,
         vb.full_name, coalesce(s.updated_by, s.created_by) = auth.uid(), s.row_version, s.updated_at, ub.full_name
    from ifc.lsc_services s
    join core.districts d on d.id = s.district_id
    left join iam.profiles vb on vb.id = s.verified_by
    left join iam.profiles ub on ub.id = s.updated_by
   where d.code = p_district_code and s.cluster_id = p_cluster_id and s.deleted_at is null
   order by s.served_on desc, s.created_at desc;
$$;

comment on function portal.ifc_lsc_services(text, uuid) is 'Service log of the LSC of a cluster (live rows, newest first). Security invoker.';

create function portal.ifc_save_cluster(
  p_district_code text, p_id uuid, p_row_version integer, p_cluster_code text, p_name_en text, p_name_te text, p_phase text,
  p_geo_unit_id uuid, p_target_households integer, p_covered_households integer, p_covered_as_of date, p_covered_source text,
  p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_source   text := nullif(btrim(p_covered_source), '');
  v_old      record;
begin
  if nullif(btrim(p_cluster_code), '') is null or btrim(p_cluster_code) !~ '^[A-Za-z0-9][A-Za-z0-9/_.-]{0,39}$' then
    raise exception using errcode = '22023', message = 'ifc: the cluster code is required (letters, digits, / _ . -)';
  end if;
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'ifc: the English cluster name is required';
  end if;
  if p_phase is null or p_phase not in ('I', 'II') then
    raise exception using errcode = '22023', message = 'ifc: the phase is I or II';
  end if;
  if p_geo_unit_id is null or not exists (
       select 1 from geo.geo_units g where g.id = p_geo_unit_id and g.district_id = v_district and g.level = 'mandal'
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'ifc: the primary mandal must be a current mandal of this district in your scope';
  end if;
  if p_covered_households is not null and (p_covered_as_of is null or v_source is null) then
    raise exception using errcode = '22023', message = 'ifc: a covered-households count needs its as-of date and source';
  end if;
  if p_covered_as_of > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'ifc: a date is in the future';
  end if;

  if p_id is null then
    return query
      insert into ifc.clusters as c (district_id, geo_unit_id, cluster_code, name_en, name_te, phase, target_households,
                                     covered_households, covered_as_of, covered_source, notes)
      values (v_district, p_geo_unit_id, btrim(p_cluster_code), btrim(p_name_en), nullif(btrim(p_name_te), ''), p_phase,
              p_target_households, p_covered_households, case when p_covered_households is null then null else p_covered_as_of end,
              case when p_covered_households is null then null else v_source end, nullif(btrim(p_notes), ''))
      returning c.id;
    return;
  end if;

  select c.row_version, c.district_id into v_old from ifc.clusters c where c.id = p_id and c.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'ifc: cluster not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'ifc: someone else changed this entry; reload it';
  end if;
  return query
    update ifc.clusters as c
       set cluster_code = btrim(p_cluster_code), name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), phase = p_phase,
           geo_unit_id = p_geo_unit_id, target_households = p_target_households, covered_households = p_covered_households,
           covered_as_of = case when p_covered_households is null then null else p_covered_as_of end,
           covered_source = case when p_covered_households is null then null else v_source end, notes = nullif(btrim(p_notes), '')
     where c.id = p_id
    returning c.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this cluster';
  end if;
end;
$$;

comment on function portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text) is 'Registers (id null) or changes a cluster: code unique per district (23505), phase I/II, a current primary mandal the caller reaches; a covered-households count needs its as-of date and source. Security invoker.';

create function ifc.live_cluster(p_district uuid, p_cluster_id uuid)
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if not exists (select 1 from ifc.clusters c where c.id = p_cluster_id and c.district_id = p_district and c.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'ifc: cluster not found in your scope';
  end if;
end;
$$;

comment on function ifc.live_cluster(uuid, uuid) is 'Raises P0002 unless the cluster is a live cluster of the district visible to the caller (security invoker).';

create function portal.ifc_add_area(p_district_code text, p_cluster_id uuid, p_area_unit_id uuid)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_id       uuid;
begin
  perform ifc.live_cluster(v_district, p_cluster_id);
  if p_area_unit_id is null or not exists (
       select 1 from geo.geo_units g where g.id = p_area_unit_id and g.district_id = v_district and g.level in ('mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'ifc: the area must be a current mandal or village of this district';
  end if;
  insert into ifc.cluster_areas as a (cluster_id, district_id, area_unit_id) values (p_cluster_id, v_district, p_area_unit_id)
  returning a.id into v_id;
  return v_id;
end;
$$;

comment on function portal.ifc_add_area(text, uuid, uuid) is 'Adds a mandal or village (LGD, same district) to the areas a cluster covers; a duplicate = 23505. Security invoker.';

create function portal.ifc_save_plan_line(
  p_district_code text, p_id uuid, p_row_version integer, p_cluster_id uuid, p_activity_en text, p_activity_te text,
  p_category text, p_funding_source text, p_period_month date, p_target_value numeric, p_target_unit text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_month    date := date_trunc('month', p_period_month)::date;
  v_old      record;
begin
  perform ifc.live_cluster(v_district, p_cluster_id);
  if nullif(btrim(p_activity_en), '') is null then
    raise exception using errcode = '22023', message = 'ifc: the English activity name is required';
  end if;
  if p_category is null or p_category !~ '^[a-z][a-z0-9_]{1,39}$' then
    raise exception using errcode = '22023', message = 'ifc: unknown activity category';
  end if;
  if v_month is null or p_target_value is null or p_target_value < 0 then
    raise exception using errcode = '22023', message = 'ifc: the month and a target (0 or more) are required';
  end if;
  if p_target_unit is null or p_target_unit not in ('households', 'number', 'acres', 'tonnes') then
    raise exception using errcode = '22023', message = 'ifc: unknown target unit';
  end if;

  if p_id is null then
    return query
      insert into ifc.plan_lines as p (cluster_id, district_id, activity_en, activity_te, category, funding_source, period_month,
                                       target_value, target_unit)
      values (p_cluster_id, v_district, btrim(p_activity_en), nullif(btrim(p_activity_te), ''), p_category,
              nullif(btrim(p_funding_source), ''), v_month, p_target_value, p_target_unit)
      returning p.id;
    return;
  end if;

  select p.row_version, p.cluster_id into v_old from ifc.plan_lines p where p.id = p_id and p.deleted_at is null and p.district_id = v_district;
  if not found or v_old.cluster_id <> p_cluster_id then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'ifc: someone else changed this entry; reload it';
  end if;
  return query
    update ifc.plan_lines as p
       set activity_en = btrim(p_activity_en), activity_te = nullif(btrim(p_activity_te), ''), category = p_category,
           funding_source = nullif(btrim(p_funding_source), ''), period_month = v_month, target_value = p_target_value,
           target_unit = p_target_unit
     where p.id = p_id
    returning p.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.ifc_save_plan_line(text, uuid, integer, uuid, text, text, text, text, date, numeric, text) is 'Adds or changes an action-plan line (activity x month x funding source, target and unit); a duplicate line = 23505. Security invoker.';

create function portal.ifc_save_achievement(
  p_district_code text, p_id uuid, p_row_version integer, p_plan_line_id uuid, p_achieved_on date, p_value numeric,
  p_source_note text, p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_old      record;
begin
  if not exists (select 1 from ifc.plan_lines p join ifc.clusters c on c.id = p.cluster_id and c.deleted_at is null
                  where p.id = p_plan_line_id and p.district_id = v_district and p.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'ifc: plan line not found in your scope';
  end if;
  if p_achieved_on is null or p_achieved_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'ifc: the date is required and not in the future';
  end if;
  if p_value is null or p_value <= 0 then
    raise exception using errcode = '22023', message = 'ifc: the value must be more than 0';
  end if;
  if nullif(btrim(p_source_note), '') is null then
    raise exception using errcode = '22023', message = 'ifc: say where the figure comes from (source)';
  end if;

  if p_id is null then
    return query
      insert into ifc.achievements as a (plan_line_id, cluster_id, district_id, achieved_on, value, source_note, notes)
      select p_plan_line_id, p.cluster_id, v_district, p_achieved_on, p_value, btrim(p_source_note), nullif(btrim(p_notes), '')
        from ifc.plan_lines p where p.id = p_plan_line_id
      returning a.id;
    return;
  end if;

  select a.row_version, a.plan_line_id into v_old from ifc.achievements a where a.id = p_id and a.deleted_at is null and a.district_id = v_district;
  if not found or v_old.plan_line_id <> p_plan_line_id then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'ifc: someone else changed this entry; reload it';
  end if;
  return query
    update ifc.achievements as a
       set achieved_on = p_achieved_on, value = p_value, source_note = btrim(p_source_note), notes = nullif(btrim(p_notes), '')
     where a.id = p_id
    returning a.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.ifc_save_achievement(text, uuid, integer, uuid, date, numeric, text, text) is 'Adds or changes an achievement against a plan line: date not in the future, value > 0, source required. The plan line is fixed after insert. Security invoker.';

create function portal.ifc_save_lsc(
  p_district_code text, p_id uuid, p_row_version integer, p_cluster_id uuid, p_name_en text, p_name_te text, p_status text,
  p_services text, p_location_unit_id uuid, p_location_note text, p_opened_on date)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_services text[] := coalesce((select array_agg(distinct btrim(s) order by btrim(s))
                                   from unnest(string_to_array(coalesce(p_services, ''), ',')) s
                                  where btrim(s) <> ''), '{}'::text[]);
  v_old      record;
begin
  perform ifc.live_cluster(v_district, p_cluster_id);
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'ifc: the English LSC name is required';
  end if;
  if p_status is null or p_status not in ('not_started', 'premises_identified', 'operational') then
    raise exception using errcode = '22023', message = 'ifc: unknown LSC status';
  end if;
  if exists (select 1 from unnest(v_services) s where s !~ '^[a-z][a-z0-9_]{1,39}$') then
    raise exception using errcode = '22023', message = 'ifc: unknown LSC service';
  end if;
  if p_status = 'operational' and p_opened_on is null then
    raise exception using errcode = '22023', message = 'ifc: an operational LSC needs the date it opened';
  end if;
  if p_opened_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'ifc: a date is in the future';
  end if;
  if p_location_unit_id is not null and not exists (
       select 1 from geo.geo_units g where g.id = p_location_unit_id and g.district_id = v_district and g.level in ('mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'ifc: the location must be a current mandal or village of this district';
  end if;

  if p_id is null then
    return query
      insert into ifc.lscs as l (cluster_id, district_id, name_en, name_te, status, services, location_unit_id, location_note, opened_on)
      values (p_cluster_id, v_district, btrim(p_name_en), nullif(btrim(p_name_te), ''), p_status, v_services, p_location_unit_id,
              nullif(btrim(p_location_note), ''), p_opened_on)
      returning l.id;
    return;
  end if;

  select l.row_version, l.cluster_id into v_old from ifc.lscs l where l.id = p_id and l.deleted_at is null and l.district_id = v_district;
  if not found or v_old.cluster_id <> p_cluster_id then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'ifc: someone else changed this entry; reload it';
  end if;
  return query
    update ifc.lscs as l
       set name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), status = p_status, services = v_services,
           location_unit_id = p_location_unit_id, location_note = nullif(btrim(p_location_note), ''), opened_on = p_opened_on
     where l.id = p_id
    returning l.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.ifc_save_lsc(text, uuid, integer, uuid, text, text, text, text, uuid, text, date) is 'Creates (one per cluster; a second = 23505) or changes the LSC of a cluster. Services: comma-separated keys. Operational needs the opening date. Security invoker.';

create function portal.ifc_save_lsc_service(
  p_district_code text, p_id uuid, p_row_version integer, p_lsc_id uuid, p_service text, p_served_on date,
  p_households_served integer, p_value_inr numeric, p_description text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_old      record;
begin
  if not exists (select 1 from ifc.lscs l join ifc.clusters c on c.id = l.cluster_id and c.deleted_at is null
                  where l.id = p_lsc_id and l.district_id = v_district and l.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'ifc: LSC not found in your scope';
  end if;
  if p_service is null or p_service !~ '^[a-z][a-z0-9_]{1,39}$' then
    raise exception using errcode = '22023', message = 'ifc: unknown LSC service';
  end if;
  if p_served_on is null or p_served_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'ifc: the date is required and not in the future';
  end if;
  if coalesce(p_households_served, 0) < 0 or coalesce(p_value_inr, 0) < 0 then
    raise exception using errcode = '22023', message = 'ifc: numbers cannot be negative';
  end if;

  if p_id is null then
    return query
      insert into ifc.lsc_services as s (lsc_id, cluster_id, district_id, service, served_on, households_served, value_inr, description)
      select p_lsc_id, l.cluster_id, v_district, p_service, p_served_on, p_households_served, p_value_inr, nullif(btrim(p_description), '')
        from ifc.lscs l where l.id = p_lsc_id
      returning s.id;
    return;
  end if;

  select s.row_version, s.lsc_id into v_old from ifc.lsc_services s where s.id = p_id and s.deleted_at is null and s.district_id = v_district;
  if not found or v_old.lsc_id <> p_lsc_id then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'ifc: someone else changed this entry; reload it';
  end if;
  return query
    update ifc.lsc_services as s
       set service = p_service, served_on = p_served_on, households_served = p_households_served, value_inr = p_value_inr,
           description = nullif(btrim(p_description), '')
     where s.id = p_id
    returning s.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this entry';
  end if;
end;
$$;

comment on function portal.ifc_save_lsc_service(text, uuid, integer, uuid, text, date, integer, numeric, text) is 'Adds or changes an LSC service-log entry (service key, date not in the future, households served as a count, value in rupees). Security invoker.';

create function portal.ifc_verify(p_district_code text, p_item_type text, p_id uuid)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_row      record;
begin
  if p_item_type is null or p_item_type not in ('cluster', 'plan_line', 'achievement', 'lsc', 'lsc_service') then
    raise exception using errcode = '22023', message = 'ifc: unknown entry type';
  end if;
  select x.district_id, x.geo_path, x.trust_level into v_row
    from (select 'cluster'::text as t, c.id, c.district_id, c.geo_path, c.trust_level::text, c.deleted_at from ifc.clusters c
          union all select 'plan_line', p.id, p.district_id, p.geo_path, p.trust_level::text, p.deleted_at from ifc.plan_lines p
          union all select 'achievement', a.id, a.district_id, a.geo_path, a.trust_level::text, a.deleted_at from ifc.achievements a
          union all select 'lsc', l.id, l.district_id, l.geo_path, l.trust_level::text, l.deleted_at from ifc.lscs l
          union all select 'lsc_service', s.id, s.district_id, s.geo_path, s.trust_level::text, s.deleted_at from ifc.lsc_services s) x
   where x.t = p_item_type and x.id = p_id and x.deleted_at is null and x.district_id = v_district;
  if not found then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if not authz.can('ifc.cluster.verify', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'ifc: verifying needs ifc.cluster.verify';
  end if;
  if v_row.trust_level <> 'reported' then
    raise exception using errcode = '22023', message = 'trust: only a reported entry can be verified';
  end if;
  case p_item_type
    when 'cluster' then update ifc.clusters set trust_level = 'verified' where id = p_id;
    when 'plan_line' then update ifc.plan_lines set trust_level = 'verified' where id = p_id;
    when 'achievement' then update ifc.achievements set trust_level = 'verified' where id = p_id;
    when 'lsc' then update ifc.lscs set trust_level = 'verified' where id = p_id;
    else update ifc.lsc_services set trust_level = 'verified' where id = p_id;
  end case;
  return 'verified';
end;
$$;

comment on function portal.ifc_verify(text, text, uuid) is 'Verifies one reported IFC entry (cluster, plan line, achievement, LSC, LSC service): ifc.cluster.verify over the row (42501), status reported (22023); the trust guard refuses verifying your own last change. Security invoker.';

create function portal.ifc_remove(p_district_code text, p_item_type text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := ifc.district_id(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
  v_row      record;
begin
  if p_item_type is null or p_item_type not in ('area', 'plan_line', 'achievement', 'lsc_service') then
    raise exception using errcode = '22023', message = 'ifc: this entry type cannot be removed';
  end if;
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'ifc: a reason (up to 500 characters) is required';
  end if;
  select x.district_id, x.geo_path, x.entity into v_row
    from (select 'area'::text as t, 'ifc.cluster_areas'::text as entity, a.id, a.district_id, a.geo_path, a.deleted_at from ifc.cluster_areas a
          union all select 'plan_line', 'ifc.plan_lines', p.id, p.district_id, p.geo_path, p.deleted_at from ifc.plan_lines p
          union all select 'achievement', 'ifc.achievements', a.id, a.district_id, a.geo_path, a.deleted_at from ifc.achievements a
          union all select 'lsc_service', 'ifc.lsc_services', s.id, s.district_id, s.geo_path, s.deleted_at from ifc.lsc_services s) x
   where x.t = p_item_type and x.id = p_id and x.deleted_at is null and x.district_id = v_district;
  if not found then
    raise exception using errcode = 'P0002', message = 'ifc: entry not found in your scope';
  end if;
  if not authz.can('ifc.cluster.update', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'ifc: removing needs ifc.cluster.update';
  end if;
  if p_item_type = 'plan_line' and exists (select 1 from ifc.achievements a where a.plan_line_id = p_id and a.deleted_at is null) then
    raise exception using errcode = '22023', message = 'ifc: the plan line has achievements; remove them first';
  end if;
  case p_item_type
    when 'area' then update ifc.cluster_areas set deleted_at = now() where id = p_id;
    when 'plan_line' then update ifc.plan_lines set deleted_at = now() where id = p_id;
    when 'achievement' then update ifc.achievements set deleted_at = now() where id = p_id;
    else update ifc.lsc_services set deleted_at = now() where id = p_id;
  end case;
  perform audit.log_event('ifc_entry_removed', v_row.entity, p_id::text, v_district, jsonb_build_object('reason', v_reason));
  return true;
end;
$$;

comment on function portal.ifc_remove(text, text, uuid, text) is 'Soft-deletes a wrong area, plan line (only without live achievements), achievement or LSC service entry (ifc.cluster.update) with a reason written to the audit log (ifc_entry_removed). Security invoker.';

create function portal.ifc_history(p_district_code text, p_cluster_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.* from ifc.cluster_history(p_cluster_id) h
   where exists (select 1 from ifc.clusters c join core.districts d on d.id = c.district_id
                  where c.id = p_cluster_id and d.code = p_district_code);
$$;

comment on function portal.ifc_history(text, uuid) is 'History of one cluster and its registers from the audit log (wrapper over ifc.cluster_history; the cluster must belong to the district and be visible). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  chc.live_centre(uuid, uuid), ifc.live_cluster(uuid, uuid),
  portal.chc_overview(text), portal.chc_centres(text, uuid), portal.chc_equipment(text, uuid), portal.chc_rates(text, uuid),
  portal.chc_hires(text, uuid), portal.chc_maintenance(text, uuid),
  portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text),
  portal.chc_save_equipment(text, uuid, integer, uuid, text, text, text, text, text, text, numeric, date, text, boolean, text, text),
  portal.chc_save_rate(text, uuid, integer, uuid, text, text, numeric, numeric, date, date, text),
  portal.chc_save_hire(text, uuid, integer, uuid, uuid, date, numeric, text, numeric, numeric, numeric, text, uuid, text, text),
  portal.chc_save_maintenance(text, uuid, integer, uuid, uuid, text, date, date, numeric, numeric, text, text),
  portal.chc_verify(text, text, uuid), portal.chc_remove(text, text, uuid, text), portal.chc_history(text, uuid),
  portal.ifc_overview(text, date), portal.ifc_clusters(text, uuid), portal.ifc_areas(text, uuid), portal.ifc_plan(text, uuid, date, date),
  portal.ifc_achievements(text, uuid), portal.ifc_lsc(text, uuid), portal.ifc_lsc_services(text, uuid),
  portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text),
  portal.ifc_add_area(text, uuid, uuid),
  portal.ifc_save_plan_line(text, uuid, integer, uuid, text, text, text, text, date, numeric, text),
  portal.ifc_save_achievement(text, uuid, integer, uuid, date, numeric, text, text),
  portal.ifc_save_lsc(text, uuid, integer, uuid, text, text, text, text, uuid, text, date),
  portal.ifc_save_lsc_service(text, uuid, integer, uuid, text, date, integer, numeric, text),
  portal.ifc_verify(text, text, uuid), portal.ifc_remove(text, text, uuid, text), portal.ifc_history(text, uuid)
  from public;
grant execute on function
  chc.live_centre(uuid, uuid), ifc.live_cluster(uuid, uuid),
  portal.chc_overview(text), portal.chc_centres(text, uuid), portal.chc_equipment(text, uuid), portal.chc_rates(text, uuid),
  portal.chc_hires(text, uuid), portal.chc_maintenance(text, uuid),
  portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text),
  portal.chc_save_equipment(text, uuid, integer, uuid, text, text, text, text, text, text, numeric, date, text, boolean, text, text),
  portal.chc_save_rate(text, uuid, integer, uuid, text, text, numeric, numeric, date, date, text),
  portal.chc_save_hire(text, uuid, integer, uuid, uuid, date, numeric, text, numeric, numeric, numeric, text, uuid, text, text),
  portal.chc_save_maintenance(text, uuid, integer, uuid, uuid, text, date, date, numeric, numeric, text, text),
  portal.chc_verify(text, text, uuid), portal.chc_remove(text, text, uuid, text), portal.chc_history(text, uuid),
  portal.ifc_overview(text, date), portal.ifc_clusters(text, uuid), portal.ifc_areas(text, uuid), portal.ifc_plan(text, uuid, date, date),
  portal.ifc_achievements(text, uuid), portal.ifc_lsc(text, uuid), portal.ifc_lsc_services(text, uuid),
  portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text),
  portal.ifc_add_area(text, uuid, uuid),
  portal.ifc_save_plan_line(text, uuid, integer, uuid, text, text, text, text, date, numeric, text),
  portal.ifc_save_achievement(text, uuid, integer, uuid, date, numeric, text, text),
  portal.ifc_save_lsc(text, uuid, integer, uuid, text, text, text, text, uuid, text, date),
  portal.ifc_save_lsc_service(text, uuid, integer, uuid, text, date, integer, numeric, text),
  portal.ifc_verify(text, text, uuid), portal.ifc_remove(text, text, uuid, text), portal.ifc_history(text, uuid)
  to authenticated, service_role;
