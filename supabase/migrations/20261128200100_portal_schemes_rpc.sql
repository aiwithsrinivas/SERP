-- Module: schemes · Staff functions of the scheme catalogue, district programmes and targets (DATABASE_DESIGN §14.1.3).
-- Production calls them through supabase-js `.schema('portal').rpc(...)` with the user's session; the local stand-in calls
-- the same functions in PGlite with the same request.jwt.claims (ADR-22). config and proj stay unexposed.
-- Every function here is SECURITY INVOKER: the RLS of proj.*, config.*, geo.* and core.districts, the delegation checks
-- and the guards (proj.tg_target_guard, core.tg_trust_verify_guard, proj.tg_programme_guard) decide every row. Inputs
-- are validated here as well as in the portal. Names start with scheme_ / target_ (no new dashboard_ / aggregate_ name).

-- ---------------------------------------------------------------------------------------------
-- What the caller may do in a district
-- ---------------------------------------------------------------------------------------------
create function portal.scheme_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'financial_year', proj.financial_year_of((now() at time zone 'Asia/Kolkata')::date),
    'enabled_count', (select count(*) from proj.programme_districts pd
                       where pd.district_id = d.id and pd.status = 'enabled' and pd.deleted_at is null),
    'can', jsonb_build_object(
      'read', authz.can_reach('proj.programme.read', d.id, null),
      'manage_catalogue', authz.can('proj.programme.manage', null, null) and authz.delegated('programme.catalogue.manage', null),
      'enable', authz.can('proj.programme_district.manage', d.id, null) and authz.delegated('programme.enable', d.id),
      'targets_read', authz.can_reach('proj.target.read', d.id, null),
      'targets_set', authz.can('proj.target.set', d.id, null) and authz.delegated('target.set', d.id),
      'targets_verify', authz.can('proj.target.verify', d.id, null),
      'figures_read', authz.can('proj.aggregate.read', d.id, null)
    )
  )
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.scheme_overview(text) is 'Scheme screens of a district (security invoker): district, current financial year (IST), number of enabled programmes, and what the caller may do district-wide (read, manage the state catalogue, enable, read / set / verify targets, read figures). Delegable powers count only with their delegation allow. null = district not visible.';

