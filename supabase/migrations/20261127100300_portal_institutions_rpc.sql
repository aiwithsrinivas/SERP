-- Module: institutions · Staff functions of the Institution Registry (DATABASE_DESIGN §4.5; PORTAL_SCREEN_INVENTORY #4-9).
-- Every portal.inst_* function is SECURITY INVOKER: the inst RLS policies and rule triggers decide every row (ADR-22).
-- The one security-definer helper is inst.record_history (schema inst, not exposed): it reads audit.events, which has no
-- user grants, and returns only events of a record the caller can read. Inputs are validated here as well as in the
-- portal's Zod schemas; no SQL is built from input.

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema inst; not exposed)
-- ---------------------------------------------------------------------------------------------
create function inst.district_for(p_district_code text)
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
    raise exception using errcode = '42501', message = 'institutions: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function inst.district_for(text) is 'District id for a district code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function inst.clean(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$ select nullif(btrim(p_text), '') $$;

comment on function inst.clean(text) is 'Trimmed text; an empty string becomes null.';

create function inst.low_threshold(p_district_id uuid)
returns integer
language sql
stable
security invoker
set search_path = ''
as $$ select coalesce((core.setting('inst.completeness.low_threshold', p_district_id) #>> '{}')::integer, 70) $$;

comment on function inst.low_threshold(uuid) is 'Profile completeness below which a record counts as incomplete (core.settings inst.completeness.low_threshold; district override, else platform default, else 70).';

create function inst.record_history(p_institution_id uuid)
returns table (at timestamptz, entity text, entity_id text, event text, fields text[], actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select i.id from inst.institutions i
     where i.id = p_institution_id and authz.can_reach('inst.institution.read', i.district_id, i.geo_path)
  ),
  ents as (
    select 'institution'::text as entity, 'inst.institutions'::text as t, me.id::text as eid from me
    union all select 'registration', 'inst.registrations', r.id::text from inst.registrations r join me on r.institution_id = me.id
    union all select 'details', 'inst.shg_details', s.id::text from inst.shg_details s join me on s.institution_id = me.id
    union all select 'details', 'inst.fpo_details', f.id::text from inst.fpo_details f join me on f.institution_id = me.id
    union all select 'link', 'inst.institution_links', l.id::text from inst.institution_links l join me on l.child_id = me.id or l.parent_id = me.id
  ),
  ev as (
    select x.entity, x.eid, e.at, e.action, e.after, e.actor_user_id,
           array(select k from jsonb_object_keys(coalesce(e.after, '{}'::jsonb)) k
                  where k not in ('updated_at', 'updated_by', 'row_version', 'geo_path', 'verified_by', 'verified_at', 'profile_completeness')
                  order by k) as keys
      from ents x
      join audit.events e on e.entity_type = x.t and e.entity_id = x.eid
     where e.action in ('insert', 'update')
  )
  select ev.at, ev.entity, ev.eid,
         case when ev.action = 'insert' and ev.after ->> 'import_batch_id' is not null then 'imported'
              when ev.action = 'insert' then 'created'
              when ev.after ? 'deleted_at' and ev.after ->> 'deleted_at' is not null then 'deleted'
              when ev.after ? 'trust_level' and ev.after ->> 'trust_level' = 'verified' then 'verified'
              when ev.after ? 'trust_level' and cardinality(ev.keys) = 1 then 'unverified'
              when ev.after ? 'valid_to' and ev.after ->> 'valid_to' is not null then 'closed'
              when ev.after ? 'import_batch_id' then 'imported'
              else 'edited' end,
         case when ev.action = 'insert' then '{}'::text[] else ev.keys end,
         case when ev.actor_user_id = auth.uid() or authz.can_read_profile(ev.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = ev.actor_user_id) end
    from ev
   where ev.action = 'insert' or cardinality(ev.keys) > 0
   order by ev.at desc, ev.entity
   limit 300;
$$;

comment on function inst.record_history(uuid) is 'Security definer (audit.events has no user grants). Events of one institution, its registrations, details and links (created, imported, edited with field names, verified, unverified, closed, deleted), only when the caller may read the institution (authz.can_reach inst.institution.read). Updates that change only computed columns are left out. Actor names only when the caller may read the profile or is the actor. Latest 300.';

revoke execute on function inst.district_for(text), inst.clean(text), inst.low_threshold(uuid), inst.record_history(uuid) from public;
grant execute on function inst.district_for(text), inst.clean(text), inst.low_threshold(uuid), inst.record_history(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Configuration and overview
-- ---------------------------------------------------------------------------------------------
create function portal.inst_types()
returns table (code text, name_en text, name_te text, plural_en text, plural_te text, short_en text, short_te text,
               sort_order integer, member_kinds text[], parent_types jsonb, geo_levels text[], details_kind text,
               registration_types text[], completeness_rules text[])
language sql
stable
security invoker
set search_path = ''
as $$
  select t.code, t.name_en, t.name_te, t.plural_en, t.plural_te, t.short_en, t.short_te, t.sort_order, t.member_kinds,
         t.parent_types, t.geo_levels, t.details_kind, t.registration_types, t.completeness_rules
    from inst.institution_types t
   where t.record_status = 'active' and t.deleted_at is null
   order by t.sort_order, t.code;
$$;

comment on function portal.inst_types() is 'Active institution types (configuration) in pyramid order: names, badges, allowed parents, geography levels, extension, registration types and completeness rules. Security invoker (members only).';

create function portal.inst_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  thr as (select inst.low_threshold(d.id) as v from d),
  i as (
    select i.*,
           exists (select 1 from inst.institution_links l where l.child_id = i.id and l.valid_to is null and l.deleted_at is null) as has_parent
      from inst.institutions i join d on i.district_id = d.id
     where i.deleted_at is null
  ),
  t as (select * from inst.institution_types where record_status = 'active' and deleted_at is null),
  mandals as (
    select g.id, g.name_en, g.name_te, g.path from geo.geo_units g join d on g.district_id = d.id
     where g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
  )
  select jsonb_build_object(
    'district', (select jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status) from d),
    'threshold', (select v from thr),
    'types', coalesce((
      select jsonb_agg(jsonb_build_object(
               'type_code', t.code,
               'total', (select count(*) from i where i.type_code = t.code),
               'active', (select count(*) from i where i.type_code = t.code and i.status = 'active'),
               'verified', (select count(*) from i where i.type_code = t.code and i.trust_level = 'verified'),
               'avg_completeness', (select round(avg(i.profile_completeness))::int from i where i.type_code = t.code),
               'low', (select count(*) from i, thr where i.type_code = t.code and i.profile_completeness < thr.v),
               'no_code', (select count(*) from i where i.type_code = t.code and i.official_code is null),
               'no_parent', case when jsonb_array_length(t.parent_types) = 0 then 0
                                 else (select count(*) from i where i.type_code = t.code and not i.has_parent) end)
             order by t.sort_order)
        from t), '[]'::jsonb),
    'members', jsonb_build_object(
      'shg_members', (select coalesce(sum(s.members_count), 0) from inst.shg_details s join i on i.id = s.institution_id
                       where s.deleted_at is null and i.status = 'active'),
      'shg_with_count', (select count(*) from inst.shg_details s join i on i.id = s.institution_id
                          where s.deleted_at is null and s.members_count is not null and i.status = 'active'),
      'shg_latest_as_of', (select max(s.members_as_of) from inst.shg_details s join i on i.id = s.institution_id where s.deleted_at is null),
      'fpo_shareholders', (select coalesce(sum(f.shareholders_count), 0) from inst.fpo_details f join i on i.id = f.institution_id
                            where f.deleted_at is null and i.status = 'active'),
      'fpo_with_count', (select count(*) from inst.fpo_details f join i on i.id = f.institution_id
                          where f.deleted_at is null and f.shareholders_count is not null and i.status = 'active')),
    'mandals', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'name_en', m.name_en, 'name_te', m.name_te,
               'counts', coalesce((select jsonb_object_agg(c.type_code, c.n) from (
                                     select i.type_code, count(*) as n from i where i.geo_path operator(extensions.<@) m.path group by i.type_code) c),
                                  '{}'::jsonb),
               'total', (select count(*) from i where i.geo_path operator(extensions.<@) m.path),
               'avg_completeness', (select round(avg(i.profile_completeness))::int from i where i.geo_path operator(extensions.<@) m.path),
               'low', (select count(*) from i, thr where i.geo_path operator(extensions.<@) m.path and i.profile_completeness < thr.v))
             order by m.name_en)
        from mandals m), '[]'::jsonb),
    'district_level', jsonb_build_object(
      'counts', coalesce((select jsonb_object_agg(c.type_code, c.n) from (
                            select i.type_code, count(*) as n from i
                             where not exists (select 1 from mandals m where i.geo_path operator(extensions.<@) m.path) group by i.type_code) c), '{}'::jsonb)),
    'flags', jsonb_build_object(
      'geo_mismatch', (select count(*) from inst.institution_links l join i on i.id = l.child_id
                        where l.geo_mismatch and l.valid_to is null and l.deleted_at is null),
      'no_parent', (select count(*) from i join t on t.code = i.type_code where jsonb_array_length(t.parent_types) > 0 and not i.has_parent),
      'no_code', (select count(*) from i where i.official_code is null),
      'low_completeness', (select count(*) from i, thr where i.profile_completeness < thr.v),
      'unverified', (select count(*) from i where i.trust_level <> 'verified'),
      'duplicates', (select coalesce(sum(g.n), 0) from (
                       select count(*) as n from i group by i.type_code, i.geo_unit_id, exchange.norm_name(i.name_en) having count(*) > 1) g)),
    'can', (select jsonb_build_object(
      'create_district', authz.can('inst.institution.create', d.id, null),
      'update_district', authz.can('inst.institution.update', d.id, null),
      'verify_district', authz.can('inst.institution.verify', d.id, null),
      'import', authz.can('exchange.import.run', d.id, null),
      'import_read', authz.can('exchange.import.read', d.id, null) or authz.can('exchange.import.run', d.id, null)
                     or authz.can('exchange.import.commit', d.id, null)) from d)
  )
  from d;
