-- Modules: institutions + chc + ifc · Staff functions for the Wave 1 links (DATABASE_DESIGN §4.5.1, §14.4.1, §14.5.1;
-- OPEN_DECISIONS #70, #90, #91). Every function is SECURITY INVOKER: RLS and the rule trigger inst.tg_institution_ref
-- decide every row. Inputs are validated here as well as in the portal's Zod schemas; no SQL is built from input.
-- Four functions are replaced with a WIDER signature (drop + create in this one transaction; no table or data change):
--   portal.chc_centres / portal.ifc_clusters return the linked institution's name, type and status after the existing
--   columns (callers that read columns by name are unaffected), and portal.chc_save_centre / portal.ifc_save_cluster take
--   the link as a LAST parameter with default null (calls with the earlier argument list still resolve). Functions are
--   code, not data: DATABASE_DESIGN §12 rule 3 (expand / migrate / contract) is about columns and types (OPEN_DECISIONS #91).

-- ---------------------------------------------------------------------------------------------
-- Pickable institutions for a link role
-- ---------------------------------------------------------------------------------------------
create function portal.inst_link_options(p_district_code text, p_link_role text, p_search text, p_limit integer)
returns table (id uuid, type_code text, name_en text, name_te text, official_code text, status text, place_level text,
               place_en text, place_te text, mandal_en text, mandal_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  s as (select replace(replace(replace(btrim(coalesce(p_search, '')), '\', '\\'), '%', '\%'), '_', '\_') as q)
  select i.id, i.type_code, i.name_en, i.name_te, i.official_code, i.status, g.level, g.name_en, g.name_te, m.name_en, m.name_te
    from inst.institutions i
    join d on i.district_id = d.id
    join inst.institution_types t on t.code = i.type_code and p_link_role = any (t.link_roles)
    cross join s
    left join geo.geo_units g on g.id = i.geo_unit_id
    left join geo.geo_units m on m.district_id = i.district_id and m.level = 'mandal' and i.geo_path operator(extensions.<@) m.path
   where i.deleted_at is null and i.record_status = 'active' and i.status in ('active', 'dormant')
     and (s.q = '' or i.name_en ilike '%' || s.q || '%' or i.name_te ilike '%' || s.q || '%' or i.official_code ilike '%' || s.q || '%')
   order by t.sort_order, i.name_en, i.id
   limit greatest(1, least(coalesce(p_limit, 50), 100));
$$;

comment on function portal.inst_link_options(text, text, text, integer) is 'Institutions that may be linked in a role (inst.institution_types.link_roles, e.g. chc_manager, ifc_fpo): live, active or dormant institutions of the district whose name (en / te) or official code contains the search (LIKE wildcards escaped), in pyramid then name order, at most p_limit (1-100, default 50). Only institutions the caller can read (security invoker: authz.can_reach). The rule trigger checks the chosen one again.';

-- ---------------------------------------------------------------------------------------------
-- CHC: centres with the linked institution, and save with the link
-- ---------------------------------------------------------------------------------------------
drop function portal.chc_centres(text, uuid);

create function portal.chc_centres(p_district_code text, p_id uuid)
returns table (id uuid, name_en text, name_te text, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text,
               mandal_id uuid, mandal_name_en text, mandal_name_te text, managed_by_kind text, managed_by_institution_id uuid,
               opened_on date, committee_formed_on date, committee_size smallint, committee_note text, status text, notes text,
               equipment_total bigint, equipment_working bigint, hires_month bigint, revenue_month numeric, revenue_year numeric,
               trust_level text, verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text,
               managed_by_name_en text, managed_by_name_te text, managed_by_type text, managed_by_official_code text,
               managed_by_status text)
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
         c.created_at, c.updated_at, ub.full_name,
         mi.name_en, mi.name_te, mi.type_code, mi.official_code, mi.status
    from chc.centres c
    join core.districts d on d.id = c.district_id
    cross join p
    left join geo.geo_units g on g.id = c.geo_unit_id
    left join geo.geo_units m on m.district_id = c.district_id and m.level = 'mandal' and c.geo_path operator(extensions.<@) m.path
    left join iam.profiles vb on vb.id = c.verified_by
    left join iam.profiles ub on ub.id = c.updated_by
    left join inst.institutions mi on mi.id = c.managed_by_institution_id and mi.deleted_at is null
   where d.code = p_district_code and d.deleted_at is null and c.deleted_at is null
     and (p_id is null or c.id = p_id)
   order by m.name_en nulls last, c.name_en;
$$;

comment on function portal.chc_centres(text, uuid) is 'Centres of a district the caller can see (id null = all, else one) with place and mandal names, equipment counts, completed hires this month, revenue this month and this financial year, trust, and the institution that runs the centre (name, type, official code, status) when the caller can read that institution (RLS; else only its id). Security invoker.';

drop function portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text);

create function portal.chc_save_centre(
  p_district_code text, p_id uuid, p_row_version integer, p_name_en text, p_name_te text, p_geo_unit_id uuid,
  p_managed_by_kind text, p_opened_on date, p_committee_formed_on date, p_committee_size integer, p_committee_note text,
  p_status text, p_notes text, p_managed_by_institution_id uuid default null)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := chc.district_id(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_kind     text := p_managed_by_kind;
  v_type     text;
  v_old      record;
begin
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'chc: the English centre name is required';
  end if;
  if p_status is null or p_status not in ('proposed', 'operational', 'not_operational', 'closed') then
    raise exception using errcode = '22023', message = 'chc: unknown centre status';
  end if;
  if v_kind is not null and v_kind not in ('fpo', 'vo', 'ms', 'other') then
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
  -- A linked institution decides the kind (its type when that is a kind of the vocabulary, else other). An institution
  -- the caller cannot read leaves the kind as given; the rule trigger then refuses a new link to it.
  if p_managed_by_institution_id is not null then
    select i.type_code into v_type from inst.institutions i where i.id = p_managed_by_institution_id and i.deleted_at is null;
    if v_type is not null then
      v_kind := case when v_type in ('fpo', 'vo', 'ms') then v_type else 'other' end;
    end if;
  end if;

  if p_id is null then
    return query
      insert into chc.centres as c (district_id, geo_unit_id, name_en, name_te, managed_by_kind, managed_by_institution_id, opened_on,
                                    committee_formed_on, committee_size, committee_note, status, notes)
      values (v_district, p_geo_unit_id, btrim(p_name_en), nullif(btrim(p_name_te), ''), v_kind, p_managed_by_institution_id,
              p_opened_on, p_committee_formed_on, p_committee_size, nullif(btrim(p_committee_note), ''), p_status,
              nullif(btrim(p_notes), ''))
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
           managed_by_kind = v_kind, managed_by_institution_id = p_managed_by_institution_id, opened_on = p_opened_on,
           committee_formed_on = p_committee_formed_on, committee_size = p_committee_size,
           committee_note = nullif(btrim(p_committee_note), ''), status = p_status, notes = nullif(btrim(p_notes), '')
     where c.id = p_id
    returning c.id;
  if not found then
    raise exception using errcode = '42501', message = 'chc: you cannot change this centre';
  end if;
end;
$$;

comment on function portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text, uuid) is 'Registers (id null) or changes a centre. The location must be a current mandal or village of the district that the caller reaches; dates not in the future; row_version mismatch = 40001. p_managed_by_institution_id (last, default null = not linked) links the institution that runs it: checked by inst.tg_institution_ref (same district, live, link role chc_manager, readable; 23514), and its type sets managed_by_kind. Any change puts the centre back to reported. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- IFC: clusters with the linked FPO, and save with the link
-- ---------------------------------------------------------------------------------------------
drop function portal.ifc_clusters(text, uuid);

create function portal.ifc_clusters(p_district_code text, p_id uuid)
returns table (id uuid, cluster_code text, name_en text, name_te text, phase text, geo_unit_id uuid, mandal_name_en text,
               mandal_name_te text, linked_fpo_institution_id uuid, target_households integer, covered_households integer,
               covered_as_of date, covered_source text, notes text, areas bigint, lsc_id uuid, lsc_status text,
               quarter_lines bigint, quarter_progress numeric, quarter_progress_verified numeric, trust_level text,
               verified_at timestamptz, verified_by_name text, last_changed_by_me boolean, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text,
               linked_fpo_name_en text, linked_fpo_name_te text, linked_fpo_type text, linked_fpo_official_code text,
               linked_fpo_status text)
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
         c.created_at, c.updated_at, ub.full_name,
         fi.name_en, fi.name_te, fi.type_code, fi.official_code, fi.status
    from ifc.clusters c
    join core.districts d on d.id = c.district_id
    cross join q
    left join geo.geo_units g on g.id = c.geo_unit_id
    left join ifc.lscs l on l.cluster_id = c.id and l.deleted_at is null
    left join iam.profiles vb on vb.id = c.verified_by
    left join iam.profiles ub on ub.id = c.updated_by
    left join inst.institutions fi on fi.id = c.linked_fpo_institution_id and fi.deleted_at is null
    cross join lateral ifc.quarter_progress(c.id, q.q_start, (q.q_start + interval '3 months' - interval '1 day')::date) pr
   where d.code = p_district_code and d.deleted_at is null and c.deleted_at is null
     and (p_id is null or c.id = p_id)
   order by c.cluster_code;
$$;

comment on function portal.ifc_clusters(text, uuid) is 'Clusters of a district the caller can see (id null = all, else one) with primary mandal, LSC status, area count, the current quarter''s plan progress, trust, and the linked FPO (name, type, official code, status) when the caller can read it (RLS; else only its id). Security invoker.';

drop function portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text);

create function portal.ifc_save_cluster(
  p_district_code text, p_id uuid, p_row_version integer, p_cluster_code text, p_name_en text, p_name_te text, p_phase text,
  p_geo_unit_id uuid, p_target_households integer, p_covered_households integer, p_covered_as_of date, p_covered_source text,
  p_notes text, p_linked_fpo_institution_id uuid default null)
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
      insert into ifc.clusters as c (district_id, geo_unit_id, cluster_code, name_en, name_te, phase, linked_fpo_institution_id,
                                     target_households, covered_households, covered_as_of, covered_source, notes)
      values (v_district, p_geo_unit_id, btrim(p_cluster_code), btrim(p_name_en), nullif(btrim(p_name_te), ''), p_phase,
              p_linked_fpo_institution_id, p_target_households, p_covered_households,
              case when p_covered_households is null then null else p_covered_as_of end,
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
           geo_unit_id = p_geo_unit_id, linked_fpo_institution_id = p_linked_fpo_institution_id,
           target_households = p_target_households, covered_households = p_covered_households,
           covered_as_of = case when p_covered_households is null then null else p_covered_as_of end,
           covered_source = case when p_covered_households is null then null else v_source end, notes = nullif(btrim(p_notes), '')
     where c.id = p_id
    returning c.id;
  if not found then
    raise exception using errcode = '42501', message = 'ifc: you cannot change this cluster';
  end if;
end;
$$;

comment on function portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text, uuid) is 'Registers (id null) or changes a cluster: code unique per district (23505), phase I/II, a current primary mandal the caller reaches; a covered-households count needs its as-of date and source. p_linked_fpo_institution_id (last, default null = not linked) links the FPO: checked by inst.tg_institution_ref (same district, live, link role ifc_fpo, readable; 23514). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.inst_link_options(text, text, text, integer),
  portal.chc_centres(text, uuid),
  portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text, uuid),
  portal.ifc_clusters(text, uuid),
  portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text, uuid)
  from public;
grant execute on function
  portal.inst_link_options(text, text, text, integer),
  portal.chc_centres(text, uuid),
  portal.chc_save_centre(text, uuid, integer, text, text, uuid, text, date, date, integer, text, text, text, uuid),
  portal.ifc_clusters(text, uuid),
  portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text, uuid)
  to authenticated, service_role;
