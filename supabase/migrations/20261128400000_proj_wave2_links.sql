-- Module: projects + schemes + chc · Wave 2 links after the merge of the project spine (20261128100000_*) and the scheme
-- catalogue (20261128200000_*) (DATABASE_DESIGN §14.1.2, §14.1.3, §14.4.1; OPEN_DECISIONS #111, #126).
-- Additive: replaces the stub proj.programme_unit_counts (same signature, security invoker) with a count from the
-- project spine, and adds the foreign key chc.equipment.unit_id -> proj.units with a same-district check.
-- No table, column or policy is dropped; no data is changed.

-- ---------------------------------------------------------------------------------------------
-- Scheme achievement from project units (the hook of OPEN_DECISIONS #126)
-- ---------------------------------------------------------------------------------------------
create or replace function proj.programme_unit_counts(p_district_id uuid, p_from date, p_to date)
returns table (programme_id uuid, geo_unit_id uuid, achieved_value numeric, as_of date, trust_level text, source_note_en text)
language sql
stable
security invoker
set search_path = ''
as $$
  with gate as (
    select (now() at time zone 'Asia/Kolkata')::date as today
     where authz.can('proj.unit.read', p_district_id, null)
  ),
  achieved as (
    select p.programme_id, u.geo_path, r.reached_on, r.reviewed
      from gate g
      cross join proj.units u
      join proj.projects p on p.id = u.project_id and p.deleted_at is null and p.record_status = 'active'
                          and p.programme_id is not null
      join proj.project_types t on t.id = p.project_type_id
      cross join lateral (
        select (e.occurred_at at time zone 'Asia/Kolkata')::date as reached_on, (e.review_state = 'accepted') as reviewed
          from proj.events e
         where e.unit_id = u.id and e.kind = 'status_change' and e.review_state in ('auto_accepted', 'accepted')
           and e.to_stage in (select s.code from proj.stage_list(t.template, 'unit') s where s.achieves)
         order by e.occurred_at, e.id
         limit 1
      ) r
     where u.district_id = p_district_id and u.deleted_at is null and u.record_status = 'active'
       and u.canonical_status <> 'cancelled'
       and exists (select 1 from proj.stage_list(t.template, 'unit') s where s.code = u.progress_stage_code and s.achieves)
       and (p_from is null or r.reached_on >= p_from)
       and (p_to is null or r.reached_on < p_to)
  ),
  note as (
    select 'Counted from project units: units of the district''s projects under this programme whose first accepted move into an achieving stage falls in the period and that are still at an achieving stage (cancelled units left out)'::text as txt
  )
  select a.programme_id, m.id, count(*)::numeric,
         least((select g.today from gate g), coalesce(p_to - 1, (select g.today from gate g))),
         case when bool_and(a.reviewed) then 'verified' else 'reported' end, (select n.txt from note n)
    from achieved a
    join geo.geo_units m on m.district_id = p_district_id and m.level = 'mandal' and m.deleted_at is null
                        and a.geo_path operator(extensions.<@) m.path
   group by a.programme_id, m.id
  union all
  select a.programme_id, null::uuid, count(*)::numeric,
         least((select g.today from gate g), coalesce(p_to - 1, (select g.today from gate g))),
         case when bool_and(a.reviewed) then 'verified' else 'reported' end, (select n.txt from note n)
    from achieved a
   group by a.programme_id;
$$;

comment on function proj.programme_unit_counts(uuid, date, date) is 'Scheme achievement counted from the project spine (ADR-17 F4; DATABASE_DESIGN §14.1.3, OPEN_DECISIONS #126): per programme of a district, the units of live projects under the programme that are still at an achieving stage of their pinned template and whose first accepted (auto_accepted or accepted) move into an achieving stage falls in [p_from, p_to) (IST dates; null = no bound); one row per mandal containing such units and one district-total row (geo_unit_id null; units placed above mandal level count only there). trust_level = verified when every counted move was accepted by a reviewer, else reported. Rows only for a caller who holds proj.unit.read district-wide (authz.can with a null path), so a mandal scope never sees a partial count as the district figure; security invoker, so units RLS applies too. Used by proj.programme_achievement for programmes a district counts from units (programme_districts.achievement_source = units).';

-- ---------------------------------------------------------------------------------------------
-- chc.equipment.unit_id -> proj.units (OPEN_DECISIONS #70, #111)
-- ---------------------------------------------------------------------------------------------
create function chc.tg_equipment_unit_ref()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_district uuid;
begin
  if new.unit_id is null or (tg_op = 'UPDATE' and new.unit_id is not distinct from old.unit_id) then
    return new;
  end if;
  select u.district_id into v_district from proj.units u where u.id = new.unit_id and u.deleted_at is null;
  if v_district is null or v_district <> new.district_id then
    raise exception using errcode = '23514', message = 'chc: the project unit must be a live unit of the same district';
  end if;
  return new;
end;
$$;

comment on function chc.tg_equipment_unit_ref() is 'BEFORE INSERT/UPDATE on chc.equipment: a set or changed unit_id must be a live proj.units row of the same district (23514 otherwise); an unchanged link is not re-checked. Security definer only to see the unit regardless of the caller''s unit read scope; it reveals nothing beyond the refusal.';
revoke execute on function chc.tg_equipment_unit_ref() from public;

alter table chc.equipment
  add constraint equipment_unit_fk foreign key (unit_id) references proj.units (id) not valid;
alter table chc.equipment validate constraint equipment_unit_fk;
create index equipment_unit_idx on chc.equipment (unit_id) where unit_id is not null;

create trigger equipment_12_unit_ref before insert or update on chc.equipment
  for each row execute function chc.tg_equipment_unit_ref();

comment on column chc.equipment.unit_id is 'proj.units id when the implement is a counted project unit (foreign key; same district, checked by chc.tg_equipment_unit_ref). Null when it is not a project unit.';
