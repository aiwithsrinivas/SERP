-- Module: programmes + dashboard · PD dashboard slice 1 (roadmap 7a; DATABASE_DESIGN §14.1.1).
-- Indicator registry (config.indicators), role default dashboards (config.dashboards, config.dashboard_widgets), the
-- programme registry (proj.programmes: strategic targets and fund lines as DATA, ADR-17) and count-level figures
-- (proj.aggregate_reports) with the trust ladder (ADR-08): SERP reference figures are loaded by seed as `reference`
-- (read-only), staff add `reported` figures and a different person verifies them.
-- The schemas config and proj are NOT exposed through the API: the portal reaches them only through the
-- security-invoker portal.dashboard_* / portal.aggregate_* functions (next migration; ADR-22), as with content.
-- Additive only: new schemas, tables, functions and policies.

create schema if not exists config;
create schema if not exists proj;

comment on schema config is 'Structured platform configuration: indicator registry, role default dashboards and their widgets (DATABASE_DESIGN §7, §14.1.1). Not exposed through the API; read through portal.dashboard_* functions.';
comment on schema proj is 'Project spine (ADR-17, DATABASE_DESIGN §14.1). Slice 1: programme registry and count-level aggregate reports (§14.1.1). Not exposed through the API; read and written through portal.dashboard_* / portal.aggregate_* functions.';

-- ---------------------------------------------------------------------------------------------
-- config.indicators: the indicator registry (platform table)
-- ---------------------------------------------------------------------------------------------
create table config.indicators (
  code               text primary key check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(code) <= 80),
  category_code      text not null check (category_code ~ '^[a-z][a-z0-9_]*$'),
  name_en            text not null check (length(name_en) between 1 and 160),
  name_te            text check (name_te is null or length(name_te) <= 200),
  definition_en      text check (definition_en is null or length(definition_en) <= 1000),
  definition_te      text check (definition_te is null or length(definition_te) <= 1500),
  definition_note_en text check (definition_note_en is null or length(definition_note_en) <= 1000),
  unit               text not null check (unit in ('count', 'percent', 'inr_crore')),
  shape              text not null default 'value' check (shape in ('value', 'pair')),
  target_label_en    text check (target_label_en is null or length(target_label_en) <= 60),
  target_label_te    text check (target_label_te is null or length(target_label_te) <= 80),
  achieved_label_en  text check (achieved_label_en is null or length(achieved_label_en) <= 60),
  achieved_label_te  text check (achieved_label_te is null or length(achieved_label_te) <= 80),
  direction          text not null default 'up' check (direction in ('up', 'down', 'none')),
  dimension          text not null default 'none' check (dimension in ('none', 'programme', 'sector')),
  method             text not null default 'aggregate' check (method in ('aggregate', 'register')),
  sort_order         integer not null default 100,
  record_status      text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system      text not null default 'platform',
  source_record_id   text,
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz,
  constraint indicators_pair_labels check (shape = 'value' or (target_label_en is not null and achieved_label_en is not null))
);