-- ---------------------------------------------------------------------------------------------
-- The catalogue with the district's settings
-- ---------------------------------------------------------------------------------------------
create function portal.scheme_catalogue(p_district_code text, p_programme_code text)
returns table (code text, category_code text, name_en text, name_te text, full_name_en text, name_confirmed boolean,
               name_note_en text, sector_code text, beneficiary_type text, funding_source_en text,
               eligibility_summary_en text, eligibility_summary_te text, facts_source_en text, stages jsonb,
               measure_indicator_code text, sort_order integer, record_status text, row_version integer,
               district_status text, local_name_en text, local_name_te text, achievement_source text,
               district_note_en text, district_row_version integer, district_updated_at timestamptz, target_count bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.code, p.category_code, p.name_en, p.name_te, p.full_name_en, p.name_confirmed, p.name_note_en, p.sector_code,
         p.beneficiary_type, p.funding_source_en, p.eligibility_summary_en, p.eligibility_summary_te, p.facts_source_en,
         p.stages, p.measure_indicator_code, p.sort_order, p.record_status, p.row_version,
         pd.status, pd.local_name_en, pd.local_name_te, pd.achievement_source, pd.note_en, pd.row_version, pd.updated_at,
         (select count(*) from proj.targets t where t.programme_id = p.id and t.district_id = d.id and t.deleted_at is null)
    from core.districts d
    cross join proj.programmes p
    left join proj.programme_districts pd on pd.programme_id = p.id and pd.district_id = d.id and pd.deleted_at is null
   where d.code = p_district_code and d.deleted_at is null
     and p.deleted_at is null
     and (nullif(btrim(p_programme_code), '') is null or p.code = btrim(p_programme_code))
   order by p.category_code, p.sort_order, p.code;
$$;

comment on function portal.scheme_catalogue(text, text) is 'Live programmes (all, or the one with that code) with catalogue facts, stages, measure indicator, record status and row version, plus the district''s settings (status, local names, achievement source, note, row version) and its number of live targets. Security invoker: programmes for members; district rows and targets as their RLS allows.';

create function portal.scheme_set_district(p_district_code text, p_programme_code text, p_status text, p_local_name_en text,
                                           p_local_name_te text, p_note_en text, p_row_version integer)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district  uuid := proj.district_for(p_district_code);
  v_programme uuid;
  v_row       proj.programme_districts%rowtype;
begin
  if not (authz.can('proj.programme_district.manage', v_district, null) and authz.delegated('programme.enable', v_district)) then
    raise exception using errcode = '42501', message = 'schemes: enabling a scheme needs proj.programme_district.manage (delegated programme.enable)';
  end if;
  if p_status is null or p_status not in ('enabled', 'disabled') then
    raise exception using errcode = '22023', message = 'schemes: status is enabled or disabled';
  end if;
  select p.id into v_programme from proj.programmes p
   where p.code = btrim(p_programme_code) and p.deleted_at is null and p.record_status = 'active';
  if v_programme is null then
    raise exception using errcode = '22023', message = 'schemes: not a known scheme';
  end if;
  select * into v_row from proj.programme_districts pd
   where pd.district_id = v_district and pd.programme_id = v_programme and pd.deleted_at is null;
  if not found then
    if p_row_version is not null then
      raise exception using errcode = '40001', message = 'schemes: the scheme setting changed in the meantime';
    end if;
    insert into proj.programme_districts (district_id, programme_id, status, local_name_en, local_name_te, note_en)
    values (v_district, v_programme, p_status, nullif(btrim(p_local_name_en), ''), nullif(btrim(p_local_name_te), ''),
            nullif(btrim(p_note_en), ''));
  else
    update proj.programme_districts pd
       set status = p_status,
           local_name_en = nullif(btrim(p_local_name_en), ''),
           local_name_te = nullif(btrim(p_local_name_te), ''),
           note_en = nullif(btrim(p_note_en), '')
     where pd.id = v_row.id and pd.row_version = coalesce(p_row_version, -1);
    if not found then
      raise exception using errcode = '40001', message = 'schemes: the scheme setting changed in the meantime';
    end if;
  end if;
  return p_status;
end;
$$;

comment on function portal.scheme_set_district(text, text, text, text, text, text, integer) is 'Enables or disables a scheme for the district with its local labels and a note: inserts the first time (row_version null), else updates when row_version matches (40001 otherwise). Needs proj.programme_district.manage plus delegated programme.enable (RLS checks again). The achievement source is not changed here. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Targets and achievement
-- ---------------------------------------------------------------------------------------------
create function portal.scheme_targets(p_district_code text, p_programme_code text, p_financial_year text, p_id uuid)
returns table (id uuid, programme_code text, geo_unit_id uuid, geo_level text, geo_name_en text, geo_name_te text,
               financial_year text, quarter smallint, target_value numeric, unit text, source_note_en text,
               source_note_te text, trust_level text, row_version integer, created_at timestamptz, created_by_name text,
               created_by_me boolean, updated_at timestamptz, updated_by_name text, last_changed_by_me boolean,
               verified_at timestamptz, verified_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select t.id, p.code, t.geo_unit_id, g.level, g.name_en, g.name_te, t.financial_year, t.quarter, t.target_value, t.unit,
         t.source_note_en, t.source_note_te, t.trust_level::text, t.row_version, t.created_at,
         case when t.created_by = auth.uid() or authz.can_read_profile(t.created_by)
              then (select pr.full_name from iam.profiles pr where pr.id = t.created_by) end,
         t.created_by is not null and t.created_by = auth.uid(),
         t.updated_at,
         case when t.updated_by = auth.uid() or authz.can_read_profile(t.updated_by)
              then (select pr.full_name from iam.profiles pr where pr.id = t.updated_by) end,
         coalesce(t.updated_by, t.created_by) is not null and coalesce(t.updated_by, t.created_by) = auth.uid(),
         t.verified_at,
         case when t.verified_by = auth.uid() or authz.can_read_profile(t.verified_by)
              then (select pr.full_name from iam.profiles pr where pr.id = t.verified_by) end
    from proj.targets t
    join core.districts d on d.id = t.district_id and d.code = p_district_code and d.deleted_at is null
    join proj.programmes p on p.id = t.programme_id
    left join geo.geo_units g on g.id = t.geo_unit_id
   where t.deleted_at is null
     and (nullif(btrim(p_programme_code), '') is null or p.code = btrim(p_programme_code))
     and (nullif(btrim(p_financial_year), '') is null or t.financial_year = btrim(p_financial_year))
     and (p_id is null or t.id = p_id)
   order by p.category_code, p.sort_order, t.financial_year desc, t.quarter nulls first, (t.geo_unit_id is not null), g.name_en;
$$;

comment on function portal.scheme_targets(text, text, text, uuid) is 'Live targets of the district the caller may read (security invoker: district-level rows and one''s own mandal), optionally for one scheme, one financial year or one row, with place, trust, and creator / last editor / verifier names when the caller may see them; created_by_me and last_changed_by_me drive the separation of duties in the screen.';

create function portal.scheme_achievement(p_district_code text, p_programme_code text, p_financial_year text, p_quarter integer)
returns table (programme_code text, geo_unit_id uuid, geo_name_en text, geo_name_te text, achieved_value numeric, unit text,
               method text, trust_level text, source_system text, source_note_en text, source_note_te text, as_of date,
               period_label text, report_id uuid, quality_flag text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select d.id from core.districts d where d.code = p_district_code and d.deleted_at is null
  ),
  b as (
    select case when nullif(btrim(p_financial_year), '') is null then null
                else proj.period_bounds(btrim(p_financial_year), p_quarter) end as r
  )
  select p.code, a.geo_unit_id, g.name_en, g.name_te, a.achieved_value, a.unit, a.method, a.trust_level, a.source_system,
         a.source_note_en, a.source_note_te, a.as_of, a.period_label, a.report_id, a.quality_flag
    from d
    cross join b
    cross join lateral proj.programme_achievement(d.id, lower(b.r), upper(b.r)) a
    join proj.programmes p on p.id = a.programme_id
    left join geo.geo_units g on g.id = a.geo_unit_id
   where (nullif(btrim(p_financial_year), '') is null or b.r is not null)
     and (nullif(btrim(p_programme_code), '') is null or p.code = btrim(p_programme_code))
   order by p.category_code, p.sort_order, (a.geo_unit_id is not null), g.name_en;
$$;

comment on function portal.scheme_achievement(text, text, text, integer) is 'Achievement of the district (proj.programme_achievement; never typed) for a financial year (and quarter) or for any date when no year is given, optionally for one scheme, with place names. No rows for an invalid period. Security invoker.';

create function portal.target_save(p_district_code text, p_programme_code text, p_geo_unit_id uuid, p_financial_year text,
                                   p_quarter integer, p_target_value numeric, p_source_note_en text, p_source_note_te text,
                                   p_id uuid, p_row_version integer)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district  uuid := proj.district_for(p_district_code);
  v_programme uuid;
  v_path      extensions.ltree;
  v_row       proj.targets%rowtype;
  v_id        uuid;
  v_note      text := nullif(btrim(p_source_note_en), '');
begin
  if p_target_value is null or p_target_value < 0 then
    raise exception using errcode = '22023', message = 'targets: the target is a number, zero or more';
  end if;
  if v_note is null then
    raise exception using errcode = '22023', message = 'targets: every target needs its source (English)';
  end if;

  if p_id is not null then
    select * into v_row from proj.targets t where t.id = p_id and t.district_id = v_district and t.deleted_at is null;
    if not found then
      raise exception using errcode = '42501', message = 'targets: target not found in your scope';
    end if;
    if not (authz.can('proj.target.set', v_district, v_row.geo_path) and authz.delegated('target.set', v_district)) then
      raise exception using errcode = '42501', message = 'targets: setting a target needs proj.target.set (delegated target.set)';
    end if;
    update proj.targets t
       set target_value = p_target_value, source_note_en = v_note, source_note_te = nullif(btrim(p_source_note_te), '')
     where t.id = p_id and t.row_version = coalesce(p_row_version, -1);
    if not found then
      raise exception using errcode = '40001', message = 'targets: the target changed in the meantime';
    end if;
    return p_id;
  end if;

  select p.id into v_programme from proj.programmes p
   where p.code = btrim(p_programme_code) and p.deleted_at is null and p.record_status = 'active';
  if v_programme is null then
    raise exception using errcode = '22023', message = 'targets: not a known scheme';
  end if;
  if not proj.valid_financial_year(btrim(p_financial_year)) or (p_quarter is not null and p_quarter not between 1 and 4) then
    raise exception using errcode = '22023', message = 'targets: not a valid financial year or quarter';
  end if;
  if p_geo_unit_id is not null then
    select g.path into v_path from geo.geo_units g
     where g.id = p_geo_unit_id and g.district_id = v_district and g.level = 'mandal' and g.deleted_at is null and g.valid_to is null;
    if v_path is null then
      raise exception using errcode = '22023', message = 'targets: a target is for the district or one of its mandals';
    end if;
  end if;
  if not (authz.can('proj.target.set', v_district, v_path) and authz.delegated('target.set', v_district)) then
    raise exception using errcode = '42501', message = 'targets: setting a target needs proj.target.set (delegated target.set)';
  end if;
  if exists (select 1 from proj.targets t
              where t.district_id = v_district and t.programme_id = v_programme and t.deleted_at is null
                and t.geo_unit_id is not distinct from p_geo_unit_id and t.financial_year = btrim(p_financial_year)
                and t.quarter is not distinct from p_quarter::smallint) then
    raise exception using errcode = '23505', message = 'targets: a target for this place and period exists; change it instead';
  end if;
  insert into proj.targets (district_id, geo_unit_id, programme_id, financial_year, quarter, target_value, unit,
                            source_note_en, source_note_te, trust_level, source_system)
  values (v_district, p_geo_unit_id, v_programme, btrim(p_financial_year), p_quarter::smallint, p_target_value, 'count',
          v_note, nullif(btrim(p_source_note_te), ''), 'reported', 'portal')
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.target_save(text, text, uuid, text, integer, numeric, text, text, uuid, integer) is 'Sets a reported target for the district or one of its mandals (id null; 23505 when one exists for that place and period) or changes its value and source (id + row_version, else 40001; a verified target goes back to reported). Needs proj.target.set over the place plus delegated target.set; the scheme must be enabled for the district and have a measure (proj.tg_target_guard: unit from the measure, whole counts, % <= 100). The source note is required. Security invoker.';

create function portal.target_verify(p_district_code text, p_id uuid, p_row_version integer)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_for(p_district_code);
  v_row      proj.targets%rowtype;
begin
  select * into v_row from proj.targets t where t.id = p_id and t.district_id = v_district and t.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'targets: target not found in your scope';
  end if;
  if not authz.can('proj.target.verify', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'targets: verifying needs proj.target.verify';
  end if;
  if v_row.trust_level <> 'reported' then
    raise exception using errcode = '22023', message = 'targets: only a reported target can be verified';
  end if;
  if coalesce(v_row.updated_by, v_row.created_by) is not distinct from auth.uid() then
    raise exception using errcode = '42501', message = 'targets: you cannot verify a target you set or last changed';
  end if;
  update proj.targets t set trust_level = 'verified'
   where t.id = p_id and t.row_version = coalesce(p_row_version, -1);
  if not found then
    raise exception using errcode = '40001', message = 'targets: the target changed in the meantime';
  end if;
  return 'verified';
end;
$$;

comment on function portal.target_verify(text, uuid, integer) is 'reported -> verified (proj.target.verify; not the person who set or last changed it; row_version must match, else 40001). Permission first (42501), then the state (22023); core.tg_trust_verify_guard enforces it again and stamps verified_by/at from the session. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- The state master: add or change a programme (Super Admin, or a delegated State Admin)
-- ---------------------------------------------------------------------------------------------
create function portal.scheme_catalogue_save(p_programme_code text, p_row_version integer, p_category_code text, p_name_en text,
                                             p_name_te text, p_full_name_en text, p_name_confirmed boolean,
                                             p_sector_code text, p_beneficiary_type text, p_funding_source_en text,
                                             p_eligibility_summary_en text, p_eligibility_summary_te text,
                                             p_facts_source_en text, p_measure_indicator_code text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_code    text := btrim(coalesce(p_programme_code, ''));
  v_sector  text := nullif(btrim(p_sector_code), '');
  v_benef   text := nullif(btrim(p_beneficiary_type), '');
  v_fund    text := nullif(btrim(p_funding_source_en), '');
  v_elig_en text := nullif(btrim(p_eligibility_summary_en), '');
  v_elig_te text := nullif(btrim(p_eligibility_summary_te), '');
  v_facts   text := nullif(btrim(p_facts_source_en), '');
  v_measure text := nullif(btrim(p_measure_indicator_code), '');
begin
  if not (authz.can('proj.programme.manage', null, null) and authz.delegated('programme.catalogue.manage', null)) then
    raise exception using errcode = '42501', message = 'schemes: the scheme catalogue is state master data (Super Admin, or a delegated State Admin)';
  end if;
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'schemes: the English name is required';
  end if;
  if (v_sector is not null or v_benef is not null or v_fund is not null or v_elig_en is not null or v_elig_te is not null)
     and v_facts is null then
    raise exception using errcode = '22023', message = 'schemes: catalogue facts need their source';
  end if;
  if p_row_version is null then
    if v_code !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' or length(v_code) > 80 then
      raise exception using errcode = '22023', message = 'schemes: the code is lower-case words joined by dots (e.g. farm.new_scheme)';
    end if;
    if exists (select 1 from proj.programmes p where p.code = v_code) then
      raise exception using errcode = '23505', message = 'schemes: a scheme with this code exists';
    end if;
    if coalesce(btrim(p_category_code), '') !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' then
      raise exception using errcode = '22023', message = 'schemes: choose the category';
    end if;
    insert into proj.programmes (code, category_code, name_en, name_te, full_name_en, name_confirmed, sector_code,
                                 beneficiary_type, funding_source_en, eligibility_summary_en, eligibility_summary_te,
                                 facts_source_en, measure_indicator_code, sort_order, source_system)
    values (v_code, btrim(p_category_code), btrim(p_name_en), nullif(btrim(p_name_te), ''), nullif(btrim(p_full_name_en), ''),
            coalesce(p_name_confirmed, false), v_sector, v_benef, v_fund, v_elig_en, v_elig_te, v_facts, v_measure,
            coalesce((select max(p.sort_order) + 10 from proj.programmes p where p.category_code = btrim(p_category_code)), 10),
            'portal');
    return v_code;
  end if;
  update proj.programmes p
     set name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), full_name_en = nullif(btrim(p_full_name_en), ''),
         name_confirmed = coalesce(p_name_confirmed, p.name_confirmed), sector_code = v_sector, beneficiary_type = v_benef,
         funding_source_en = v_fund, eligibility_summary_en = v_elig_en, eligibility_summary_te = v_elig_te,
         facts_source_en = v_facts, measure_indicator_code = v_measure
   where p.code = v_code and p.deleted_at is null and p.row_version = p_row_version;
  if not found then
    raise exception using errcode = '40001', message = 'schemes: the scheme changed in the meantime';
  end if;
  return v_code;
end;
$$;

comment on function portal.scheme_catalogue_save(text, integer, text, text, text, text, boolean, text, text, text, text, text, text, text) is 'State master (CORE_FOUNDATION §12): adds a programme (row_version null, new permanent code, category) or changes its names and catalogue facts (row_version must match, else 40001). Needs proj.programme.manage at state level plus delegated programme.catalogue.manage (Super Admin only until delegated); a fact needs its source note. The category and code of an existing programme do not change here. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.scheme_overview(text), portal.scheme_catalogue(text, text),
  portal.scheme_set_district(text, text, text, text, text, text, integer),
  portal.scheme_targets(text, text, text, uuid), portal.scheme_achievement(text, text, text, integer),
  portal.target_save(text, text, uuid, text, integer, numeric, text, text, uuid, integer),
  portal.target_verify(text, uuid, integer),
  portal.scheme_catalogue_save(text, integer, text, text, text, text, boolean, text, text, text, text, text, text, text)
  from public;
grant execute on function
  portal.scheme_overview(text), portal.scheme_catalogue(text, text),
  portal.scheme_set_district(text, text, text, text, text, text, integer),
  portal.scheme_targets(text, text, text, uuid), portal.scheme_achievement(text, text, text, integer),
  portal.target_save(text, text, uuid, text, integer, numeric, text, text, uuid, integer),
  portal.target_verify(text, uuid, integer),
  portal.scheme_catalogue_save(text, integer, text, text, text, text, boolean, text, text, text, text, text, text, text)
  to authenticated, service_role;
