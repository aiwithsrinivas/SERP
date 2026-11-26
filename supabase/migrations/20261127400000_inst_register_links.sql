-- Modules: institutions + chc + ifc + dashboard · Wave 1 links (DATABASE_DESIGN §4.5.1, §14.1.1, §14.4.1, §14.5.1;
-- OPEN_DECISIONS #70, #82, #90-#94). Additive only: new columns on inst.institution_types (configuration), two foreign
-- keys on columns that have been waiting for them, a rule trigger, indexes, and the register-backed indicator values.
--  1. Which institution types may be linked where is CONFIGURATION: inst.institution_types.link_roles (a CHC is run by an
--     institution whose type has 'chc_manager'; an IFC cluster's FPO has 'ifc_fpo'). No type literal in a trigger.
--  2. chc.centres.managed_by_institution_id and ifc.clusters.linked_fpo_institution_id get their foreign keys (the tables
--     are empty everywhere; added not valid, then validated) and the trigger inst.tg_institution_ref, which enforces that
--     the linked institution is live, of the SAME district, of a type with the role, not dissolved or merged when the link
--     is set, and readable by the signed-in user who sets it.
--  3. proj.register_indicator_values (the slice-1 stub) is replaced: live counts per institution type and the sum of SHG
--     member counts, mapped type -> indicator through configuration (count_indicator_code, members_indicator_code), only
--     when the district switched it on (core.settings dashboard.register_counts.enabled, platform default false) and only
--     for a caller who reads the Institution Registry district-wide (no mandal count labelled as the district figure).
-- The indicator registry is seed data (insert-if-missing, loaded after the migrations), so the mapping columns have no
-- foreign key to config.indicators (OPEN_DECISIONS #92) and method = 'register' is set in the seed, not here (#93).

-- ---------------------------------------------------------------------------------------------
-- 1. Configuration on inst.institution_types
-- ---------------------------------------------------------------------------------------------
alter table inst.institution_types
  add column link_roles text[] not null default '{}'::text[]
    check (cardinality(link_roles) <= 10 and array_to_string(link_roles, ',') ~ '^([a-z][a-z0-9_]{0,39}(,|$))*$'),
  add column count_indicator_code text
    check (count_indicator_code is null or (count_indicator_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(count_indicator_code) <= 80)),
  add column members_indicator_code text
    check (members_indicator_code is null or (members_indicator_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(members_indicator_code) <= 80));

alter table inst.institution_types
  add constraint institution_types_members_shg check (members_indicator_code is null or details_kind = 'shg');

comment on column inst.institution_types.link_roles is 'Where a record of this type may be linked from other registers (role codes): chc_manager = may run a Custom Hiring Centre (chc.centres.managed_by_institution_id), ifc_fpo = may be the FPO of an Integrated Farming Cluster (ifc.clusters.linked_fpo_institution_id). Checked by inst.tg_institution_ref; the pickers offer only these types. Configuration (DATABASE_DESIGN §4.5.1, OPEN_DECISIONS #90).';
comment on column inst.institution_types.count_indicator_code is 'Indicator (config.indicators.code) that counts the active live records of this type for the dashboard (proj.register_indicator_values), e.g. cbo.shg_count; null = not counted. No foreign key: the indicator registry is seed data loaded after the migrations (OPEN_DECISIONS #92); a code missing from the registry, or whose method is not register, yields no value.';
comment on column inst.institution_types.members_indicator_code is 'Indicator that sums the member counts of the active records of this type (inst.shg_details.members_count; only for details_kind shg), e.g. cbo.member_count; null = not summed. Same rules as count_indicator_code.';

-- Values for the seeded types: set only while still at their defaults, so a Super Admin edit is never reverted.
-- CHC managers: FPO, VO, MS (DATABASE_DESIGN §14.4 and the chc.centres.managed_by_kind vocabulary); IFC: FPO only.
update inst.institution_types set link_roles = '{chc_manager,ifc_fpo}' where code = 'fpo' and link_roles = '{}';
update inst.institution_types set link_roles = '{chc_manager}' where code in ('vo', 'ms') and link_roles = '{}';
update inst.institution_types t set count_indicator_code = v.indicator
  from (values ('zs', 'cbo.zs_count'), ('ms', 'cbo.ms_count'), ('clf', 'cbo.clf_count'), ('vo', 'cbo.vo_count'),
               ('shg', 'cbo.shg_count')) as v(code, indicator)
 where t.code = v.code and t.count_indicator_code is null;
update inst.institution_types set members_indicator_code = 'cbo.member_count'
 where code = 'shg' and details_kind = 'shg' and members_indicator_code is null;

-- ---------------------------------------------------------------------------------------------
-- 2. The rule trigger for links from other registers to an institution
-- ---------------------------------------------------------------------------------------------
-- Args: tg_argv[0] = the referencing column, tg_argv[1] = the link role the institution's type must have.
-- Security definer so the rules hold whatever the caller can see; the caller's own visibility is checked explicitly
-- (authz.can_reach, the same rule as the institutions_select policy) whenever a signed-in user sets the link.
create function inst.tg_institution_ref()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_col  text := tg_argv[0];
  v_role text := tg_argv[1];
  v_new  uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
  v_inst record;
begin
  if v_new is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and v_new is not distinct from (to_jsonb(old) ->> v_col)::uuid
     and new.district_id is not distinct from old.district_id then
    return new; -- an unchanged link is kept even if the institution changed since (status, verification)
  end if;

  select i.district_id, i.geo_path, i.type_code, i.status, i.record_status, i.deleted_at, t.link_roles
    into v_inst
    from inst.institutions i
    join inst.institution_types t on t.code = i.type_code
   where i.id = v_new;

  if not found or v_inst.deleted_at is not null or v_inst.record_status = 'deleted'
     or v_inst.district_id is distinct from new.district_id
     or (auth.uid() is not null and not authz.can_reach('inst.institution.read', v_inst.district_id, v_inst.geo_path)) then
    raise exception using errcode = '23514',
      message = 'institution link: not a live institution of this district that you can read';
  end if;
  if not (v_role = any (v_inst.link_roles)) then
    raise exception using errcode = '23514',
      message = format('institution link: this institution type cannot be linked as %s', v_role);
  end if;
  if v_inst.status not in ('active', 'dormant') then
    raise exception using errcode = '23514',
      message = 'institution link: a dissolved or merged institution cannot be linked';
  end if;
  return new;
end;
$$;

comment on function inst.tg_institution_ref() is 'BEFORE INSERT/UPDATE rule for a column that references inst.institutions from another register (DATABASE_DESIGN §4.5.1). Args: column name, link role. When the link is set or changed (or the row''s district changes): the institution must be live (not deleted), of the SAME district, of a type whose link_roles contain the role, active or dormant, and readable by the signed-in user (authz.can_reach inst.institution.read); else 23514. An unchanged link is kept. Security definer: the rules do not depend on what the caller sees.';
revoke execute on function inst.tg_institution_ref() from public;

-- ---------------------------------------------------------------------------------------------
-- Foreign keys (OPEN_DECISIONS #70): additive, not valid first, then validated (the tables are empty everywhere).
-- ---------------------------------------------------------------------------------------------
alter table chc.centres
  add constraint centres_managed_by_institution_fk foreign key (managed_by_institution_id) references inst.institutions (id) not valid;
alter table chc.centres validate constraint centres_managed_by_institution_fk;
alter table ifc.clusters
  add constraint clusters_linked_fpo_institution_fk foreign key (linked_fpo_institution_id) references inst.institutions (id) not valid;
alter table ifc.clusters validate constraint clusters_linked_fpo_institution_fk;

create index centres_managed_by_institution_idx on chc.centres (managed_by_institution_id) where managed_by_institution_id is not null;
create index clusters_linked_fpo_institution_idx on ifc.clusters (linked_fpo_institution_id) where linked_fpo_institution_id is not null;

create trigger centres_04_institution before insert or update of managed_by_institution_id, district_id on chc.centres
  for each row execute function inst.tg_institution_ref('managed_by_institution_id', 'chc_manager');
create trigger clusters_04_institution before insert or update of linked_fpo_institution_id, district_id on ifc.clusters
  for each row execute function inst.tg_institution_ref('linked_fpo_institution_id', 'ifc_fpo');

comment on column chc.centres.managed_by_institution_id is 'The institution that runs the centre (inst.institutions.id; foreign key). Checked by inst.tg_institution_ref: same district, live, a type with link role chc_manager (configuration: FPO, VO, MS), readable by the user who sets it. null = not linked (e.g. a body outside the registry: managed_by_kind other).';
comment on column ifc.clusters.linked_fpo_institution_id is 'The FPO linked to the cluster (inst.institutions.id; foreign key). Checked by inst.tg_institution_ref: same district, live, a type with link role ifc_fpo (configuration: FPO), readable by the user who sets it. null = not linked yet.';

-- ---------------------------------------------------------------------------------------------
-- 3. Register-backed indicator values (replaces the slice-1 stub; OPEN_DECISIONS #82)
-- ---------------------------------------------------------------------------------------------
create or replace function proj.register_indicator_values(p_district_id uuid)
returns table (indicator_code text, programme_code text, sector_code text, value numeric, as_of date, source_note_en text)
language sql
stable
security invoker
set search_path = ''
as $$
  with gate as (
    -- Switched on for this district, and the caller reads the Institution Registry district-wide (scope_path null):
    -- a mandal-scoped reader would otherwise get a mandal count labelled as the district figure.
    select (now() at time zone 'Asia/Kolkata')::date as today
     where coalesce(core.setting('dashboard.register_counts.enabled', p_district_id) = 'true'::jsonb, false)
       and authz.can('inst.institution.read', p_district_id, null)
  ),
  live as (
    select i.id, i.type_code
      from inst.institutions i
     where i.district_id = p_district_id and i.deleted_at is null and i.record_status = 'active' and i.status = 'active'
  ),
  counts as (
    select t.count_indicator_code as indicator_code, count(l.id)::numeric as value, g.today as as_of,
           'Counted from the Institution Registry: active records of type ' || string_agg(distinct t.code, ', ') as note
      from gate g
      cross join inst.institution_types t
      left join live l on l.type_code = t.code
     where t.count_indicator_code is not null and t.deleted_at is null
     group by t.count_indicator_code, g.today
  ),
  members as (
    select t.members_indicator_code as indicator_code, sum(s.members_count)::numeric as value, max(s.members_as_of) as as_of,
           count(s.id) as with_count, count(l.id) as records,
           string_agg(distinct t.code, ', ') as types
      from gate g
      cross join inst.institution_types t
      join live l on l.type_code = t.code
      left join inst.shg_details s on s.institution_id = l.id and s.deleted_at is null and s.record_status = 'active'
                                  and s.members_count is not null
     where t.members_indicator_code is not null and t.details_kind = 'shg' and t.deleted_at is null
     group by t.members_indicator_code
  ),
  all_values as (
    select c.indicator_code, c.value, c.as_of, c.note from counts c
    union all
    select m.indicator_code, m.value, m.as_of,
           format('Counted from the Institution Registry: sum of the member counts of %s of %s active records of type %s (as reported, latest as of the date shown)',
                  m.with_count, m.records, m.types)
      from members m
     where m.value is not null
  )
  select v.indicator_code, null::text, null::text, v.value, v.as_of, v.note
    from all_values v
    join config.indicators ci on ci.code = v.indicator_code and ci.method = 'register'
                             and ci.deleted_at is null and ci.record_status = 'active'
   order by v.indicator_code;
$$;

comment on function proj.register_indicator_values(uuid) is 'Live counts of a district from the Institution Registry for indicators with method = register (OPEN_DECISIONS #82): active live institutions per type (inst.institution_types.count_indicator_code) as of today (IST), and the sum of SHG member counts (members_indicator_code) as of the latest members_as_of. Returns rows only when core.setting(dashboard.register_counts.enabled, district) is true AND the caller holds inst.institution.read district-wide (authz.can with a null path); otherwise none, so SERP reference and DRDA figures keep showing. Security invoker: the registers'' RLS applies.';

-- Grants are unchanged by create or replace (execute: authenticated, service_role; not public).
