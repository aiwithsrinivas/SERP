-- Module: programmes + dashboard · Editable figures (owner request 29-Nov-2026; DATABASE_DESIGN §14.1.1, OPEN_DECISIONS
-- #160-#165). Every figure on the District overview can be updated by a holder of proj.aggregate.create: an *update*
-- is a NEW reported row (history kept, SERP reference rows untouched), and a reported row can be *corrected in place*
-- (value, as-of date, period, source) or *withdrawn with a reason* while it is still reported. A verified row is
-- corrected by a new row (or withdrawn by a verifier). Separation of duties: nobody verifies a figure they recorded or
-- last corrected.
-- Additive only: five nullable columns, one helper, one extra UPDATE policy, create-or-replace of the guard and of three
-- functions with unchanged signatures (dashboard_values, aggregate_reports, programme_achievement), three new functions.

-- ---------------------------------------------------------------------------------------------
-- Columns: who corrected / withdrew a reported row (history stays on the row; the audit log has every version)
-- ---------------------------------------------------------------------------------------------
alter table proj.aggregate_reports
  add column corrected_at     timestamptz,
  add column corrected_by     uuid references auth.users (id) on delete set null,
  add column withdrawn_at     timestamptz,
  add column withdrawn_by     uuid references auth.users (id) on delete set null,
  add column withdrawn_reason text check (withdrawn_reason is null or length(btrim(withdrawn_reason)) between 3 and 500);

comment on column proj.aggregate_reports.corrected_at is 'When a reported figure was last corrected in place (value, as-of date, period or source; set by the guard from the session). Null = never corrected.';
comment on column proj.aggregate_reports.corrected_by is 'auth.users id that last corrected the reported figure in place (set by the guard). That person cannot verify it.';
comment on column proj.aggregate_reports.withdrawn_at is 'When the figure was withdrawn (record_status inactive; set by the guard). A withdrawn figure is no longer shown anywhere but stays in the history.';
comment on column proj.aggregate_reports.withdrawn_by is 'auth.users id that withdrew the figure (set by the guard from the session).';
comment on column proj.aggregate_reports.withdrawn_reason is 'Why the figure was withdrawn (required on withdrawal, 3-500 characters).';

-- ---------------------------------------------------------------------------------------------
-- Helper: the values of a figure must match its indicator (used by the guard on insert and on correction)
-- ---------------------------------------------------------------------------------------------
create function proj.aggregate_check_values(p_indicator_code text, p_programme_id uuid, p_sector_code text,
                                            p_value numeric, p_target_value numeric, p_achieved_value numeric)
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_ind config.indicators%rowtype;
begin
  select * into v_ind from config.indicators i where i.code = p_indicator_code and i.deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'figures: unknown indicator';
  end if;
  if v_ind.dimension = 'programme' and (p_programme_id is null or p_sector_code is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator needs a programme (and no sector)';
  elsif v_ind.dimension = 'sector' and (p_sector_code is null or p_programme_id is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator needs a sector (and no programme)';
  elsif v_ind.dimension = 'none' and (p_programme_id is not null or p_sector_code is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator has no programme or sector';
  end if;
  if v_ind.shape = 'value' and (p_value is null or p_target_value is not null or p_achieved_value is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator takes one value';
  elsif v_ind.shape = 'pair' and (p_value is not null or p_target_value is null or p_achieved_value is null) then
    raise exception using errcode = '22023', message = 'figures: this indicator takes a target and an achieved value';
  end if;
  if coalesce(p_value, 0) < 0 or coalesce(p_target_value, 0) < 0 or coalesce(p_achieved_value, 0) < 0 then
    raise exception using errcode = '22023', message = 'figures: values are zero or more';
  end if;
  if v_ind.unit = 'count' and (coalesce(p_value, 0) <> trunc(coalesce(p_value, 0))
      or coalesce(p_target_value, 0) <> trunc(coalesce(p_target_value, 0))
      or coalesce(p_achieved_value, 0) <> trunc(coalesce(p_achieved_value, 0))) then
    raise exception using errcode = '22023', message = 'figures: a count is a whole number';
  end if;
  if v_ind.unit = 'percent' and (coalesce(p_value, 0) > 100 or coalesce(p_target_value, 0) > 100 or coalesce(p_achieved_value, 0) > 100) then
    raise exception using errcode = '22023', message = 'figures: a percentage is at most 100';
  end if;
  if p_programme_id is not null and not exists (select 1 from proj.programmes p where p.id = p_programme_id and p.deleted_at is null) then
    raise exception using errcode = '23503', message = 'figures: unknown programme';
  end if;
  return v_ind.unit;
end;
$$;

comment on function proj.aggregate_check_values(text, uuid, text, numeric, numeric, numeric) is 'Checks the values of a figure against its indicator (dimension: programme / sector / none; shape: value / pair; >= 0; whole counts; % <= 100; known programme) and returns the indicator''s unit. Raises 23503 / 22023 otherwise. Used by proj.tg_aggregate_guard on insert and on an in-place correction.';
revoke execute on function proj.aggregate_check_values(text, uuid, text, numeric, numeric, numeric) from public;
grant execute on function proj.aggregate_check_values(text, uuid, text, numeric, numeric, numeric) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Guard (replaced; same trigger): shape and trust ladder as before, plus correction and withdrawal of reported rows
-- ---------------------------------------------------------------------------------------------
create or replace function proj.tg_aggregate_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  -- What a correction may change, what a withdrawal may change, and what the triggers maintain.
  v_content   text[] := array['value', 'target_value', 'achieved_value', 'as_of', 'period_label', 'source_note_en', 'source_note_te'];
  v_withdraw  text[] := array['record_status', 'withdrawn_at', 'withdrawn_by', 'withdrawn_reason'];
  v_system    text[] := array['trust_level', 'verified_by', 'verified_at', 'created_at', 'created_by', 'updated_at',
                              'updated_by', 'row_version', 'corrected_at', 'corrected_by'];
  v_corrects  boolean;
  v_withdraws boolean;
  v_verifies  boolean;
begin
  if tg_op = 'UPDATE' then
    if v_uid is not null then
      if old.trust_level = 'reference' then
        raise exception using errcode = '42501', message = 'figures: reference figures are read-only';
      end if;
      if old.record_status <> 'active' or old.deleted_at is not null then
        raise exception using errcode = '42501', message = 'figures: a withdrawn figure cannot be changed; record a new figure instead';
      end if;
      -- Indicator, place, breakdown, unit, capture date, source system and quality flag never change after insert.
      if (to_jsonb(new) - (v_content || v_withdraw || v_system)) is distinct from (to_jsonb(old) - (v_content || v_withdraw || v_system)) then
        raise exception using errcode = '42501', message = 'figures: a recorded figure keeps its indicator, place and breakdown; record a new figure instead';
      end if;
      v_corrects := (select jsonb_object_agg(k, to_jsonb(new) -> k) from unnest(v_content) k)
                    is distinct from (select jsonb_object_agg(k, to_jsonb(old) -> k) from unnest(v_content) k);
      v_withdraws := new.record_status is distinct from old.record_status;
      v_verifies := new.trust_level is distinct from old.trust_level;
      if (v_corrects::int + v_withdraws::int + v_verifies::int) > 1 then
        raise exception using errcode = '42501', message = 'figures: correct, withdraw or verify, one step at a time';
      end if;

      if v_verifies then
        if not (old.trust_level = 'reported' and new.trust_level = 'verified') then
          raise exception using errcode = '42501', message = 'figures: only reported -> verified is possible here';
        end if;
        if not authz.can('proj.aggregate.verify', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'figures: verifying needs proj.aggregate.verify';
        end if;
        if old.created_by is not distinct from v_uid then
          raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you recorded';
        end if;
        if old.corrected_by is not distinct from v_uid then
          raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you corrected';
        end if;
        new.verified_by := v_uid;
        new.verified_at := now();
      else
        new.verified_by := old.verified_by;
        new.verified_at := old.verified_at;
      end if;

      if v_corrects then
        if old.trust_level <> 'reported' then
          raise exception using errcode = '42501', message = 'figures: only a reported figure can be corrected; record a new figure instead';
        end if;
        if not authz.can('proj.aggregate.create', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'figures: correcting a figure needs proj.aggregate.create';
        end if;
        perform proj.aggregate_check_values(new.indicator_code, new.programme_id, new.sector_code, new.value,
                                            new.target_value, new.achieved_value);
        if new.as_of > (now() at time zone 'Asia/Kolkata')::date then
          raise exception using errcode = '22023', message = 'figures: the as-of date cannot be in the future';
        end if;
        new.corrected_by := v_uid;
        new.corrected_at := now();
      else
        new.corrected_by := old.corrected_by;
        new.corrected_at := old.corrected_at;
      end if;

      if v_withdraws then
        if new.record_status <> 'inactive' then
          raise exception using errcode = '42501', message = 'figures: a figure can only be withdrawn here';
        end if;
        if length(btrim(coalesce(new.withdrawn_reason, ''))) < 3 then
          raise exception using errcode = '22023', message = 'figures: withdrawing a figure needs a reason';
        end if;
        if not (authz.can('proj.aggregate.verify', new.district_id, new.geo_path)
                or (old.trust_level = 'reported' and authz.can('proj.aggregate.create', new.district_id, new.geo_path))) then
          raise exception using errcode = '42501', message = 'figures: withdrawing needs proj.aggregate.create (reported) or proj.aggregate.verify';
        end if;
        new.withdrawn_reason := btrim(new.withdrawn_reason);
        new.withdrawn_by := v_uid;
        new.withdrawn_at := now();
      else
        new.withdrawn_reason := old.withdrawn_reason;
        new.withdrawn_by := old.withdrawn_by;
        new.withdrawn_at := old.withdrawn_at;
      end if;
    end if;
    return new;
  end if;

  -- INSERT
  new.unit := proj.aggregate_check_values(new.indicator_code, new.programme_id, new.sector_code, new.value,
                                          new.target_value, new.achieved_value);
  if v_uid is not null then
    -- Staff enter reported figures from the portal; reference figures come only from the seed / approved imports.
    if new.trust_level is distinct from 'reported'::core.trust_level then
      raise exception using errcode = '42501', message = 'figures: a new figure starts as reported';
    end if;
    if new.source_system <> 'portal' or new.import_batch_id is not null then
      raise exception using errcode = '42501', message = 'figures: figures entered in the portal have source_system portal';
    end if;
    if new.as_of > (now() at time zone 'Asia/Kolkata')::date then
      raise exception using errcode = '22023', message = 'figures: the as-of date cannot be in the future';
    end if;
    if new.record_status <> 'active' then
      raise exception using errcode = '42501', message = 'figures: a new figure starts active';
    end if;
    new.verified_by := null;
    new.verified_at := null;
    new.quality_flag := null;
    new.quality_note_en := null;
    new.corrected_by := null;
    new.corrected_at := null;
    new.withdrawn_by := null;
    new.withdrawn_at := null;
    new.withdrawn_reason := null;
  end if;
  return new;
end;
$$;

comment on function proj.tg_aggregate_guard() is 'BEFORE INSERT/UPDATE on proj.aggregate_reports: values must match the indicator (proj.aggregate_check_values; unit from the indicator). A signed-in user inserts only active reported rows with source_system portal (no future as-of date, no quality flag). Reference and withdrawn rows are read-only; indicator, place and breakdown never change. One step per update: correct a REPORTED row in place (value, as-of, period, source; proj.aggregate.create; corrected_by/at from the session), withdraw it with a reason (record_status inactive; reported: proj.aggregate.create or .verify, verified: .verify; withdrawn_by/at from the session), or verify it (reported -> verified; proj.aggregate.verify; not the creator, not the last corrector). System loads (no session) are not restricted.';

-- ---------------------------------------------------------------------------------------------
-- RLS: holders of proj.aggregate.create may update the district's ACTIVE REPORTED rows (correct / withdraw); the guard
-- decides which columns. The existing verify policy stays (permissive policies are OR-ed).
-- ---------------------------------------------------------------------------------------------
create policy aggregate_reports_update_correct on proj.aggregate_reports for update to authenticated
  using (district_id is not null and trust_level = 'reported' and record_status = 'active'
         and authz.can('proj.aggregate.create', district_id, geo_path))
  with check (district_id is not null and authz.can('proj.aggregate.create', district_id, geo_path));

-- ---------------------------------------------------------------------------------------------
-- Which figure a tile shows (replaced; same signature): the latest as-of date first; on the same date a district entry
-- (newest first) before a SERP capture; then trust, source and age. A verified figure no longer hides a newer district
-- entry: it stays among the alternatives (OPEN_DECISIONS #160, superseding #84).
-- ---------------------------------------------------------------------------------------------
create or replace function portal.dashboard_values(p_district_code text)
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
                      c.as_of desc,
                      (c.source_system = 'portal') desc,
                      case when c.source_system = 'portal' then c.created_at end desc nulls last,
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

comment on function portal.dashboard_values(text) is 'The figure each tile shows, per scope (district / state) x indicator x programme x sector, from the active rows the caller may read (security invoker): a register value first (indicators with method register), else the latest as_of; on the same date a district entry (source_system portal, newest first) before a SERP capture; then higher trust, source_system, newest. So a district update is shown at once with its trust badge, and older rows (a SERP reference or an earlier verified figure) are returned as alternatives (sources that disagree are shown, not hidden; OPEN_DECISIONS #160). Withdrawn rows are never shown. report_id is the drill-through target.';

-- Achievement of a scheme from aggregate figures: the same order as the tiles (replaced; same signature).
create or replace function proj.programme_achievement(p_district_id uuid, p_from date, p_to date)
returns table (programme_id uuid, geo_unit_id uuid, achieved_value numeric, unit text, method text, trust_level text,
               source_system text, source_note_en text, source_note_te text, as_of date, period_label text,
               report_id uuid, quality_flag text)
language sql
stable
security invoker
set search_path = ''
as $$
  with by_units as (
    select pd.programme_id
      from proj.programme_districts pd
     where pd.district_id = p_district_id and pd.deleted_at is null and pd.achievement_source = 'units'
  ),
  aggregates as (
    select r.programme_id, r.geo_unit_id, coalesce(r.achieved_value, r.value) as achieved_value, r.unit,
           r.trust_level::text as trust_level, r.source_system, r.source_note_en, r.source_note_te, r.as_of,
           r.period_label, r.id as report_id, r.quality_flag,
           row_number() over (
             partition by r.programme_id, r.geo_unit_id
             order by r.as_of desc,
                      (r.source_system = 'portal') desc,
                      case when r.source_system = 'portal' then r.created_at end desc nulls last,
                      proj.trust_rank(r.trust_level) desc, r.source_system, r.created_at desc, r.id) as rn
      from proj.aggregate_reports r
      join proj.programmes p on p.id = r.programme_id and p.measure_indicator_code = r.indicator_code and p.deleted_at is null
     where r.district_id = p_district_id and r.deleted_at is null and r.record_status = 'active'
       and (p_from is null or r.as_of >= p_from)
       and (p_to is null or r.as_of < p_to)
       and r.programme_id not in (select b.programme_id from by_units b)
  )
  select u.programme_id, u.geo_unit_id, u.achieved_value, 'count'::text, 'units'::text, coalesce(u.trust_level, 'reported'),
         'units'::text, u.source_note_en, null::text, u.as_of, null::text, null::uuid, null::text
    from proj.programme_unit_counts(p_district_id, p_from, p_to) u
   where u.programme_id in (select b.programme_id from by_units b)
  union all
  select a.programme_id, a.geo_unit_id, a.achieved_value, a.unit, 'aggregate'::text, a.trust_level, a.source_system,
         a.source_note_en, a.source_note_te, a.as_of, a.period_label, a.report_id, a.quality_flag
    from aggregates a
   where a.rn = 1;
$$;

comment on function proj.programme_achievement(uuid, date, date) is 'Achievement per programme x place (geo_unit_id null = district) of a district for [p_from, p_to) (null = no bound), never typed: method units = proj.programme_unit_counts for programmes the district counts from units (programme_districts.achievement_source); method aggregate = the active proj.aggregate_reports row of the programme''s measure indicator with as_of in the period that a tile would show (latest as_of; on the same date a district entry, newest first, before a SERP capture; then trust, source, newest; OPEN_DECISIONS #160). Security invoker: the RLS of every source applies.';

-- The figures list leaves withdrawn rows out (they stay reachable by id and in the history). Same signature.
create or replace function portal.aggregate_reports(p_district_code text, p_scope text, p_id uuid)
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
     and (p_id is not null or r.record_status = 'active')
     and (p_id is not null
          or (coalesce(p_scope, 'district') = 'district' and r.district_id = d.id)
          or (p_scope = 'state' and r.district_id is null)
          or p_scope = 'all')
     and (p_id is null or r.id = p_id)
   order by (r.district_id is null), r.indicator_code, p.sort_order nulls first, r.sector_code nulls first, r.as_of desc,
            r.created_at desc;
$$;

comment on function portal.aggregate_reports(text, text, uuid) is 'Active figures of a district (scope district, default), of the state (state) or both (all), or one row by id (district or state, withdrawn included), the rows the caller may read (security invoker). Creator and verifier names only when the caller may read that profile or is that person; created_by_me drives the separation of duties in the screen.';

-- ---------------------------------------------------------------------------------------------
-- History of a figure: every row of the same key (indicator x programme x sector x district/state, district level),
-- withdrawn ones included, newest first, with who recorded, corrected, verified and withdrew it.
-- ---------------------------------------------------------------------------------------------
create function portal.aggregate_history(p_district_code text, p_id uuid)
returns table (id uuid, scope text, indicator_code text, programme_code text, sector_code text, value numeric,
               target_value numeric, achieved_value numeric, unit text, as_of date, captured_on date, period_label text,
               source_system text, source_note_en text, source_note_te text, quality_flag text, trust_level text,
               record_status text, row_version integer, created_at timestamptz, created_by_name text,
               created_by_me boolean, corrected_at timestamptz, corrected_by_name text, corrected_by_me boolean,
               verified_at timestamptz, verified_by_name text, withdrawn_at timestamptz, withdrawn_by_name text,
               withdrawn_reason text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  k as (
    select r.district_id, r.indicator_code, r.programme_id, r.sector_code
      from proj.aggregate_reports r, d
     where r.id = p_id and r.deleted_at is null and r.geo_unit_id is null
       and (r.district_id = d.id or r.district_id is null)
  )
  select r.id, case when r.district_id is null then 'state' else 'district' end, r.indicator_code, p.code, r.sector_code,
         r.value, r.target_value, r.achieved_value, r.unit, r.as_of, r.captured_on, r.period_label, r.source_system,
         r.source_note_en, r.source_note_te, r.quality_flag, r.trust_level::text, r.record_status, r.row_version,
         r.created_at,
         case when r.created_by = auth.uid() or authz.can_read_profile(r.created_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.created_by) end,
         r.created_by is not null and r.created_by = auth.uid(),
         r.corrected_at,
         case when r.corrected_by = auth.uid() or authz.can_read_profile(r.corrected_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.corrected_by) end,
         r.corrected_by is not null and r.corrected_by = auth.uid(),
         r.verified_at,
         case when r.verified_by = auth.uid() or authz.can_read_profile(r.verified_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.verified_by) end,
         r.withdrawn_at,
         case when r.withdrawn_by = auth.uid() or authz.can_read_profile(r.withdrawn_by)
              then (select pr.full_name from iam.profiles pr where pr.id = r.withdrawn_by) end,
         r.withdrawn_reason
    from proj.aggregate_reports r
    join k on k.indicator_code = r.indicator_code
          and k.district_id is not distinct from r.district_id
          and k.programme_id is not distinct from r.programme_id
          and k.sector_code is not distinct from r.sector_code
    left join proj.programmes p on p.id = r.programme_id
   where r.deleted_at is null and r.geo_unit_id is null
   order by r.created_at desc, r.id;
$$;

comment on function portal.aggregate_history(text, uuid) is 'Every row (withdrawn included) with the same key as the given figure (indicator x programme x sector, the same district or the state, district level) that the caller may read (security invoker), newest first, with who recorded, corrected, verified and withdrew it (names only when the caller may read that profile or is that person) and the reason of a withdrawal. Empty when the figure is not visible.';

-- ---------------------------------------------------------------------------------------------
-- Correct a reported figure in place; withdraw a figure with a reason
-- ---------------------------------------------------------------------------------------------
create function portal.aggregate_correct(p_district_code text, p_id uuid, p_row_version integer, p_value numeric,
                                         p_target_value numeric, p_achieved_value numeric, p_as_of date,
                                         p_period_label text, p_source_note_en text, p_source_note_te text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_for(p_district_code);
  v_row      proj.aggregate_reports%rowtype;
  v_note     text := nullif(btrim(p_source_note_en), '');
begin
  select * into v_row from proj.aggregate_reports r
   where r.id = p_id and r.district_id = v_district and r.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'figures: figure not found in your scope';
  end if;
  if not authz.can('proj.aggregate.create', v_row.district_id, v_row.geo_path) then
    raise exception using errcode = '42501', message = 'figures: correcting a figure needs proj.aggregate.create';
  end if;
  if v_row.trust_level <> 'reported' or v_row.record_status <> 'active' then
    raise exception using errcode = '22023', message = 'figures: only a reported figure can be corrected';
  end if;
  if p_as_of is null then
    raise exception using errcode = '22023', message = 'figures: the as-of date is required';
  end if;
  if v_note is null then
    raise exception using errcode = '22023', message = 'figures: every figure needs its source (English)';
  end if;
  update proj.aggregate_reports r
     set value = p_value, target_value = p_target_value, achieved_value = p_achieved_value, as_of = p_as_of,
         period_label = nullif(btrim(p_period_label), ''), source_note_en = v_note,
         source_note_te = nullif(btrim(p_source_note_te), '')
   where r.id = p_id and r.row_version = coalesce(p_row_version, -1);
  if not found then
    raise exception using errcode = '40001', message = 'figures: the figure changed in the meantime';
  end if;
  return 'corrected';
end;
$$;

comment on function portal.aggregate_correct(text, uuid, integer, numeric, numeric, numeric, date, text, text, text) is 'Corrects a district-level REPORTED figure in place (value or target + achieved, as-of date, period, source; proj.aggregate.create; row_version must match, else 40001). Indicator, programme and sector stay; the guard checks the values again and stamps corrected_by/at, and the person who corrected it cannot verify it. Security invoker.';

create function portal.aggregate_withdraw(p_district_code text, p_id uuid, p_row_version integer, p_reason text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := proj.district_for(p_district_code);
  v_row      proj.aggregate_reports%rowtype;
  v_reason   text := nullif(btrim(p_reason), '');
begin
  select * into v_row from proj.aggregate_reports r
   where r.id = p_id and r.district_id = v_district and r.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'figures: figure not found in your scope';
  end if;
  if not (authz.can('proj.aggregate.verify', v_row.district_id, v_row.geo_path)
          or (v_row.trust_level = 'reported' and authz.can('proj.aggregate.create', v_row.district_id, v_row.geo_path))) then
    raise exception using errcode = '42501', message = 'figures: withdrawing needs proj.aggregate.create (reported) or proj.aggregate.verify';
  end if;
  if v_row.trust_level = 'reference' or v_row.record_status <> 'active' then
    raise exception using errcode = '22023', message = 'figures: only an active district figure can be withdrawn';
  end if;
  if v_reason is null or length(v_reason) < 3 then
    raise exception using errcode = '22023', message = 'figures: withdrawing a figure needs a reason';
  end if;
  update proj.aggregate_reports r
     set record_status = 'inactive', withdrawn_reason = v_reason
   where r.id = p_id and r.row_version = coalesce(p_row_version, -1);
  if not found then
    raise exception using errcode = '40001', message = 'figures: the figure changed in the meantime';
  end if;
  return 'withdrawn';
end;
$$;

comment on function portal.aggregate_withdraw(text, uuid, integer, text) is 'Withdraws an active district figure with a reason (3-500 characters): a reported one with proj.aggregate.create or .verify, a verified one with proj.aggregate.verify; reference rows never. record_status becomes inactive, so no tile shows it, and it stays in the history (row_version must match, else 40001). Security invoker.';

revoke execute on function
  portal.aggregate_history(text, uuid),
  portal.aggregate_correct(text, uuid, integer, numeric, numeric, numeric, date, text, text, text),
  portal.aggregate_withdraw(text, uuid, integer, text)
  from public;
grant execute on function
  portal.aggregate_history(text, uuid),
  portal.aggregate_correct(text, uuid, integer, numeric, numeric, numeric, date, text, text, text),
  portal.aggregate_withdraw(text, uuid, integer, text)
  to authenticated, service_role;