comment on table config.indicators is 'Indicator registry (DATABASE_DESIGN §7 INDICATORS, §14.1.1): code, names, definition, unit, shape and breakdown of every figure the dashboards show. Seeded from REFERENCE_DATA_SERP / SCHEME_CATALOGUE; platform table (no district), written only by the Super Admin until the Indicator registry screen exists.';
comment on column config.indicators.code is 'Indicator code, <area>.<name> (e.g. cbo.shg_count, SCHEME_CATALOGUE). Referenced by proj.aggregate_reports and config.dashboard_widgets.';
comment on column config.indicators.category_code is 'Group of the indicator: cbo | entrepreneurs | livelihoods | strategic_targets | credit | fnhw (configuration vocabulary).';
comment on column config.indicators.name_en is 'English name shown on tiles and tables.';
comment on column config.indicators.name_te is 'Telugu name (working translation pending native-speaker review); null = the English name is shown.';
comment on column config.indicators.definition_en is 'What the figure counts, as defined by the source (SERP dashboard footnotes where captured).';
comment on column config.indicators.definition_te is 'Telugu definition (working translation).';
comment on column config.indicators.definition_note_en is 'Where SERP sources disagree, or the definition is still to be confirmed (REFERENCE_DATA_SERP §10, OPEN_DECISIONS #14, #16).';
comment on column config.indicators.unit is 'count | percent | inr_crore (amounts in ₹ crore). Copied onto every figure of the indicator.';
comment on column config.indicators.shape is 'value = one number per figure; pair = target/identified (target_value) and achieved/grounded (achieved_value).';
comment on column config.indicators.target_label_en is 'Label of target_value for pair indicators (e.g. Identified, Target).';
comment on column config.indicators.target_label_te is 'Telugu label of target_value.';
comment on column config.indicators.achieved_label_en is 'Label of achieved_value for pair indicators (e.g. Achieved, Grounded).';
comment on column config.indicators.achieved_label_te is 'Telugu label of achieved_value.';
comment on column config.indicators.direction is 'up = higher is better | down = lower is better | none.';
comment on column config.indicators.dimension is 'Breakdown each figure carries: none | programme (proj.programmes) | sector (SCHEME_CATALOGUE §3 codes).';
comment on column config.indicators.method is 'Where values come from: aggregate = proj.aggregate_reports; register = proj.register_indicator_values (counted from the registers, OPEN_DECISIONS #82), falling back to aggregates.';
comment on column config.indicators.sort_order is 'Display order within the category (lower first).';