$$;

comment on function portal.inst_overview(text) is 'Institution Registry overview of a district (security invoker; only rows the caller can read): counts per type (total, active, verified, average completeness, below the threshold, without code, without parent), SHG member and FPO shareholder counts as reported, counts per mandal and at district level, data-quality flags (geography mismatches, missing parent, missing code, incomplete, unverified, possible duplicates) and what the caller may do district-wide. null = district not visible.';

-- ---------------------------------------------------------------------------------------------
-- Lists and records
-- ---------------------------------------------------------------------------------------------
create function portal.inst_list(p_district_code text, p_type_code text, p_mandal_id uuid, p_status text, p_completeness text,
                                 p_trust text, p_search text, p_limit integer, p_offset integer)
returns table (id uuid, official_code text, name_en text, name_te text, status text, trust_level text, profile_completeness integer,
               geo_level text, place_en text, place_te text, mandal_en text, mandal_te text, parent_id uuid, parent_name_en text,
               parent_name_te text, parent_code text, parent_type text, members_count integer, members_as_of date, child_count bigint,
               geo_mismatch boolean, updated_at timestamptz, total_count bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  q as (
    select '%' || replace(replace(replace(btrim(p_search), '\', '\\'), '%', '\%'), '_', '\_') || '%' as pat
     where nullif(btrim(p_search), '') is not null
  ),
  base as (
    select i.*
      from inst.institutions i join d on i.district_id = d.id
     where i.deleted_at is null and i.type_code = p_type_code
       and (p_mandal_id is null or i.geo_path operator(extensions.<@) (select g.path from geo.geo_units g where g.id = p_mandal_id))
       and (p_status is null or i.status = p_status)
       and (p_trust is null or i.trust_level::text = p_trust)
       and (p_completeness is null
            or (p_completeness = 'low' and i.profile_completeness < inst.low_threshold(i.district_id))
            or (p_completeness = 'partial' and i.profile_completeness >= inst.low_threshold(i.district_id) and i.profile_completeness < 100)
            or (p_completeness = 'complete' and i.profile_completeness = 100))
       and (not exists (select 1 from q) or i.name_en ilike (select pat from q) or i.name_te ilike (select pat from q)
            or i.official_code ilike (select pat from q))
  )
  select b.id, b.official_code, b.name_en, b.name_te, b.status, b.trust_level::text, b.profile_completeness,
         g.level, g.name_en, g.name_te, m.name_en, m.name_te,
         pl.parent_id, p.name_en, p.name_te, p.official_code, p.type_code,
         coalesce(s.members_count, f.shareholders_count), coalesce(s.members_as_of, f.shareholders_as_of),
         (select count(*) from inst.institution_links c where c.parent_id = b.id and c.valid_to is null and c.deleted_at is null),
         coalesce(pl.geo_mismatch, false), b.updated_at, count(*) over ()
    from base b
    left join geo.geo_units g on g.id = b.geo_unit_id
    left join lateral (select u.name_en, u.name_te from geo.geo_units u
                        where u.level = 'mandal' and b.geo_path operator(extensions.<@) u.path limit 1) m on true
    left join lateral (select l.parent_id, l.geo_mismatch from inst.institution_links l
                        where l.child_id = b.id and l.valid_to is null and l.deleted_at is null
                        order by (l.link_kind = 'member_of') desc, l.valid_from desc limit 1) pl on true
    left join inst.institutions p on p.id = pl.parent_id
    left join inst.shg_details s on s.institution_id = b.id and s.deleted_at is null
    left join inst.fpo_details f on f.institution_id = b.id and f.deleted_at is null
   order by b.name_en, b.id
   limit least(greatest(coalesce(p_limit, 50), 1), 200) offset greatest(coalesce(p_offset, 0), 0);
$$;

comment on function portal.inst_list(text, text, uuid, text, text, text, text, integer, integer) is 'One page of the institutions of one type in a district the caller can read, with filters (mandal, status, completeness low|partial|complete against the threshold, trust level, search in names and code) and per row: place and mandal, current parent, member or shareholder count with its date, number of current members (institutions), geography flag and the total row count. Limit 1-200 (default 50). Security invoker.';

create function portal.inst_get(p_district_code text, p_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'id', i.id, 'type_code', i.type_code, 'official_code', i.official_code, 'name_en', i.name_en, 'name_te', i.name_te,
    'formed_on', i.formed_on, 'status', i.status, 'profile_completeness', i.profile_completeness, 'trust_level', i.trust_level,
    'verified_at', i.verified_at,
    'verified_by_name', case when i.verified_by = auth.uid() or authz.can_read_profile(i.verified_by)
                             then (select p.full_name from iam.profiles p where p.id = i.verified_by) end,
    'source_system', i.source_system, 'import_batch_id', i.import_batch_id, 'row_version', i.row_version,
    'created_at', i.created_at, 'updated_at', i.updated_at,
    'updated_by_name', case when i.updated_by = auth.uid() or authz.can_read_profile(i.updated_by)
                            then (select p.full_name from iam.profiles p where p.id = i.updated_by) end,
    'own_last_change', i.updated_by is not distinct from auth.uid(),
    'geo', jsonb_build_object('id', g.id, 'level', g.level, 'name_en', g.name_en, 'name_te', g.name_te, 'lgd_code', g.lgd_code,
                              'mandal_id', m.id, 'mandal_en', m.name_en, 'mandal_te', m.name_te),
    'parents', coalesce((
      select jsonb_agg(jsonb_build_object('link_id', l.id, 'link_kind', l.link_kind, 'id', p.id, 'type_code', p.type_code,
                                          'name_en', p.name_en, 'name_te', p.name_te, 'official_code', p.official_code,
                                          'valid_from', l.valid_from, 'geo_mismatch', l.geo_mismatch)
                       order by (l.link_kind = 'member_of') desc, l.valid_from desc)
        from inst.institution_links l join inst.institutions p on p.id = l.parent_id
       where l.child_id = i.id and l.valid_to is null and l.deleted_at is null and p.deleted_at is null), '[]'::jsonb),
    'children', coalesce((
      select jsonb_object_agg(c.type_code, c.n) from (
        select k.type_code, count(*) as n from inst.institution_links l join inst.institutions k on k.id = l.child_id
         where l.parent_id = i.id and l.valid_to is null and l.deleted_at is null and k.deleted_at is null group by k.type_code) c), '{}'::jsonb),
    'details', (select to_jsonb(s) - array['district_id', 'geo_unit_id', 'geo_path', 'created_by', 'updated_by', 'verified_by']
                  from inst.shg_details s where s.institution_id = i.id and s.deleted_at is null),
    'fpo', (select to_jsonb(f) - array['district_id', 'geo_unit_id', 'geo_path', 'created_by', 'updated_by', 'verified_by']
              from inst.fpo_details f where f.institution_id = i.id and f.deleted_at is null),
    'registrations', (select count(*) from inst.registrations r where r.institution_id = i.id and r.deleted_at is null),
    'can', jsonb_build_object(
      'update', authz.can('inst.institution.update', i.district_id, i.geo_path),
      'verify', authz.can('inst.institution.verify', i.district_id, i.geo_path))
  )
    from inst.institutions i
    join core.districts d on d.id = i.district_id
    left join geo.geo_units g on g.id = i.geo_unit_id
    left join lateral (select u.id, u.name_en, u.name_te from geo.geo_units u
                        where u.level = 'mandal' and i.geo_path operator(extensions.<@) u.path limit 1) m on true
   where d.code = p_district_code and i.id = p_id and i.deleted_at is null;
$$;

comment on function portal.inst_get(text, uuid) is 'One institution the caller can read (null = not found in scope): profile, trust (who verified, when; whether the last change is the caller''s own), place and mandal, current parents, current members per type, SHG or FPO details, number of registrations, and what the caller may do with it. Security invoker.';

create function portal.inst_links(p_district_code text, p_id uuid)
returns table (link_id uuid, direction text, link_kind text, other_id uuid, other_type text, other_name_en text, other_name_te text,
               other_code text, valid_from date, valid_to date, geo_mismatch boolean, is_current boolean, note text)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.id, case when l.child_id = p_id then 'parent' else 'child' end, l.link_kind, o.id, o.type_code, o.name_en, o.name_te,
         o.official_code, l.valid_from, l.valid_to, l.geo_mismatch, l.valid_to is null, l.note
    from inst.institution_links l
    join core.districts d on d.id = l.district_id
    join inst.institutions o on o.id = case when l.child_id = p_id then l.parent_id else l.child_id end
   where d.code = p_district_code and (l.child_id = p_id or l.parent_id = p_id) and l.deleted_at is null and o.deleted_at is null
   order by (l.valid_to is null) desc, (l.child_id = p_id) desc, o.type_code, o.name_en, l.valid_from desc;
$$;

comment on function portal.inst_links(text, uuid) is 'Federation tab: every link of an institution the caller can read, as child (its parents) and as parent (its members), current first, with dates and the geography flag. Security invoker.';

create function portal.inst_registrations(p_district_code text, p_id uuid)
returns table (id uuid, registration_type text, authority text, number text, registered_on date, valid_until date,
               compliance_status text, note text, trust_level text, verified_at timestamptz, verified_by_name text,
               row_version integer, updated_at timestamptz, own_last_change boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.id, r.registration_type, r.authority, r.number, r.registered_on, r.valid_until, r.compliance_status, r.note,
         r.trust_level::text, r.verified_at,
         case when r.verified_by = auth.uid() or authz.can_read_profile(r.verified_by)
              then (select p.full_name from iam.profiles p where p.id = r.verified_by) end,
         r.row_version, r.updated_at, r.updated_by is not distinct from auth.uid()
    from inst.registrations r
    join core.districts d on d.id = r.district_id
   where d.code = p_district_code and r.institution_id = p_id and r.deleted_at is null
   order by r.registration_type;
$$;

comment on function portal.inst_registrations(text, uuid) is 'Registrations of an institution the caller can read, with trust level and who verified them. Security invoker.';

create function portal.inst_parent_options(p_district_code text, p_type_code text, p_geo_unit_id uuid, p_search text)
returns table (id uuid, type_code text, link_kind text, name_en text, name_te text, official_code text, place_en text,
               place_te text, contains_place boolean)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null),
  allowed as (
    select e ->> 'type' as type_code, e ->> 'link_kind' as link_kind
      from inst.institution_types t, jsonb_array_elements(t.parent_types) e where t.code = p_type_code
  ),
  here as (select g.path from geo.geo_units g where g.id = p_geo_unit_id)
  select p.id, p.type_code, a.link_kind, p.name_en, p.name_te, p.official_code, g.name_en, g.name_te,
         coalesce((select h.path operator(extensions.<@) p.geo_path from here h), false)
    from inst.institutions p
    join d on p.district_id = d.id
    join allowed a on a.type_code = p.type_code
    left join geo.geo_units g on g.id = p.geo_unit_id
   where p.deleted_at is null and p.status in ('active', 'dormant')
     and (nullif(btrim(p_search), '') is null or p.name_en ilike '%' || replace(replace(replace(btrim(p_search), '\', '\\'), '%', '\%'), '_', '\_') || '%'
          or p.official_code ilike '%' || replace(replace(replace(btrim(p_search), '\', '\\'), '%', '\%'), '_', '\_') || '%')
   order by 9 desc, p.name_en
   limit 300;
$$;

comment on function portal.inst_parent_options(text, text, uuid, text) is 'Valid parents for a new or edited institution of a type: active or dormant institutions of the same district whose type the type''s parent_types allow, with the link kind; those whose geography contains the given place first. Only institutions the caller can read (security invoker).';

create function portal.inst_history(p_district_code text, p_id uuid)
returns table (at timestamptz, entity text, entity_id text, event text, fields text[], actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.* from inst.record_history(p_id) h
   where exists (select 1 from inst.institutions i join core.districts d on d.id = i.district_id
                  where i.id = p_id and d.code = p_district_code);
$$;

comment on function portal.inst_history(text, uuid) is 'History tab of an institution (wrapper over inst.record_history; empty when the record is not visible). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Writes
-- ---------------------------------------------------------------------------------------------
create function portal.inst_save(
  p_district_code text, p_id uuid, p_row_version integer, p_type_code text, p_geo_unit_id uuid, p_official_code text,
  p_name_en text, p_name_te text, p_formed_on date, p_status text, p_parent_id uuid, p_details text)
returns table (saved_id uuid, saved_row_version integer)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := inst.district_for(p_district_code);
  v_type     inst.institution_types%rowtype;
  v_old      inst.institutions%rowtype;
  v_id       uuid;
  v_details  jsonb;
  v_kind     text;
  v_cur      uuid;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
begin
  select * into v_type from inst.institution_types t where t.code = p_type_code and t.deleted_at is null;
  if not found then
    raise exception using errcode = '22023', message = 'institutions: unknown institution type';
  end if;
  if inst.clean(p_name_en) is null then
    raise exception using errcode = '22023', message = 'institutions: the English name is required';
  end if;
  if p_status is null or p_status not in ('active', 'dormant', 'dissolved', 'merged') then
    raise exception using errcode = '22023', message = 'institutions: status must be active, dormant, dissolved or merged';
  end if;
  if p_geo_unit_id is null then
    raise exception using errcode = '22023', message = 'institutions: the place is required';
  end if;
  begin
    v_details := coalesce(nullif(btrim(p_details), ''), '{}')::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'institutions: details are not valid';
  end;
  if jsonb_typeof(v_details) <> 'object' then
    raise exception using errcode = '22023', message = 'institutions: details are not valid';
  end if;

  if p_id is null then
    insert into inst.institutions as i (district_id, geo_unit_id, type_code, official_code, name_en, name_te, formed_on, status)
    values (v_district, p_geo_unit_id, v_type.code, inst.clean(p_official_code), inst.clean(p_name_en), inst.clean(p_name_te), p_formed_on, p_status)
    returning i.id into v_id;
  else
    select * into v_old from inst.institutions i where i.id = p_id and i.deleted_at is null;
    if not found or v_old.district_id <> v_district or v_old.type_code <> v_type.code then
      raise exception using errcode = 'P0002', message = 'institutions: record not found in your scope';
    end if;
    if p_row_version is not null and v_old.row_version <> p_row_version then
      raise exception using errcode = '40001', message = 'institutions: someone else changed this record; reload it';
    end if;
    update inst.institutions i
       set geo_unit_id = p_geo_unit_id, official_code = inst.clean(p_official_code), name_en = inst.clean(p_name_en),
           name_te = inst.clean(p_name_te), formed_on = p_formed_on, status = p_status
     where i.id = p_id
       and (i.geo_unit_id, i.official_code, i.name_en, i.name_te, i.formed_on, i.status)
           is distinct from (p_geo_unit_id, inst.clean(p_official_code), inst.clean(p_name_en), inst.clean(p_name_te), p_formed_on, p_status);
    if not found and not exists (select 1 from inst.institutions i where i.id = p_id
                                  and authz.can('inst.institution.update', i.district_id, i.geo_path)) then
      raise exception using errcode = '42501', message = 'institutions: you cannot change this record';
    end if;
    v_id := p_id;
  end if;

  -- Parent: one current link per kind family; a new parent closes the old link (history kept).
  if jsonb_array_length(v_type.parent_types) > 0 then
    select l.parent_id into v_cur from inst.institution_links l
     where l.child_id = v_id and l.valid_to is null and l.deleted_at is null
     order by (l.link_kind = 'member_of') desc limit 1;
    if p_parent_id is distinct from v_cur then
      update inst.institution_links l set valid_to = v_today
       where l.child_id = v_id and l.parent_id = v_cur and l.valid_to is null and l.deleted_at is null;
      if p_parent_id is not null then
        select e ->> 'link_kind' into v_kind
          from inst.institutions p, jsonb_array_elements(v_type.parent_types) e
         where p.id = p_parent_id and e ->> 'type' = p.type_code limit 1;
        if v_kind is null then
          raise exception using errcode = '22023', message = 'institutions: this parent is not allowed for this type or not in your scope';
        end if;
        insert into inst.institution_links (district_id, parent_id, child_id, link_kind, valid_from)
        values (v_district, p_parent_id, v_id, v_kind, v_today);
      end if;
    end if;
  elsif p_parent_id is not null then
    raise exception using errcode = '22023', message = 'institutions: this type has no parent';
  end if;

  -- Type-specific details (counts with their as-of date).
  if v_type.details_kind = 'shg' and v_details <> '{}'::jsonb then
    update inst.shg_details s
       set members_count = (v_details ->> 'members_count')::integer, members_as_of = (v_details ->> 'members_as_of')::date,
           grade = inst.clean(v_details ->> 'grade'), meeting_frequency = inst.clean(v_details ->> 'meeting_frequency'),
           bank_linked = (v_details ->> 'bank_linked')::boolean
     where s.institution_id = v_id and s.deleted_at is null
       and (s.members_count, s.members_as_of, s.grade, s.meeting_frequency, s.bank_linked) is distinct from
           ((v_details ->> 'members_count')::integer, (v_details ->> 'members_as_of')::date, inst.clean(v_details ->> 'grade'),
            inst.clean(v_details ->> 'meeting_frequency'), (v_details ->> 'bank_linked')::boolean);
    if not found and not exists (select 1 from inst.shg_details s where s.institution_id = v_id and s.deleted_at is null) then
      insert into inst.shg_details (institution_id, district_id, members_count, members_as_of, grade, meeting_frequency, bank_linked)
      values (v_id, v_district, (v_details ->> 'members_count')::integer, (v_details ->> 'members_as_of')::date,
              inst.clean(v_details ->> 'grade'), inst.clean(v_details ->> 'meeting_frequency'), (v_details ->> 'bank_linked')::boolean);
    end if;
  elsif v_type.details_kind = 'fpo' and v_details <> '{}'::jsonb then
    update inst.fpo_details f
       set legal_form = inst.clean(v_details ->> 'legal_form'), shareholders_count = (v_details ->> 'shareholders_count')::integer,
           women_shareholders_count = (v_details ->> 'women_shareholders_count')::integer,
           shareholders_as_of = (v_details ->> 'shareholders_as_of')::date,
           share_capital_inr = (v_details ->> 'share_capital_inr')::numeric,
           commodities = coalesce(array(select inst.clean(x) from jsonb_array_elements_text(coalesce(v_details -> 'commodities', '[]')) x
                                         where inst.clean(x) is not null), '{}'),
           ceo_in_place = (v_details ->> 'ceo_in_place')::boolean,
           turnover_inr = (v_details ->> 'turnover_inr')::numeric, turnover_fy = inst.clean(v_details ->> 'turnover_fy')
     where f.institution_id = v_id and f.deleted_at is null
       and (f.legal_form, f.shareholders_count, f.women_shareholders_count, f.shareholders_as_of, f.share_capital_inr, f.commodities,
            f.ceo_in_place, f.turnover_inr, f.turnover_fy) is distinct from
           (inst.clean(v_details ->> 'legal_form'), (v_details ->> 'shareholders_count')::integer,
            (v_details ->> 'women_shareholders_count')::integer, (v_details ->> 'shareholders_as_of')::date,
            (v_details ->> 'share_capital_inr')::numeric,
            coalesce(array(select inst.clean(x) from jsonb_array_elements_text(coalesce(v_details -> 'commodities', '[]')) x
                            where inst.clean(x) is not null), '{}'),
            (v_details ->> 'ceo_in_place')::boolean, (v_details ->> 'turnover_inr')::numeric, inst.clean(v_details ->> 'turnover_fy'));
    if not found and not exists (select 1 from inst.fpo_details f where f.institution_id = v_id and f.deleted_at is null) then
      insert into inst.fpo_details (institution_id, district_id, legal_form, shareholders_count, women_shareholders_count,
                                    shareholders_as_of, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy)
      values (v_id, v_district, inst.clean(v_details ->> 'legal_form'), (v_details ->> 'shareholders_count')::integer,
              (v_details ->> 'women_shareholders_count')::integer, (v_details ->> 'shareholders_as_of')::date,
              (v_details ->> 'share_capital_inr')::numeric,
              coalesce(array(select inst.clean(x) from jsonb_array_elements_text(coalesce(v_details -> 'commodities', '[]')) x
                              where inst.clean(x) is not null), '{}'),
              (v_details ->> 'ceo_in_place')::boolean, (v_details ->> 'turnover_inr')::numeric, inst.clean(v_details ->> 'turnover_fy'));
    end if;
  end if;

  return query select i.id, i.row_version from inst.institutions i where i.id = v_id;
end;
$$;

comment on function portal.inst_save(text, uuid, integer, text, uuid, text, text, text, date, text, uuid, text) is 'Creates (id null) or edits an institution of a type: place (a unit of the district at a level the type allows, in the caller''s scope), official code (unique per district and type), names, formation date, status, parent (only an allowed parent type of the same district; a new parent closes the current link) and the type''s details as a JSON object (SHG: members_count, members_as_of, grade, meeting_frequency, bank_linked; FPO: legal_form, shareholder counts and date, share_capital_inr, commodities, ceo_in_place, turnover_inr, turnover_fy). row_version mismatch = 40001. Security invoker: RLS and the rule triggers decide.';

create function portal.inst_save_registration(
  p_district_code text, p_institution_id uuid, p_id uuid, p_row_version integer, p_registration_type text, p_authority text,
  p_number text, p_registered_on date, p_valid_until date, p_compliance_status text, p_note text, p_remove boolean)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := inst.district_for(p_district_code);
  v_old      inst.registrations%rowtype;
  v_id       uuid;
begin
  if not exists (select 1 from inst.institutions i where i.id = p_institution_id and i.district_id = v_district and i.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'institutions: record not found in your scope';
  end if;
  if p_id is not null then
    select * into v_old from inst.registrations r where r.id = p_id and r.institution_id = p_institution_id and r.deleted_at is null;
    if not found then
      raise exception using errcode = 'P0002', message = 'institutions: registration not found in your scope';
    end if;
    if p_row_version is not null and v_old.row_version <> p_row_version then
      raise exception using errcode = '40001', message = 'institutions: someone else changed this registration; reload it';
    end if;
  end if;
  if coalesce(p_remove, false) then
    if p_id is null then
      raise exception using errcode = '22023', message = 'institutions: nothing to remove';
    end if;
    update inst.registrations r set deleted_at = now(), record_status = 'deleted' where r.id = p_id;
    if not found then
      raise exception using errcode = '42501', message = 'institutions: you cannot change this registration';
    end if;
    return p_id;
  end if;
  if p_compliance_status is null or p_compliance_status not in ('compliant', 'due', 'overdue', 'unknown') then
    raise exception using errcode = '22023', message = 'institutions: compliance status must be compliant, due, overdue or unknown';
  end if;
  if p_id is null then
    insert into inst.registrations as r (institution_id, district_id, registration_type, authority, number, registered_on, valid_until,
                                         compliance_status, note)
    values (p_institution_id, v_district, p_registration_type, inst.clean(p_authority), inst.clean(p_number), p_registered_on,
            p_valid_until, p_compliance_status, inst.clean(p_note))
    returning r.id into v_id;
    return v_id;
  end if;
  update inst.registrations r
     set registration_type = p_registration_type, authority = inst.clean(p_authority), number = inst.clean(p_number),
         registered_on = p_registered_on, valid_until = p_valid_until, compliance_status = p_compliance_status, note = inst.clean(p_note)
   where r.id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'institutions: you cannot change this registration';
  end if;
  return p_id;
end;
$$;

comment on function portal.inst_save_registration(text, uuid, uuid, integer, text, text, text, date, date, text, text, boolean) is 'Adds (id null), edits or removes (soft delete, p_remove) a registration of an institution: type allowed by the institution type, authority, number, dates (registration not in the future, validity not before it) and compliance status. A change sends a verified registration back to reported. row_version mismatch = 40001. Security invoker.';

create function portal.inst_verify(p_district_code text, p_item text, p_id uuid, p_action text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := inst.district_for(p_district_code);
  v_level    core.trust_level;
  v_row      record;
begin
  if p_action is null or p_action not in ('verify', 'unverify') then
    raise exception using errcode = '22023', message = 'institutions: action must be verify or unverify';
  end if;
  v_level := case when p_action = 'verify' then 'verified'::core.trust_level else 'reported'::core.trust_level end;
  if p_item = 'institution' then
    select i.district_id, i.geo_path, i.trust_level, i.updated_by into v_row from inst.institutions i
     where i.id = p_id and i.district_id = v_district and i.deleted_at is null;
  elsif p_item = 'registration' then
    select r.district_id, r.geo_path, r.trust_level, r.updated_by into v_row from inst.registrations r
     where r.id = p_id and r.district_id = v_district and r.deleted_at is null;
  else
    raise exception using errcode = '22023', message = 'institutions: item must be institution or registration';
  end if;
  if v_row.district_id is null then
    raise exception using errcode = 'P0002', message = 'institutions: record not found in your scope';
  end if;
  if not authz.can('inst.institution.verify', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'institutions: verifying needs inst.institution.verify';
  end if;
  if p_action = 'verify' and v_row.trust_level = 'verified' then
    raise exception using errcode = '22023', message = 'institutions: already verified';
  end if;
  if p_action = 'unverify' and v_row.trust_level <> 'verified' then
    raise exception using errcode = '22023', message = 'institutions: not verified';
  end if;
  if p_item = 'institution' then
    -- The details are part of what is verified; their trust level follows the record.
    update inst.shg_details s set trust_level = v_level where s.institution_id = p_id and s.deleted_at is null and s.trust_level <> v_level;
    update inst.fpo_details f set trust_level = v_level where f.institution_id = p_id and f.deleted_at is null and f.trust_level <> v_level;
    update inst.institutions i set trust_level = v_level where i.id = p_id;
  else
    update inst.registrations r set trust_level = v_level where r.id = p_id;
  end if;
  return v_level::text;
end;
$$;

comment on function portal.inst_verify(text, text, uuid, text) is 'Moves an institution (with its details) or a registration between reported and verified. Needs inst.institution.verify over the row; the trust guard also refuses verifying your own last change (separation of duties) and verifying while changing data. Security invoker.';

revoke execute on function
  portal.inst_types(), portal.inst_overview(text), portal.inst_list(text, text, uuid, text, text, text, text, integer, integer),
  portal.inst_get(text, uuid), portal.inst_links(text, uuid), portal.inst_registrations(text, uuid),
  portal.inst_parent_options(text, text, uuid, text), portal.inst_history(text, uuid),
  portal.inst_save(text, uuid, integer, text, uuid, text, text, text, date, text, uuid, text),
  portal.inst_save_registration(text, uuid, uuid, integer, text, text, text, date, date, text, text, boolean),
  portal.inst_verify(text, text, uuid, text)
  from public;
grant execute on function
  portal.inst_types(), portal.inst_overview(text), portal.inst_list(text, text, uuid, text, text, text, text, integer, integer),
  portal.inst_get(text, uuid), portal.inst_links(text, uuid), portal.inst_registrations(text, uuid),
  portal.inst_parent_options(text, text, uuid, text), portal.inst_history(text, uuid),
  portal.inst_save(text, uuid, integer, text, uuid, text, text, text, date, text, uuid, text),
  portal.inst_save_registration(text, uuid, uuid, integer, text, text, text, date, date, text, text, boolean),
  portal.inst_verify(text, text, uuid, text)
  to authenticated, service_role;
