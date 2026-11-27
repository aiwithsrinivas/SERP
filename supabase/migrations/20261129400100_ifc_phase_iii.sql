-- Module: ifc · Phase III of the Integrated Farming Clusters (DATABASE_DESIGN §14.5.1; OPEN_DECISIONS #208).
-- The DRDA-Velugu Vizianagaram IFC list of 26-11-2026 has clusters of phases 1, 2 and 3 (Phase III: DPRs submitted for 20
-- mandals); the register allowed I and II only. Widening only: the phase list becomes I | II | III; portal.ifc_save_cluster
-- accepts III and portal.ifc_overview counts it (new keys phase_iii, existing keys unchanged). Same signatures
-- (create or replace), so grants are kept. No data change.

alter table ifc.clusters drop constraint clusters_phase_check;
alter table ifc.clusters add constraint clusters_phase_check check (phase in ('I', 'II', 'III'));
comment on column ifc.clusters.phase is 'I | II | III (phase of the IFC programme in which the cluster was taken up).';

create or replace function portal.ifc_overview(p_district_code text, p_quarter_start date)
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
        'phase_iii', count(*) filter (where phase = 'III'),
        'target_households', coalesce(sum(target_households), 0), 'covered_households', coalesce(sum(covered_households), 0),
        'with_covered_count', count(covered_households), 'verified', count(*) filter (where trust_level = 'verified')) from live),
    'lsc', (select jsonb_build_object(
        'not_started', count(*) filter (where status is null or status = 'not_started'),
        'premises_identified', count(*) filter (where status = 'premises_identified'),
        'operational', count(*) filter (where status = 'operational')) from lsc),
    'by_mandal', coalesce((
        select jsonb_agg(jsonb_build_object('mandal_id', m.id, 'name_en', m.name_en, 'name_te', m.name_te, 'clusters', m.n,
                                            'phase_i', m.p1, 'phase_ii', m.p2, 'phase_iii', m.p3, 'target_households', m.target,
                                            'covered_households', m.covered) order by m.name_en)
          from (select g.id, g.name_en, g.name_te, count(*) as n, count(*) filter (where c.phase = 'I') as p1,
                       count(*) filter (where c.phase = 'II') as p2, count(*) filter (where c.phase = 'III') as p3,
                       coalesce(sum(c.target_households), 0) as target, coalesce(sum(c.covered_households), 0) as covered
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

comment on function portal.ifc_overview(text, date) is 'IFC overview of a district (security invoker; rows the caller can see): clusters by phase (I, II, III) and per primary mandal with target and covered households, LSCs by status (no LSC = not started), plan vs achievement of the quarter (default: current quarter, IST) per cluster, and can flags. null = district not visible.';

create or replace function portal.ifc_save_cluster(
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
  if p_phase is null or p_phase not in ('I', 'II', 'III') then
    raise exception using errcode = '22023', message = 'ifc: the phase is I, II or III';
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

comment on function portal.ifc_save_cluster(text, uuid, integer, text, text, text, text, uuid, integer, integer, date, text, text, uuid) is 'Registers (id null) or changes a cluster: code unique per district (23505), phase I/II/III, a current primary mandal the caller reaches; a covered-households count needs its as-of date and source. p_linked_fpo_institution_id (last, default null = not linked) links the FPO: checked by inst.tg_institution_ref (same district, live, link role ifc_fpo, readable; 23514). Security invoker.';