create unique index indicators_source_idx on config.indicators (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.programmes: programme registry (platform table; ADR-17)
-- ---------------------------------------------------------------------------------------------
create table proj.programmes (
  id               uuid primary key default gen_random_uuid(),
  code             text not null check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(code) <= 80),
  category_code    text not null check (category_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' and length(category_code) <= 80),
  name_en          text not null check (length(name_en) between 1 and 160),
  name_te          text check (name_te is null or length(name_te) <= 200),
  full_name_en     text check (full_name_en is null or length(full_name_en) <= 300),
  name_confirmed   boolean not null default false,
  name_note_en     text check (name_note_en is null or length(name_note_en) <= 500),
  sort_order       integer not null default 100,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint programmes_code_uniq unique (code)
);

comment on table proj.programmes is 'Programme registry (ADR-17, DATABASE_DESIGN §14.1, §14.1.1): schemes, strategic targets and fund lines as data. Slice 1: 34 farm and 17 non-farm strategic targets and 13 credit fund lines (SCHEME_CATALOGUE §4-6). Platform table; members read, the Super Admin writes.';
comment on column proj.programmes.id is 'Row id.';
comment on column proj.programmes.code is 'Stable programme code (e.g. farm.mini_dairy_units, fund.bank_linkage). Referenced by figures and dashboard widgets.';
comment on column proj.programmes.category_code is 'Category node: strategic_target.farm | strategic_target.nonfarm | credit.fund_source (an FK to config.categories once that table exists).';
comment on column proj.programmes.name_en is 'Name as displayed by SERP (REFERENCE_DATA_SERP).';
comment on column proj.programmes.name_te is 'Telugu name; null until supplied by SERP (the English name is shown).';
comment on column proj.programmes.full_name_en is 'Expansion of an abbreviated name, when known.';
comment on column proj.programmes.name_confirmed is 'false = the label is truncated or its full name is TBC (OPEN_DECISIONS #16).';
comment on column proj.programmes.name_note_en is 'Note on the name (e.g. which part is still to be confirmed).';
comment on column proj.programmes.sort_order is 'Display order within the category (SERP board order).';

create unique index programmes_source_idx on proj.programmes (source_system, source_record_id) where source_record_id is not null;
create index programmes_category_idx on proj.programmes (category_code, sort_order);

-- ---------------------------------------------------------------------------------------------
-- config.dashboards + config.dashboard_widgets: role default dashboards (platform tables)
-- ---------------------------------------------------------------------------------------------
create table config.dashboards (
  id               uuid primary key default gen_random_uuid(),
  key              text not null check (key ~ '^[a-z][a-z0-9_]*$' and length(key) <= 60),
  template         text not null check (template ~ '^[a-z][a-z0-9_]*$' and length(template) <= 60),
  name_en          text not null check (length(name_en) between 1 and 120),
  name_te          text check (name_te is null or length(name_te) <= 160),
  description_en   text check (description_en is null or length(description_en) <= 1000),
  view_permission  text not null references iam.permissions (code),
  placement        text not null default 'home' check (placement in ('home', 'page')),
  priority         integer not null default 100,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint dashboards_key_uniq unique (key)
);

comment on table config.dashboards is 'Role default dashboards (ROLE_PERMISSION_MATRIX §5, DATABASE_DESIGN §14.1.1). The district home shows the first active dashboard (lowest priority) whose view_permission the user holds district-wide; never a role-name check. Platform table; members read, the Super Admin writes.';
comment on column config.dashboards.id is 'Row id.';
comment on column config.dashboards.key is 'Stable key (e.g. district_overview).';
comment on column config.dashboards.template is 'Layout the portal draws (e.g. district_overview); widgets come from config.dashboard_widgets.';
comment on column config.dashboards.name_en is 'English title of the dashboard.';
comment on column config.dashboards.name_te is 'Telugu title (working translation).';
comment on column config.dashboards.description_en is 'What the dashboard is for and who gets it.';
comment on column config.dashboards.view_permission is 'Permission code that selects this dashboard for a user in a district (iam.permissions).';
comment on column config.dashboards.placement is 'home = a candidate for the district home (role default); page = a section page drawn from configuration (e.g. the full strategic-targets board), opened by its template.';
comment on column config.dashboards.priority is 'Lower wins when a user holds the view permission of several dashboards.';

create unique index dashboards_source_idx on config.dashboards (source_system, source_record_id) where source_record_id is not null;

create table config.dashboard_widgets (
  id                  uuid primary key default gen_random_uuid(),
  dashboard_id        uuid not null references config.dashboards (id),
  seq                 integer not null check (seq between 1 and 1000),
  kind                text not null check (kind in ('kpi', 'livelihood_sectors', 'entrepreneur_split', 'targets_board', 'credit_linkages', 'fnhw')),
  indicator_code      text references config.indicators (code),
  of_indicator_code   text references config.indicators (code),
  sub_indicator_codes text[] not null default '{}'::text[],
  programme_code      text references proj.programmes (code),
  settings            jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system       text not null default 'platform',
  source_record_id    text,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz
);

comment on table config.dashboard_widgets is 'Widgets of a dashboard in display order: which indicator (and programme) each tile or table shows is configuration, never app code (CLAUDE.md principle 4). The portal draws a widget by its kind.';
comment on column config.dashboard_widgets.id is 'Row id.';
comment on column config.dashboard_widgets.dashboard_id is 'Dashboard the widget belongs to.';
comment on column config.dashboard_widgets.seq is 'Display order (unique per dashboard among live rows).';
comment on column config.dashboard_widgets.kind is 'kpi | livelihood_sectors | entrepreneur_split | targets_board | credit_linkages | fnhw: what the portal draws.';
comment on column config.dashboard_widgets.indicator_code is 'Main indicator of the widget.';
comment on column config.dashboard_widgets.of_indicator_code is 'Denominator of a progress bar (e.g. grounded of identified); null = none or the pair target.';
comment on column config.dashboard_widgets.sub_indicator_codes is 'Further indicators shown in the widget (sub-lines of a tile, columns of a table).';
comment on column config.dashboard_widgets.programme_code is 'Programme the widget shows (e.g. one fund line on a credit tile); null = all or none.';
comment on column config.dashboard_widgets.settings is 'Kind-specific options, e.g. {"programme_categories": [...], "limit": 8} for the targets board.';

create unique index dashboard_widgets_seq_idx on config.dashboard_widgets (dashboard_id, seq) where deleted_at is null;
create unique index dashboard_widgets_source_idx on config.dashboard_widgets (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.aggregate_reports: count-level figures (district table; district_id null = state-wide figure)
-- ---------------------------------------------------------------------------------------------
create table proj.aggregate_reports (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  indicator_code   text not null references config.indicators (code),
  programme_id     uuid references proj.programmes (id),
  sector_code      text check (sector_code is null or (sector_code ~ '^[a-z][a-z0-9_]*$' and length(sector_code) <= 40)),
  value            numeric(18, 2),
  target_value     numeric(18, 2),
  achieved_value   numeric(18, 2),
  unit             text not null check (unit in ('count', 'percent', 'inr_crore')),
  as_of            date not null,
  period_label     text check (period_label is null or length(period_label) <= 120),
  captured_on      date not null,
  source_note_en   text not null check (length(btrim(source_note_en)) between 1 and 1000),
  source_note_te   text check (source_note_te is null or length(source_note_te) <= 1500),
  quality_flag     text check (quality_flag in ('sources_disagree', 'needs_reconciliation')),
  quality_note_en  text check (quality_note_en is null or length(quality_note_en) <= 1000),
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
  constraint aggregate_reports_state_no_geo check (district_id is not null or geo_unit_id is null),
  constraint aggregate_reports_verified_stamped check (trust_level not in ('verified', 'approved', 'published') or verified_at is not null)
);

comment on table proj.aggregate_reports is 'Count-level figures per indicator (x programme or sector) x geography x period, with source and trust level (DATABASE_DESIGN §5, §14.1, §14.1.1). district_id null = a state-wide figure. SERP reference figures are loaded by seed (trust_level reference, read-only); staff add reported figures, which a different person verifies. A correction is a new row.';
comment on column proj.aggregate_reports.id is 'Row id (the drill-through target of every dashboard tile and row).';
comment on column proj.aggregate_reports.district_id is 'District the figure describes (tenant); null = the whole state (SERP state view).';
comment on column proj.aggregate_reports.geo_unit_id is 'Geography below the district (e.g. a mandal); null = district level (or state when district_id is null).';
comment on column proj.aggregate_reports.geo_path is 'Path of geo_unit_id (set by trigger); drives RLS. Null = district (or state) level.';
comment on column proj.aggregate_reports.indicator_code is 'Indicator of the figure (config.indicators); decides shape, unit and breakdown.';
comment on column proj.aggregate_reports.programme_id is 'Programme or fund line (proj.programmes) for indicators with dimension programme; null otherwise.';
comment on column proj.aggregate_reports.sector_code is 'Livelihood sector code (SCHEME_CATALOGUE §3) for indicators with dimension sector; null otherwise.';
comment on column proj.aggregate_reports.value is 'The figure, for indicators of shape value.';
comment on column proj.aggregate_reports.target_value is 'Target / identified, for indicators of shape pair.';
comment on column proj.aggregate_reports.achieved_value is 'Achieved / grounded, for indicators of shape pair.';
comment on column proj.aggregate_reports.unit is 'count | percent | inr_crore, copied from the indicator by trigger.';
comment on column proj.aggregate_reports.as_of is 'Date the value describes (shown as "as of").';
comment on column proj.aggregate_reports.period_label is 'Period wording shown with the figure (e.g. "Cumulative, as shown on 24-Nov-2026").';
comment on column proj.aggregate_reports.captured_on is 'Date the figure was captured from its source (reference) or entered (reported).';
comment on column proj.aggregate_reports.source_note_en is 'Where the figure comes from, in English (required): system, page or document, and date.';
comment on column proj.aggregate_reports.source_note_te is 'Source note in Telugu (optional).';
comment on column proj.aggregate_reports.quality_flag is 'sources_disagree (another source shows a different value; both rows are kept) | needs_reconciliation (inconsistent with other figures of the same source); null = none.';
comment on column proj.aggregate_reports.quality_note_en is 'What the quality flag is about.';
comment on column proj.aggregate_reports.verified_by is 'auth.users id that verified the figure (set by trigger from the session; never the creator).';
comment on column proj.aggregate_reports.verified_at is 'When the figure was verified (set by trigger).';

create index aggregate_reports_district_idx on proj.aggregate_reports (district_id);
create index aggregate_reports_geo_path_gist on proj.aggregate_reports using gist (geo_path);
create index aggregate_reports_key_idx on proj.aggregate_reports (indicator_code, district_id, programme_id, sector_code);
create unique index aggregate_reports_source_idx on proj.aggregate_reports (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Guard for proj.aggregate_reports: shape, dimension and unit from the indicator; trust ladder.
-- ---------------------------------------------------------------------------------------------
create function proj.tg_aggregate_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_ind    config.indicators%rowtype;
  v_ignore text[] := array['trust_level', 'verified_by', 'verified_at', 'created_at', 'created_by', 'updated_at',
                           'updated_by', 'row_version'];
begin
  if tg_op = 'UPDATE' then
    if v_uid is not null then
      if old.trust_level = 'reference' then
        raise exception using errcode = '42501', message = 'figures: reference figures are read-only';
      end if;
      if (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore) then
        raise exception using errcode = '42501', message = 'figures: a recorded figure cannot be changed; record a new figure instead';
      end if;
      if new.trust_level is distinct from old.trust_level then
        if not (old.trust_level = 'reported' and new.trust_level = 'verified') then
          raise exception using errcode = '42501', message = 'figures: only reported -> verified is possible here';
        end if;
        if not authz.can('proj.aggregate.verify', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'figures: verifying needs proj.aggregate.verify';
        end if;
        if old.created_by is not distinct from v_uid then
          raise exception using errcode = '42501', message = 'figures: you cannot verify a figure you recorded';
        end if;
        new.verified_by := v_uid;
        new.verified_at := now();
      else
        new.verified_by := old.verified_by;
        new.verified_at := old.verified_at;
      end if;
    end if;
    return new;
  end if;

  -- INSERT
  select * into v_ind from config.indicators i where i.code = new.indicator_code and i.deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'figures: unknown indicator';
  end if;
  new.unit := v_ind.unit;
  if v_ind.dimension = 'programme' and (new.programme_id is null or new.sector_code is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator needs a programme (and no sector)';
  elsif v_ind.dimension = 'sector' and (new.sector_code is null or new.programme_id is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator needs a sector (and no programme)';
  elsif v_ind.dimension = 'none' and (new.programme_id is not null or new.sector_code is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator has no programme or sector';
  end if;
  if v_ind.shape = 'value' and (new.value is null or new.target_value is not null or new.achieved_value is not null) then
    raise exception using errcode = '22023', message = 'figures: this indicator takes one value';
  elsif v_ind.shape = 'pair' and (new.value is not null or new.target_value is null or new.achieved_value is null) then
    raise exception using errcode = '22023', message = 'figures: this indicator takes a target and an achieved value';
  end if;
  if coalesce(new.value, 0) < 0 or coalesce(new.target_value, 0) < 0 or coalesce(new.achieved_value, 0) < 0 then
    raise exception using errcode = '22023', message = 'figures: values are zero or more';
  end if;
  if v_ind.unit = 'count' and (coalesce(new.value, 0) <> trunc(coalesce(new.value, 0))
      or coalesce(new.target_value, 0) <> trunc(coalesce(new.target_value, 0))
      or coalesce(new.achieved_value, 0) <> trunc(coalesce(new.achieved_value, 0))) then
    raise exception using errcode = '22023', message = 'figures: a count is a whole number';
  end if;
  if v_ind.unit = 'percent' and (coalesce(new.value, 0) > 100 or coalesce(new.target_value, 0) > 100 or coalesce(new.achieved_value, 0) > 100) then
    raise exception using errcode = '22023', message = 'figures: a percentage is at most 100';
  end if;
  if new.programme_id is not null and not exists (select 1 from proj.programmes p where p.id = new.programme_id and p.deleted_at is null) then
    raise exception using errcode = '23503', message = 'figures: unknown programme';
  end if;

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
    new.verified_by := null;
    new.verified_at := null;
    new.quality_flag := null;
    new.quality_note_en := null;
  end if;
  return new;
end;
$$;

comment on function proj.tg_aggregate_guard() is 'BEFORE INSERT/UPDATE on proj.aggregate_reports: unit from the indicator; programme/sector and value/pair must match the indicator; values >= 0, whole counts, % <= 100. A signed-in user inserts only reported rows with source_system portal (no future as-of date, no quality flag); reference rows are read-only; after insert the only change is reported -> verified, by a holder of proj.aggregate.verify who is not the creator (verified_by/at from the session). System loads (no session) are not restricted.';
revoke execute on function proj.tg_aggregate_guard() from public;

-- ---------------------------------------------------------------------------------------------
-- Register-backed values (stub). Replaced after the Institution Registry / CHC / IFC merge (OPEN_DECISIONS #82).
-- ---------------------------------------------------------------------------------------------
create function proj.register_indicator_values(p_district_id uuid)
returns table (indicator_code text, programme_code text, sector_code text, value numeric, as_of date, source_note_en text)
language sql
stable
security invoker
set search_path = ''
as $$
  select null::text, null::text, null::text, null::numeric, null::date, null::text
   where false;
$$;

comment on function proj.register_indicator_values(uuid) is 'Live counts of a district from the registers (SHG, VO, FPO, CHC, IFC) for indicators with method = register. Slice 1 returns no rows: those registers are built in parallel and are replaced here after the merge (create or replace, security invoker so RLS of the registers applies; OPEN_DECISIONS #82).';
revoke execute on function proj.register_indicator_values(uuid) from public;
grant execute on function proj.register_indicator_values(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Triggers (names order the BEFORE triggers: geography, guard, housekeeping; audit after).
-- ---------------------------------------------------------------------------------------------
create trigger indicators_20_housekeeping before insert or update on config.indicators for each row execute function core.tg_row_housekeeping();
create trigger indicators_90_audit after insert or update or delete on config.indicators for each row execute function audit.tg_row_change('code', '', '');

create trigger programmes_20_housekeeping before insert or update on proj.programmes for each row execute function core.tg_row_housekeeping();
create trigger programmes_90_audit after insert or update or delete on proj.programmes for each row execute function audit.tg_row_change('id', '', '');

create trigger dashboards_20_housekeeping before insert or update on config.dashboards for each row execute function core.tg_row_housekeeping();
create trigger dashboards_90_audit after insert or update or delete on config.dashboards for each row execute function audit.tg_row_change('id', '', '');

create trigger dashboard_widgets_20_housekeeping before insert or update on config.dashboard_widgets for each row execute function core.tg_row_housekeeping();
create trigger dashboard_widgets_90_audit after insert or update or delete on config.dashboard_widgets for each row execute function audit.tg_row_change('id', '', '');

create trigger aggregate_reports_05_geo_path before insert or update on proj.aggregate_reports for each row execute function geo.tg_set_geo_path();
create trigger aggregate_reports_10_guard before insert or update on proj.aggregate_reports for each row execute function proj.tg_aggregate_guard();
create trigger aggregate_reports_20_housekeeping before insert or update on proj.aggregate_reports for each row execute function core.tg_row_housekeeping();
create trigger aggregate_reports_90_audit after insert or update or delete on proj.aggregate_reports for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. No delete policies (soft delete, SECURITY_DESIGN §2.3).
-- ---------------------------------------------------------------------------------------------
alter table config.indicators enable row level security;
alter table proj.programmes enable row level security;
alter table config.dashboards enable row level security;
alter table config.dashboard_widgets enable row level security;
alter table proj.aggregate_reports enable row level security;

create policy indicators_select on config.indicators for select to authenticated using (authz.is_member());
create policy indicators_insert on config.indicators for insert to authenticated with check (authz.has_full_control());
create policy indicators_update on config.indicators for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy programmes_select on proj.programmes for select to authenticated using (authz.is_member());
create policy programmes_insert on proj.programmes for insert to authenticated with check (authz.has_full_control());
create policy programmes_update on proj.programmes for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy dashboards_select on config.dashboards for select to authenticated using (authz.is_member());
create policy dashboards_insert on config.dashboards for insert to authenticated with check (authz.has_full_control());
create policy dashboards_update on config.dashboards for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy dashboard_widgets_select on config.dashboard_widgets for select to authenticated using (authz.is_member());
create policy dashboard_widgets_insert on config.dashboard_widgets for insert to authenticated with check (authz.has_full_control());
create policy dashboard_widgets_update on config.dashboard_widgets for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

-- State rows (district_id null) are context for every district: readable by anyone holding proj.aggregate.read
-- somewhere; written only by state-level holders (authz.can with a null district matches state scopes only).
create policy aggregate_reports_select on proj.aggregate_reports for select to authenticated
  using ((district_id is null and authz.can_anywhere('proj.aggregate.read'))
         or (district_id is not null and authz.can('proj.aggregate.read', district_id, geo_path)));
create policy aggregate_reports_insert on proj.aggregate_reports for insert to authenticated
  with check (authz.can('proj.aggregate.create', district_id, geo_path));
create policy aggregate_reports_update on proj.aggregate_reports for update to authenticated
  using (authz.can('proj.aggregate.verify', district_id, geo_path))
  with check (authz.can('proj.aggregate.verify', district_id, geo_path));

-- ---------------------------------------------------------------------------------------------
-- Grants (no delete). anon gets nothing: the public site never reads these tables.
-- ---------------------------------------------------------------------------------------------
grant usage on schema config, proj to authenticated, service_role;
grant select, insert, update on config.indicators, config.dashboards, config.dashboard_widgets, proj.programmes,
  proj.aggregate_reports to authenticated;
grant all on config.indicators, config.dashboards, config.dashboard_widgets, proj.programmes, proj.aggregate_reports
  to service_role;

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of every new table (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['config.indicators', 'proj.programmes', 'config.dashboards', 'config.dashboard_widgets',
                                 'proj.aggregate_reports'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): reference (SERP, read-only) | reported (entered) | verified | approved | published.'),
          ('data_class', 'Data classification; internal (aggregate figures are not published from here).'),
          ('source_system', 'Origin of the row: platform (seed catalogue), portal (entered by staff), serp_pd_dashboard / serp_public_site (reference captures).'),
          ('source_record_id', 'Stable id in the source (reference captures: <capture>:<state or LGD code>:<indicator>:<programme>:<sector>), so a re-load updates instead of duplicating.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for seeds and system processes.'),
          ('updated_at', 'When the row was last changed.'),
          ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
          ('row_version', 'Optimistic-locking counter, incremented on every update.'),
          ('deleted_at', 'Soft-delete time; hard delete only via an approved purge.')
        ) as v(col, txt) on v.col = c.column_name
       where c.table_schema = split_part(v_table, '.', 1)
         and c.table_name = split_part(v_table, '.', 2)
         and col_description(format('%I.%I', split_part(v_table, '.', 1), split_part(v_table, '.', 2))::regclass, c.ordinal_position::int) is null
    loop
      execute format('comment on column %I.%I.%I is %L',
                     split_part(v_table, '.', 1), split_part(v_table, '.', 2), v_col.column_name, v_col.txt);
    end loop;
  end loop;
end $$;
