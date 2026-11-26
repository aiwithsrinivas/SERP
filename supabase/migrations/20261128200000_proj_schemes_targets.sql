-- Module: schemes · Scheme catalogue, district programmes and targets, slice 1 (roadmap 4a; DATABASE_DESIGN §14.1.3).
-- Catalogue facts on proj.programmes (additive columns with defaults; schemes stay DATA, ADR-17, CLAUDE.md principle 5),
-- which programmes a district runs (proj.programme_districts, a delegated capability, §7.2), and targets per programme x
-- place (district / mandal) x period (proj.targets, trust ladder reported -> verified by a second person; never
-- pre-filled). Achievement is never typed: proj.programme_achievement reads proj.aggregate_reports now, and units of the
-- project spine through the hook proj.programme_unit_counts (a stub here; replaced after the spine merge).
-- The schemas config and proj stay unexposed: the portal uses the security-invoker portal.scheme_* / portal.target_*
-- functions (next migration). Additive only; the two proj.programmes write policies are ALTERed (not dropped).

-- ---------------------------------------------------------------------------------------------
-- Helpers: financial years, periods, stage lists (pure)
-- ---------------------------------------------------------------------------------------------
create function proj.valid_financial_year(p_financial_year text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(p_financial_year ~ '^20[0-9]{2}-[0-9]{2}$'
                  and (substr(p_financial_year, 3, 2)::integer + 1) % 100 = substr(p_financial_year, 6, 2)::integer, false);
$$;

comment on function proj.valid_financial_year(text) is 'True for a financial year written YYYY-YY with consecutive years (e.g. 2026-27, April 2026 to March 2027).';

create function proj.financial_year_of(p_day date)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when extract(month from p_day) >= 4
              then format('%s-%s', extract(year from p_day)::integer, lpad(((extract(year from p_day)::integer + 1) % 100)::text, 2, '0'))
              else format('%s-%s', extract(year from p_day)::integer - 1, lpad((extract(year from p_day)::integer % 100)::text, 2, '0'))
         end;
$$;

comment on function proj.financial_year_of(date) is 'Financial year (YYYY-YY, from 1 April) of a date. Callers pass the IST date.';

create function proj.period_bounds(p_financial_year text, p_quarter integer)
returns daterange
language sql
immutable
set search_path = ''
as $$
  select case
           when not proj.valid_financial_year(p_financial_year) or (p_quarter is not null and p_quarter not between 1 and 4) then null
           else daterange(
             (make_date(left(p_financial_year, 4)::integer, 4, 1) + make_interval(months => 3 * (coalesce(p_quarter, 1) - 1)))::date,
             (make_date(left(p_financial_year, 4)::integer, 4, 1) + make_interval(months => case when p_quarter is null then 12 else 3 * p_quarter end))::date,
             '[)')
         end;
$$;

comment on function proj.period_bounds(text, integer) is 'Date range [from, to) of a financial year (quarter null) or of one of its quarters (Q1 Apr-Jun, Q2 Jul-Sep, Q3 Oct-Dec, Q4 Jan-Mar); null for an invalid period.';

create function proj.valid_stages(p_stages jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    jsonb_typeof(p_stages) = 'array'
    and jsonb_array_length(p_stages) <= 20
    and not exists (
      select 1 from jsonb_array_elements(p_stages) e
       where jsonb_typeof(e) <> 'object'
          or coalesce(e ->> 'code', '') !~ '^[a-z][a-z0-9_]*$'
          or length(e ->> 'code') > 40
          or coalesce(length(e ->> 'name_en'), 0) not between 1 and 80
          or (e ? 'name_te' and jsonb_typeof(e -> 'name_te') not in ('string', 'null'))
          or (e ? 'name_te' and length(coalesce(e ->> 'name_te', '')) > 120)
          or (e ? 'counts_as_achievement' and jsonb_typeof(e -> 'counts_as_achievement') <> 'boolean')
          or exists (select 1 from jsonb_object_keys(e) k where k not in ('code', 'name_en', 'name_te', 'counts_as_achievement')))
    and (select count(distinct e ->> 'code') from jsonb_array_elements(p_stages) e) = jsonb_array_length(p_stages),
    false);
$$;

comment on function proj.valid_stages(jsonb) is 'Check of proj.programmes.stages: an array of at most 20 objects {code (word, unique), name_en (1-80), name_te?, counts_as_achievement?} and nothing else.';

-- ---------------------------------------------------------------------------------------------
-- proj.programmes: catalogue facts (additive columns; existing rows keep their values)
-- ---------------------------------------------------------------------------------------------
alter table proj.programmes
  add column sector_code            text check (sector_code is null or (sector_code ~ '^[a-z][a-z0-9_]*$' and length(sector_code) <= 40)),
  add column beneficiary_type       text check (beneficiary_type is null or beneficiary_type in ('member', 'shg', 'vo', 'fpo', 'enterprise', 'farmer', 'household')),
  add column funding_source_en      text check (funding_source_en is null or length(btrim(funding_source_en)) between 1 and 300),
  add column eligibility_summary_en text check (eligibility_summary_en is null or length(btrim(eligibility_summary_en)) between 1 and 2000),
  add column eligibility_summary_te text check (eligibility_summary_te is null or length(btrim(eligibility_summary_te)) between 1 and 3000),
  add column facts_source_en        text check (facts_source_en is null or length(btrim(facts_source_en)) between 1 and 1000),
  add column stages                 jsonb not null default '[]'::jsonb check (proj.valid_stages(stages)),
  add column measure_indicator_code text references config.indicators (code);

comment on column proj.programmes.sector_code is 'Livelihood sector (SCHEME_CATALOGUE §3 code, e.g. livestock); null = not supplied by SERP yet.';
comment on column proj.programmes.beneficiary_type is 'Who the programme reaches: member | shg | vo | fpo | enterprise | farmer | household (DATABASE_DESIGN §5); null = not supplied by SERP yet.';
comment on column proj.programmes.funding_source_en is 'Funding source as SERP states it (e.g. State, PMFME); null = not supplied by SERP yet.';
comment on column proj.programmes.eligibility_summary_en is 'Short eligibility summary for staff, in English; null = not supplied by SERP yet.';
comment on column proj.programmes.eligibility_summary_te is 'Eligibility summary in Telugu; null = not supplied (the English one is shown).';
comment on column proj.programmes.facts_source_en is 'Where the catalogue facts (sector, beneficiary type, funding source, eligibility) come from: letter, circular or SERP page and date.';
comment on column proj.programmes.stages is 'Pipeline of the programme: [{code, name_en, name_te?, counts_as_achievement}] (DATABASE_DESIGN §5 SCHEME_STAGES); [] = not set. Seeded from SCHEME_CATALOGUE (TA / CR pipelines).';
comment on column proj.programmes.measure_indicator_code is 'Indicator (dimension programme) whose figures are the programme''s achievement and whose unit is the unit of its targets; null = no target can be set yet.';

create function proj.tg_programme_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and auth.uid() is not null and new.code is distinct from old.code then
    raise exception using errcode = '42501', message = 'schemes: a programme code is permanent';
  end if;
  if new.measure_indicator_code is not null and not exists (
       select 1 from config.indicators i
        where i.code = new.measure_indicator_code and i.dimension = 'programme' and i.deleted_at is null) then
    raise exception using errcode = '22023', message = 'schemes: the measure must be an indicator broken down by programme';
  end if;
  return new;
end;
$$;

comment on function proj.tg_programme_guard() is 'BEFORE INSERT/UPDATE on proj.programmes: the code is permanent once created (signed-in users; figures and widgets refer to it) and the measure indicator must have dimension programme.';
revoke execute on function proj.tg_programme_guard() from public;

create trigger programmes_10_guard before insert or update on proj.programmes for each row execute function proj.tg_programme_guard();

-- The state master is written by the Super Admin, or by a State Admin once the Super Admin delegates it
-- (CORE_FOUNDATION §12; authz.delegated is always true for the Super Admin). ALTER keeps the policies' names.
alter policy programmes_insert on proj.programmes
  with check (authz.can('proj.programme.manage', null, null) and authz.delegated('programme.catalogue.manage', null));
alter policy programmes_update on proj.programmes
  using (authz.can('proj.programme.manage', null, null) and authz.delegated('programme.catalogue.manage', null))
  with check (authz.can('proj.programme.manage', null, null) and authz.delegated('programme.catalogue.manage', null));

-- ---------------------------------------------------------------------------------------------
-- proj.programme_districts: which programmes a district runs (district configuration)
-- ---------------------------------------------------------------------------------------------
create table proj.programme_districts (
  id                 uuid primary key default gen_random_uuid(),
  district_id        uuid not null references core.districts (id),
  programme_id       uuid not null references proj.programmes (id),
  status             text not null default 'enabled' check (status in ('enabled', 'disabled')),
  local_name_en      text check (local_name_en is null or length(btrim(local_name_en)) between 1 and 160),
  local_name_te      text check (local_name_te is null or length(btrim(local_name_te)) between 1 and 200),
  achievement_source text not null default 'aggregate' check (achievement_source in ('aggregate', 'units')),
  settings           jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  note_en            text check (note_en is null or length(btrim(note_en)) between 1 and 1000),
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz,
  constraint programme_districts_uniq unique (district_id, programme_id)
);

comment on table proj.programme_districts is 'Which programmes a district runs, with its own labels and settings (DATABASE_DESIGN §14.1, §14.1.3). No row = not run. Enabling is a delegated capability (programme.enable, §7.2): proj.programme_district.manage plus a delegation allow. District configuration, not a located record (no geography).';
comment on column proj.programme_districts.id is 'Row id.';
comment on column proj.programme_districts.district_id is 'District (tenant).';
comment on column proj.programme_districts.programme_id is 'Programme (proj.programmes) the district runs.';
comment on column proj.programme_districts.status is 'enabled = the district runs it (targets can be set) | disabled = no longer run (its targets and history stay).';
comment on column proj.programme_districts.local_name_en is 'The district''s own English label for the programme (the state name stays the key); null = the state name.';
comment on column proj.programme_districts.local_name_te is 'The district''s own Telugu label; null = the state name.';
comment on column proj.programme_districts.achievement_source is 'Where achievement comes from in this district: aggregate (proj.aggregate_reports, default) | units (counted from the project spine through proj.programme_unit_counts).';
comment on column proj.programme_districts.settings is 'District options of the programme (reserved; validated by the module when used).';
comment on column proj.programme_districts.note_en is 'Why the programme was enabled or disabled (e.g. the letter), in English.';
comment on column proj.programme_districts.created_at is 'When the row was created.';
comment on column proj.programme_districts.created_by is 'auth.users id that created the row; null for system processes.';
comment on column proj.programme_districts.updated_at is 'When the row was last changed.';
comment on column proj.programme_districts.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column proj.programme_districts.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column proj.programme_districts.deleted_at is 'Soft-delete time; hard delete only via an approved purge.';

create index programme_districts_district_idx on proj.programme_districts (district_id);
create index programme_districts_programme_idx on proj.programme_districts (programme_id);

-- ---------------------------------------------------------------------------------------------
-- proj.targets: targets per programme x place x period (district table)
-- ---------------------------------------------------------------------------------------------
create table proj.targets (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  programme_id     uuid not null references proj.programmes (id),
  financial_year   text not null check (proj.valid_financial_year(financial_year)),
  quarter          smallint check (quarter is null or quarter between 1 and 4),
  target_value     numeric(18, 2) not null check (target_value >= 0),
  unit             text not null check (unit in ('count', 'percent', 'inr_crore')),
  source_note_en   text not null check (length(btrim(source_note_en)) between 1 and 1000),
  source_note_te   text check (source_note_te is null or length(btrim(source_note_te)) between 1 and 1500),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal' check (source_system ~ '^[a-z][a-z0-9_]*$'),
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint targets_trust_ladder check (trust_level in ('reported', 'verified')),
  constraint targets_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table proj.targets is 'Targets per programme x place (district or one of its mandals) x period (financial year, optionally a quarter), set by the state or the district as delegated (target.set, §7.2). Never pre-filled. Trust ladder reported -> verified by a different person than the one who set or last changed it. Achievement is never stored here: proj.programme_achievement computes it (DATABASE_DESIGN §14.1.3).';
comment on column proj.targets.id is 'Row id.';
comment on column proj.targets.district_id is 'District the target belongs to (tenant).';
comment on column proj.targets.geo_unit_id is 'Mandal of the district the target is for; null = the whole district.';
comment on column proj.targets.geo_path is 'Path of geo_unit_id (set by trigger); drives RLS. Null = district level.';
comment on column proj.targets.programme_id is 'Programme (proj.programmes) the target is for; it must be enabled for the district.';
comment on column proj.targets.financial_year is 'Financial year YYYY-YY (April to March), e.g. 2026-27 (no period table yet, OPEN_DECISIONS #121).';
comment on column proj.targets.quarter is 'Quarter of the financial year (1 Apr-Jun, 2 Jul-Sep, 3 Oct-Dec, 4 Jan-Mar); null = the whole year.';
comment on column proj.targets.target_value is 'The target, in unit (>= 0; whole for counts; at most 100 for percent).';
comment on column proj.targets.unit is 'count | percent | inr_crore, copied from the programme''s measure indicator by trigger.';
comment on column proj.targets.source_note_en is 'Where the target comes from (required): letter, action plan or decision and its date.';
comment on column proj.targets.source_note_te is 'Source note in Telugu (optional).';
comment on column proj.targets.verified_by is 'auth.users id that verified the target (from the session; never the person who set or last changed it).';
comment on column proj.targets.verified_at is 'When the target was verified.';

create index targets_district_idx on proj.targets (district_id);
create index targets_geo_path_gist on proj.targets using gist (geo_path);
create index targets_programme_idx on proj.targets (programme_id, financial_year);
create unique index targets_source_idx on proj.targets (source_system, source_record_id) where source_record_id is not null;
create unique index targets_live_key_uniq on proj.targets
  (district_id, programme_id, coalesce(geo_unit_id, '00000000-0000-0000-0000-000000000000'::uuid), financial_year, coalesce(quarter, 0))
  where deleted_at is null;

create function proj.tg_target_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := auth.uid();
  v_prog proj.programmes%rowtype;
  v_unit text;
  v_key  text[] := array['district_id', 'programme_id', 'geo_unit_id', 'financial_year', 'quarter', 'unit',
                         'source_system', 'source_record_id', 'import_batch_id', 'data_class'];
begin
  if tg_op = 'UPDATE' and v_uid is not null then
    if (select jsonb_object_agg(k, to_jsonb(new) -> k) from unnest(v_key) k)
       is distinct from (select jsonb_object_agg(k, to_jsonb(old) -> k) from unnest(v_key) k) then
      raise exception using errcode = '42501', message = 'targets: the scheme, place and period of a target cannot change; set a new target instead';
    end if;
    if (new.target_value, new.source_note_en, new.source_note_te, new.record_status, new.deleted_at)
       is distinct from (old.target_value, old.source_note_en, old.source_note_te, old.record_status, old.deleted_at)
       and not (authz.can('proj.target.set', new.district_id, new.geo_path) and authz.delegated('target.set', new.district_id)) then
      raise exception using errcode = '42501', message = 'targets: changing a target needs proj.target.set (delegated target.set)';
    end if;
  end if;

  select * into v_prog from proj.programmes p where p.id = new.programme_id and p.deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'targets: unknown programme';
  end if;
  select i.unit into v_unit from config.indicators i where i.code = v_prog.measure_indicator_code and i.deleted_at is null;
  if v_unit is null then
    raise exception using errcode = '22023', message = 'targets: this scheme has no measure yet, so no target can be set';
  end if;
  if tg_op = 'INSERT' then
    new.unit := v_unit;
  end if;
  if new.unit = 'count' and new.target_value <> trunc(new.target_value) then
    raise exception using errcode = '22023', message = 'targets: a count target is a whole number';
  end if;
  if new.unit = 'percent' and new.target_value > 100 then
    raise exception using errcode = '22023', message = 'targets: a percentage target is at most 100';
  end if;
  if new.geo_unit_id is not null and not exists (
       select 1 from geo.geo_units g
        where g.id = new.geo_unit_id and g.district_id = new.district_id and g.level = 'mandal'
          and g.deleted_at is null and g.valid_to is null) then
    raise exception using errcode = '22023', message = 'targets: a target is for the district or one of its mandals';
  end if;
  if tg_op = 'INSERT' and v_uid is not null then
    if new.source_system <> 'portal' or new.import_batch_id is not null then
      raise exception using errcode = '42501', message = 'targets: targets set in the portal have source_system portal';
    end if;
    if not exists (select 1 from proj.programme_districts pd
                    where pd.district_id = new.district_id and pd.programme_id = new.programme_id
                      and pd.status = 'enabled' and pd.deleted_at is null) then
      raise exception using errcode = '22023', message = 'targets: enable the scheme for the district first';
    end if;
  end if;
  return new;
end;
$$;

comment on function proj.tg_target_guard() is 'BEFORE INSERT/UPDATE on proj.targets: the programme needs a measure indicator (unit copied from it on insert; whole counts; % <= 100); the place is the district or one of its current mandals; signed-in users insert portal rows for programmes enabled in the district only, cannot change place, programme, period or unit afterwards, and change values only with proj.target.set plus delegated target.set. The trust ladder is core.tg_trust_verify_guard.';
revoke execute on function proj.tg_target_guard() from public;

-- ---------------------------------------------------------------------------------------------
-- Achievement (never typed): aggregates now, units of the project spine through a hook
-- ---------------------------------------------------------------------------------------------
create function proj.programme_unit_counts(p_district_id uuid, p_from date, p_to date)
returns table (programme_id uuid, geo_unit_id uuid, achieved_value numeric, as_of date, trust_level text, source_note_en text)
language sql
stable
security invoker
set search_path = ''
as $$
  select null::uuid, null::uuid, null::numeric, null::date, null::text, null::text
   where false;
$$;

comment on function proj.programme_unit_counts(uuid, date, date) is 'HOOK for the project spine (ADR-17, CORE_FOUNDATION F4): grounded units per programme of a district inside [p_from, p_to) (p_from null = up to p_to), one row per mandal and one district-total row (geo_unit_id null). Returns no rows in this slice; replaced with create or replace (same signature, security invoker) after proj.projects / proj.units / proj.events are merged (DATABASE_DESIGN §14.1.3, OPEN_DECISIONS #126).';

create function proj.programme_achievement(p_district_id uuid, p_from date, p_to date)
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
             order by (r.trust_level in ('verified', 'approved', 'published')) desc, r.as_of desc,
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

comment on function proj.programme_achievement(uuid, date, date) is 'Achievement per programme x place (geo_unit_id null = district) of a district for [p_from, p_to) (null = no bound), never typed: method units = proj.programme_unit_counts for programmes the district counts from units (programme_districts.achievement_source); method aggregate = the best proj.aggregate_reports row of the programme''s measure indicator with as_of in the period (verified-or-better, latest, higher trust, source, newest). Security invoker: the RLS of every source applies.';

-- ---------------------------------------------------------------------------------------------
-- Triggers (names order the BEFORE triggers: geography, guard, trust, housekeeping; audit after).
-- ---------------------------------------------------------------------------------------------
create trigger programme_districts_20_housekeeping before insert or update on proj.programme_districts for each row execute function core.tg_row_housekeeping();
create trigger programme_districts_90_audit after insert or update or delete on proj.programme_districts for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger targets_05_geo_path before insert or update on proj.targets for each row execute function geo.tg_set_geo_path();
create trigger targets_10_guard before insert or update on proj.targets for each row execute function proj.tg_target_guard();
create trigger targets_15_trust before insert or update on proj.targets for each row execute function core.tg_trust_verify_guard('proj.target.set', 'proj.target.verify', '');
create trigger targets_20_housekeeping before insert or update on proj.targets for each row execute function core.tg_row_housekeeping();
create trigger targets_90_audit after insert or update or delete on proj.targets for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. No delete policies (soft delete, SECURITY_DESIGN §2.3).
-- ---------------------------------------------------------------------------------------------
alter table proj.programme_districts enable row level security;
alter table proj.targets enable row level security;

create policy programme_districts_select on proj.programme_districts for select to authenticated
  using (authz.can_reach('proj.programme.read', district_id, null));
create policy programme_districts_insert on proj.programme_districts for insert to authenticated
  with check (authz.can('proj.programme_district.manage', district_id, null) and authz.delegated('programme.enable', district_id));
create policy programme_districts_update on proj.programme_districts for update to authenticated
  using (authz.can('proj.programme_district.manage', district_id, null) and authz.delegated('programme.enable', district_id))
  with check (authz.can('proj.programme_district.manage', district_id, null) and authz.delegated('programme.enable', district_id));

-- Read: district-level targets and the targets of one's own mandal (can_reach), never another mandal's.
create policy targets_select on proj.targets for select to authenticated
  using (authz.can_reach('proj.target.read', district_id, geo_path));
create policy targets_insert on proj.targets for insert to authenticated
  with check (authz.can('proj.target.set', district_id, geo_path) and authz.delegated('target.set', district_id));
-- Update: setters (delegated) change values; verifiers only move reported -> verified (the guards stop anything else).
create policy targets_update on proj.targets for update to authenticated
  using ((authz.can('proj.target.set', district_id, geo_path) and authz.delegated('target.set', district_id))
         or authz.can('proj.target.verify', district_id, geo_path))
  with check ((authz.can('proj.target.set', district_id, geo_path) and authz.delegated('target.set', district_id))
              or authz.can('proj.target.verify', district_id, geo_path));

-- ---------------------------------------------------------------------------------------------
-- Grants (no delete). anon gets nothing: the public site never reads these tables.
-- ---------------------------------------------------------------------------------------------
grant select, insert, update on proj.programme_districts, proj.targets to authenticated;
grant all on proj.programme_districts, proj.targets to service_role;

revoke execute on function
  proj.valid_financial_year(text), proj.financial_year_of(date), proj.period_bounds(text, integer), proj.valid_stages(jsonb),
  proj.programme_unit_counts(uuid, date, date), proj.programme_achievement(uuid, date, date)
  from public;
grant execute on function
  proj.valid_financial_year(text), proj.financial_year_of(date), proj.period_bounds(text, integer), proj.valid_stages(jsonb),
  proj.programme_unit_counts(uuid, date, date), proj.programme_achievement(uuid, date, date)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of proj.targets (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_col record;
begin
  for v_col in
    select c.column_name, v.txt
      from information_schema.columns c
      join (values
        ('record_status', 'active | inactive | merged | deleted.'),
        ('trust_level', 'Trust ladder (ADR-08): reported (set in the portal) | verified (checked by a second person). Approve / publish are not used for targets.'),
        ('data_class', 'Data classification; internal (targets are never shown on the public site).'),
        ('source_system', 'Origin of the row: portal (set by staff); an approved import may use its own code.'),
        ('source_record_id', 'Stable id in the source system, so a re-load updates instead of duplicating.'),
        ('import_batch_id', 'Data Exchange batch that loaded the row (FK added when target imports exist).'),
        ('created_at', 'When the row was created.'),
        ('created_by', 'auth.users id that set the target; null for system processes.'),
        ('updated_at', 'When the row was last changed.'),
        ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
        ('row_version', 'Optimistic-locking counter, incremented on every update.'),
        ('deleted_at', 'Soft-delete time; hard delete only via an approved purge.')
      ) as v(col, txt) on v.col = c.column_name
     where c.table_schema = 'proj' and c.table_name = 'targets'
       and col_description('proj.targets'::regclass, c.ordinal_position::int) is null
  loop
    execute format('comment on column proj.targets.%I is %L', v_col.column_name, v_col.txt);
  end loop;
end $$;
