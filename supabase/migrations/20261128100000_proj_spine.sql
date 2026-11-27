-- Module: projects · Project spine slice 1 (ADR-17; CORE_FOUNDATION §2-§7, §13, §14.4-§14.5; DATABASE_DESIGN §14.1.2).
-- Configuration (canonical statuses, delay reasons, versioned project-type templates) and the district tables of the
-- spine: projects, legs, units, events (append-only tracking history), milestones, assignments and typed links, with the
-- standard columns (§2), RLS through authz.*, no delete policy or grant, geo_path + guard + housekeeping + audit
-- triggers and COMMENT ON everything. Counts come from units, progress from accepted events (F3, F4).
-- The schema proj stays NOT exposed through the API: staff use the security-invoker portal.proj_* functions (third
-- migration of this slice, ADR-22). proj.programmes and proj.aggregate_reports (§14.1.1) are not changed.
-- Pilot depth (OPEN_DECISIONS #10, CORE_FOUNDATION §14.5): no member personal data. proj.units.owner_member_id exists for
-- the design but is blocked by a check (always null) until the DPDP review (OPEN_DECISIONS #100).
-- Rows written by other triggers of the spine (legs and milestones from a template, the read model of a project or unit
-- from an accepted event, a moved parent's children) are recognised by pg_trigger_depth() > 1: a signed-in user cannot
-- write those columns directly.
-- Additive only: new tables, functions, policies; one configuration update on inst.institution_types.link_roles.

comment on schema proj is 'Project spine (ADR-17, DATABASE_DESIGN §14.1): programmes and aggregate reports (§14.1.1); canonical statuses, delay reasons, versioned project types, projects, legs, units, events, milestones, assignments and links (§14.1.2). Not exposed through the API; staff use portal.dashboard_*, portal.aggregate_* and portal.proj_* functions.';

-- ---------------------------------------------------------------------------------------------
-- proj.canonical_statuses: the cross-district status vocabulary (platform table, CORE_FOUNDATION §3, F2)
-- ---------------------------------------------------------------------------------------------
create table proj.canonical_statuses (
  code             text primary key check (code in ('proposed', 'sanctioned', 'preparing', 'funded', 'executing', 'grounded',
                                                     'operating', 'closed', 'on_hold', 'cancelled')),
  name_en          text not null check (length(btrim(name_en)) between 1 and 80),
  name_te          text check (name_te is null or length(name_te) <= 120),
  description_en   text check (description_en is null or length(description_en) <= 500),
  reason_required  boolean not null default false,
  sort_order       integer not null default 100,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table proj.canonical_statuses is 'Canonical statuses (CORE_FOUNDATION §3, ADR-17 F2): the only status vocabulary comparable across districts. Every stage of a project-type template maps to one. Codes are fixed; labels are configuration (Super Admin). Platform table; members read.';
comment on column proj.canonical_statuses.code is 'Fixed code: proposed | sanctioned | preparing | funded | executing | grounded | operating | closed | on_hold | cancelled.';
comment on column proj.canonical_statuses.name_en is 'English label.';
comment on column proj.canonical_statuses.name_te is 'Telugu label (working translation pending native-speaker review).';
comment on column proj.canonical_statuses.description_en is 'What the status means (CORE_FOUNDATION §3).';
comment on column proj.canonical_statuses.reason_required is 'true = an exception status (on hold, cancelled): moving a project or unit there needs a reason (proj.delay_reasons).';
comment on column proj.canonical_statuses.sort_order is 'Display order.';

insert into proj.canonical_statuses (code, name_en, name_te, description_en, reason_required, sort_order) values
  ('proposed', 'Proposed', 'ప్రతిపాదన', 'Idea or proposal, not sanctioned', false, 10),
  ('sanctioned', 'Sanctioned', 'మంజూరైంది', 'Approved on paper (letter / portal)', false, 20),
  ('preparing', 'Preparing', 'సన్నాహంలో', 'Identifying beneficiary / FPO, due diligence, DPR, estimates, inspections', false, 30),
  ('funded', 'Funded', 'నిధులు విడుదల', 'Money released to the implementing body', false, 40),
  ('executing', 'Executing', 'అమలులో', 'Procurement, civil works, installation, training', false, 50),
  ('grounded', 'Grounded', 'గ్రౌండ్ అయింది', 'Asset or activity in place and handed over: SERP''s key milestone', false, 60),
  ('operating', 'Operating', 'నడుస్తోంది', 'Running and producing outcomes', false, 70),
  ('closed', 'Closed', 'ముగిసింది', 'Completed, UC submitted, nothing pending', false, 80),
  ('on_hold', 'On hold', 'నిలిపివేయబడింది', 'Paused, with a mandatory reason', true, 90),
  ('cancelled', 'Cancelled', 'రద్దయింది', 'Dropped, with a mandatory reason', true, 100)
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- proj.delay_reasons: reasons for slipped milestones, holds, cancellations and corrections (platform table)
-- ---------------------------------------------------------------------------------------------
create table proj.delay_reasons (
  code             text primary key check (code ~ '^[a-z][a-z0-9_]{1,39}$'),
  name_en          text not null check (length(btrim(name_en)) between 1 and 120),
  name_te          text check (name_te is null or length(name_te) <= 160),
  note_required    boolean not null default false,
  sort_order       integer not null default 100,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table proj.delay_reasons is 'Reason taxonomy (CORE_FOUNDATION §5, §12): why a milestone slipped, why a project or unit is on hold or cancelled, or why a stage is corrected backwards. Seeded with the examples CORE_FOUNDATION §3 names; the Super Admin adds more. Platform table; members read.';
comment on column proj.delay_reasons.code is 'Stable reason code.';
comment on column proj.delay_reasons.name_en is 'English label.';
comment on column proj.delay_reasons.name_te is 'Telugu label (working translation pending native-speaker review).';
comment on column proj.delay_reasons.note_required is 'true = a note explaining the reason is required (e.g. other).';
comment on column proj.delay_reasons.sort_order is 'Display order.';

insert into proj.delay_reasons (code, name_en, name_te, note_required, sort_order) values
  ('beneficiary_not_interested', 'Beneficiary not interested', 'లబ్ధిదారు ఆసక్తి చూపలేదు', false, 10),
  ('water_issue', 'Water issue', 'నీటి సమస్య', false, 20),
  ('fund_lapse', 'Fund lapse', 'నిధులు మురిగిపోయాయి', false, 30),
  ('other', 'Other (explain in the note)', 'ఇతర కారణం (నోట్‌లో వివరించండి)', true, 100)
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------------------------
-- proj.project_types: versioned templates (state or district; CORE_FOUNDATION §12, F7)
-- ---------------------------------------------------------------------------------------------
create table proj.project_types (
  id               uuid primary key default gen_random_uuid(),
  code             text not null check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and length(code) <= 80),
  version          integer not null check (version between 1 and 1000),
  district_id      uuid references core.districts (id),
  name_en          text not null check (length(btrim(name_en)) between 1 and 160),
  name_te          text check (name_te is null or length(name_te) <= 200),
  description_en   text check (description_en is null or length(description_en) <= 2000),
  description_te   text check (description_te is null or length(description_te) <= 3000),
  category_code    text check (category_code is null or (category_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' and length(category_code) <= 80)),
  programme_id     uuid references proj.programmes (id),
  status           text not null default 'draft' check (status in ('draft', 'published', 'retired')),
  published_at     timestamptz,
  template         jsonb not null check (jsonb_typeof(template) = 'object'),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  source_system    text not null default 'platform',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint project_types_code_version unique (code, version),
  constraint project_types_published_stamped check (status = 'draft' or published_at is not null)
);

comment on table proj.project_types is 'Project-type templates (CORE_FOUNDATION §12, ADR-17 F7; DATABASE_DESIGN §14.1.2): legs, project and unit stages mapped to canonical statuses, milestones with SLA offsets, required documents and the stage each gates, district fields and unit rules, as a validated jsonb. Versioned: a published version is immutable and projects pin it; a change is a new version. district_id null = a state template. Members read; the Super Admin writes.';
comment on column proj.project_types.id is 'Row id (what a project pins).';
comment on column proj.project_types.code is 'Stable template code shared by all its versions (e.g. ent.women_entrepreneurs).';
comment on column proj.project_types.version is 'Version number; unique per code.';
comment on column proj.project_types.district_id is 'null = a state template every district may use; else a district template usable only there.';
comment on column proj.project_types.name_en is 'English name.';
comment on column proj.project_types.name_te is 'Telugu name (working translation).';
comment on column proj.project_types.description_en is 'What the template is for and where its stage names come from.';
comment on column proj.project_types.description_te is 'Telugu description (working translation).';
comment on column proj.project_types.category_code is 'Category node (CORE_FOUNDATION §12); an FK to config.categories once that table exists.';
comment on column proj.project_types.programme_id is 'Default programme of projects of this type (proj.programmes); a project may name another.';
comment on column proj.project_types.status is 'draft | published (usable, immutable) | retired (no new projects).';
comment on column proj.project_types.published_at is 'When the version was published.';
comment on column proj.project_types.template is 'The template (validated by proj.tg_project_type_guard): legs[], project_stages[], unit_stages[], milestones[], documents[], project_fields[], unit{kinds, label, sector_required, sectors[]}, sources_en.';

create unique index project_types_source_idx on proj.project_types (source_system, source_record_id) where source_record_id is not null;
create index project_types_district_idx on proj.project_types (district_id);

-- ---------------------------------------------------------------------------------------------
-- Template helpers
-- ---------------------------------------------------------------------------------------------
-- Stages of a template at a level (project | unit): unit_stages when given, else project_stages. seq = position among
-- the non-exception stages (null for exception stages such as on hold and cancelled).
create function proj.stage_list(p_template jsonb, p_level text)
returns table (ord integer, seq integer, code text, canonical text, is_exception boolean, achieves boolean, name_en text, name_te text)
language sql
stable
security definer
set search_path = ''
as $$
  with s as (
    select e.value as d, e.ordinality::int as ord
      from jsonb_array_elements(
             case when p_level = 'unit' and jsonb_typeof(p_template -> 'unit_stages') = 'array' then p_template -> 'unit_stages'
                  when jsonb_typeof(p_template -> 'project_stages') = 'array' then p_template -> 'project_stages'
                  else '[]'::jsonb end) with ordinality as e(value, ordinality)
  ),
  x as (
    select s.ord, s.d, coalesce(c.reason_required, false) as exc
      from s left join proj.canonical_statuses c on c.code = s.d ->> 'canonical' and c.deleted_at is null
  )
  select x.ord,
         case when not x.exc then (row_number() over (partition by x.exc order by x.ord))::int end,
         x.d ->> 'code', x.d ->> 'canonical', x.exc, coalesce((x.d ->> 'counts_as_achievement')::boolean, false),
         x.d ->> 'name_en', x.d ->> 'name_te'
    from x
   order by x.ord;
$$;

comment on function proj.stage_list(jsonb, text) is 'Stages of a project-type template at a level (project | unit; unit_stages when the template has them, else project_stages) in order, with the canonical status, whether it is an exception stage (canonical reason_required), whether it counts as achievement, and seq = position among the non-exception stages (null for exceptions). Reads only configuration.';

create function proj.stage_seq(p_template jsonb, p_level text, p_code text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$ select s.seq from proj.stage_list(p_template, p_level) s where s.code = p_code limit 1 $$;

comment on function proj.stage_seq(jsonb, text, text) is 'Position of a stage among the non-exception stages of a template level (null for an exception or unknown stage).';

create function proj.validate_stages(p_stages jsonb, p_name text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_stage  jsonb;
  v_codes  text[] := '{}';
  v_normal integer := 0;
  v_first  boolean := true;
  v_exc    boolean;
begin
  if jsonb_typeof(p_stages) is distinct from 'array' or jsonb_array_length(p_stages) = 0 then
    raise exception using errcode = '22023', message = format('template: %s must be a non-empty list', p_name);
  end if;
  for v_stage in select value from jsonb_array_elements(p_stages) loop
    if jsonb_typeof(v_stage) <> 'object' or coalesce(v_stage ->> 'code', '') !~ '^[a-z][a-z0-9_]{0,39}$'
       or nullif(btrim(coalesce(v_stage ->> 'name_en', '')), '') is null then
      raise exception using errcode = '22023', message = format('template: every stage of %s needs a code and an English name', p_name);
    end if;
    if v_stage ->> 'code' = any (v_codes) then
      raise exception using errcode = '22023', message = format('template: stage %s appears twice in %s', v_stage ->> 'code', p_name);
    end if;
    v_codes := v_codes || (v_stage ->> 'code');
    select c.reason_required into v_exc from proj.canonical_statuses c where c.code = v_stage ->> 'canonical' and c.deleted_at is null;
    if not found then
      raise exception using errcode = '22023', message = format('template: stage %s maps to an unknown canonical status', v_stage ->> 'code');
    end if;
    if v_stage ? 'counts_as_achievement' and jsonb_typeof(v_stage -> 'counts_as_achievement') <> 'boolean' then
      raise exception using errcode = '22023', message = 'template: counts_as_achievement is true or false';
    end if;
    if v_exc and coalesce((v_stage ->> 'counts_as_achievement')::boolean, false) then
      raise exception using errcode = '22023', message = 'template: an exception stage (on hold, cancelled) cannot count as achievement';
    end if;
    if v_first and v_exc then
      raise exception using errcode = '22023', message = format('template: the first stage of %s cannot be an exception stage', p_name);
    end if;
    v_first := false;
    if not v_exc then v_normal := v_normal + 1; end if;
  end loop;
end;
$$;

comment on function proj.validate_stages(jsonb, text) is 'Checks one stage list of a template: non-empty, unique codes, English names, a known canonical status per stage, the first stage not an exception, exception stages never counting as achievement.';

create function proj.validate_template(p_template jsonb)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_item  jsonb;
  v_keys  text[] := '{}';
  v_lead  integer := 0;
  v_level text;
  v_kinds text[];
begin
  -- legs
  if jsonb_typeof(p_template -> 'legs') is distinct from 'array' or jsonb_array_length(p_template -> 'legs') = 0 then
    raise exception using errcode = '22023', message = 'template: legs must be a non-empty list (every project has at least one leg)';
  end if;
  for v_item in select value from jsonb_array_elements(p_template -> 'legs') loop
    if coalesce(v_item ->> 'key', '') !~ '^[a-z][a-z0-9_]{0,39}$' or nullif(btrim(coalesce(v_item ->> 'name_en', '')), '') is null
       or v_item ->> 'key' = any (v_keys) then
      raise exception using errcode = '22023', message = 'template: every leg needs a unique key and an English name';
    end if;
    if v_item ? 'category_code' and coalesce(v_item ->> 'category_code', '') !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' then
      raise exception using errcode = '22023', message = 'template: a leg category is a category code';
    end if;
    v_keys := v_keys || (v_item ->> 'key');
    if coalesce((v_item ->> 'lead')::boolean, false) then v_lead := v_lead + 1; end if;
  end loop;
  if v_lead <> 1 then
    raise exception using errcode = '22023', message = 'template: exactly one leg is the lead';
  end if;

  perform proj.validate_stages(p_template -> 'project_stages', 'project_stages');
  if p_template ? 'unit_stages' then
    perform proj.validate_stages(p_template -> 'unit_stages', 'unit_stages');
  end if;

  -- milestones
  v_keys := '{}';
  if p_template ? 'milestones' then
    if jsonb_typeof(p_template -> 'milestones') <> 'array' then
      raise exception using errcode = '22023', message = 'template: milestones is a list';
    end if;
    for v_item in select value from jsonb_array_elements(p_template -> 'milestones') loop
      v_level := v_item ->> 'applies_to';
      if coalesce(v_item ->> 'code', '') !~ '^[a-z][a-z0-9_]{0,39}$' or nullif(btrim(coalesce(v_item ->> 'name_en', '')), '') is null
         or (v_level || ':' || (v_item ->> 'code')) = any (v_keys) or v_level is null or v_level not in ('project', 'unit') then
        raise exception using errcode = '22023', message = 'template: every milestone needs a unique code, an English name and applies_to project or unit';
      end if;
      v_keys := v_keys || (v_level || ':' || (v_item ->> 'code'));
      if proj.stage_seq(p_template, v_level, v_item ->> 'stage') is null then
        raise exception using errcode = '22023', message = format('template: milestone %s must name a non-exception stage of its level', v_item ->> 'code');
      end if;
      if v_item ? 'sla_days' and jsonb_typeof(v_item -> 'sla_days') <> 'null'
         and (jsonb_typeof(v_item -> 'sla_days') <> 'number' or (v_item ->> 'sla_days')::numeric not between 0 and 3650
              or (v_item ->> 'sla_days')::numeric <> trunc((v_item ->> 'sla_days')::numeric)) then
        raise exception using errcode = '22023', message = 'template: sla_days is a whole number of days (0-3650) or null';
      end if;
    end loop;
  end if;

  -- documents
  v_keys := '{}';
  if p_template ? 'documents' then
    if jsonb_typeof(p_template -> 'documents') <> 'array' then
      raise exception using errcode = '22023', message = 'template: documents is a list';
    end if;
    for v_item in select value from jsonb_array_elements(p_template -> 'documents') loop
      if coalesce(v_item ->> 'code', '') !~ '^[a-z][a-z0-9_]{0,39}$' or nullif(btrim(coalesce(v_item ->> 'name_en', '')), '') is null
         or v_item ->> 'code' = any (v_keys) then
        raise exception using errcode = '22023', message = 'template: every document needs a unique code and an English name';
      end if;
      if v_item ->> 'gates_stage' is not null
         and not exists (select 1 from proj.stage_list(p_template, 'project') s where s.code = v_item ->> 'gates_stage')
         and not exists (select 1 from proj.stage_list(p_template, 'unit') s where s.code = v_item ->> 'gates_stage') then
        raise exception using errcode = '22023', message = format('template: document %s gates an unknown stage', v_item ->> 'code');
      end if;
      v_keys := v_keys || (v_item ->> 'code');
    end loop;
  end if;

  -- district fields
  v_keys := '{}';
  if p_template ? 'project_fields' then
    if jsonb_typeof(p_template -> 'project_fields') <> 'array' then
      raise exception using errcode = '22023', message = 'template: project_fields is a list';
    end if;
    for v_item in select value from jsonb_array_elements(p_template -> 'project_fields') loop
      if coalesce(v_item ->> 'key', '') !~ '^[a-z][a-z0-9_]{0,39}$' or nullif(btrim(coalesce(v_item ->> 'name_en', '')), '') is null
         or v_item ->> 'key' = any (v_keys) or coalesce(v_item ->> 'kind', '') not in ('text', 'number', 'date', 'boolean') then
        raise exception using errcode = '22023', message = 'template: every field needs a unique key, an English name and a kind (text, number, date, boolean)';
      end if;
      v_keys := v_keys || (v_item ->> 'key');
    end loop;
  end if;

  -- unit rules
  if p_template ? 'unit' then
    if jsonb_typeof(p_template -> 'unit') <> 'object' or jsonb_typeof(p_template #> '{unit,kinds}') <> 'array'
       or jsonb_array_length(p_template #> '{unit,kinds}') = 0 then
      raise exception using errcode = '22023', message = 'template: unit.kinds must be a non-empty list';
    end if;
    select array_agg(k) into v_kinds from jsonb_array_elements_text(p_template #> '{unit,kinds}') k;
    if exists (select 1 from unnest(v_kinds) k where k not in ('site', 'facility', 'asset', 'household', 'group_unit', 'individual_enterprise')) then
      raise exception using errcode = '22023', message = 'template: unknown unit kind';
    end if;
    if coalesce(p_template #>> '{unit,label}', 'optional') not in ('none', 'optional', 'required') then
      raise exception using errcode = '22023', message = 'template: unit.label is none, optional or required';
    end if;
    if 'individual_enterprise' = any (v_kinds) and coalesce(p_template #>> '{unit,label}', 'optional') <> 'none' then
      raise exception using errcode = '22023', message = 'template: individual enterprises carry no label (they are known by their code)';
    end if;
    v_keys := '{}';
    if p_template -> 'unit' ? 'sectors' then
      if jsonb_typeof(p_template #> '{unit,sectors}') <> 'array' then
        raise exception using errcode = '22023', message = 'template: unit.sectors is a list';
      end if;
      for v_item in select value from jsonb_array_elements(p_template #> '{unit,sectors}') loop
        if coalesce(v_item ->> 'code', '') !~ '^[a-z][a-z0-9_]{0,39}$' or nullif(btrim(coalesce(v_item ->> 'name_en', '')), '') is null
           or v_item ->> 'code' = any (v_keys) or coalesce(v_item ->> 'group', '') not in ('farm', 'non_farm') then
          raise exception using errcode = '22023', message = 'template: every sector needs a unique code, an English name and a group (farm, non_farm)';
        end if;
        v_keys := v_keys || (v_item ->> 'code');
      end loop;
    end if;
  end if;
end;
$$;

comment on function proj.validate_template(jsonb) is 'Validates a project-type template (DATABASE_DESIGN §14.1.2): legs (exactly one lead), project and unit stages, milestones (applies_to, a non-exception stage, sla_days), documents (gates_stage), district fields (kinds), unit rules (kinds, label, sectors). Raises 22023 with the first problem.';

create function proj.check_details(p_fields jsonb, p_details jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_key   text;
  v_field jsonb;
  v_value jsonb;
begin
  for v_key in select jsonb_object_keys(p_details) loop
    select f into v_field from jsonb_array_elements(coalesce(p_fields, '[]'::jsonb)) f where f ->> 'key' = v_key;
    if v_field is null then
      raise exception using errcode = '22023', message = format('fields: %s is not a field of this project type', v_key);
    end if;
    v_value := p_details -> v_key;
    if jsonb_typeof(v_value) = 'null' then continue; end if;
    if (v_field ->> 'kind' = 'text' and (jsonb_typeof(v_value) <> 'string' or length(v_value #>> '{}') > 1000))
       or (v_field ->> 'kind' = 'number' and jsonb_typeof(v_value) <> 'number')
       or (v_field ->> 'kind' = 'boolean' and jsonb_typeof(v_value) <> 'boolean')
       or (v_field ->> 'kind' = 'date' and (jsonb_typeof(v_value) <> 'string' or (v_value #>> '{}') !~ '^\d{4}-\d{2}-\d{2}$')) then
      raise exception using errcode = '22023', message = format('fields: %s has the wrong kind of value', v_key);
    end if;
  end loop;
  for v_field in select f from jsonb_array_elements(coalesce(p_fields, '[]'::jsonb)) f loop
    if coalesce((v_field ->> 'required')::boolean, false)
       and (not p_details ? (v_field ->> 'key') or jsonb_typeof(p_details -> (v_field ->> 'key')) = 'null'
            or btrim(coalesce(p_details ->> (v_field ->> 'key'), '')) = '') then
      raise exception using errcode = '22023', message = format('fields: %s is required', v_field ->> 'key');
    end if;
  end loop;
end;
$$;

comment on function proj.check_details(jsonb, jsonb) is 'Checks district-defined values (projects.details) against the template''s project_fields: known keys only, the right kind (text <= 1000, number, boolean, ISO date), required fields present.';

create function proj.tg_project_type_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fixed text[] := array['status', 'published_at', 'updated_at', 'updated_by', 'row_version', 'record_status'];
begin
  if tg_op = 'UPDATE' and old.status in ('published', 'retired') then
    if (to_jsonb(new) - v_fixed) is distinct from (to_jsonb(old) - v_fixed) then
      raise exception using errcode = '42501', message = 'project types: a published version is fixed; create a new version instead';
    end if;
    if new.status is distinct from old.status and not (old.status = 'published' and new.status = 'retired') then
      raise exception using errcode = '22023', message = 'project types: a published version can only be retired';
    end if;
    return new;
  end if;
  perform proj.validate_template(new.template);
  if new.status <> 'draft' then
    new.published_at := coalesce(new.published_at, now());
  end if;
  return new;
end;
$$;

comment on function proj.tg_project_type_guard() is 'BEFORE INSERT/UPDATE on proj.project_types: validates the template (proj.validate_template); a published version is immutable and can only be retired; published_at is stamped when a version leaves draft.';

-- ---------------------------------------------------------------------------------------------
-- proj.projects
-- ---------------------------------------------------------------------------------------------
create table proj.projects (
  id                  uuid primary key default gen_random_uuid(),
  district_id         uuid not null references core.districts (id),
  geo_unit_id         uuid not null references geo.geo_units (id),
  geo_path            extensions.ltree,
  code                text not null check (code ~ '^PRJ-[0-9]+-[0-9]{4}-[0-9]{4,}$'),
  project_type_id     uuid not null references proj.project_types (id),
  programme_id        uuid references proj.programmes (id),
  name_en             text not null check (length(btrim(name_en)) between 1 and 200),
  name_te             text check (name_te is null or length(name_te) <= 200),
  description         text check (description is null or length(description) <= 4000),
  source_reference    text check (source_reference is null or length(source_reference) <= 300),
  sanctioned_on       date,
  start_date          date not null,
  sanctioned_amount   numeric(14, 2) check (sanctioned_amount is null or sanctioned_amount >= 0),
  details             jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  stage_code          text not null,
  canonical_status    text not null references proj.canonical_statuses (code),
  progress_stage_code text not null,
  stage_changed_at    timestamptz not null default now(),
  last_event_at       timestamptz,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level         core.trust_level not null default 'reported',
  data_class          core.data_class not null default 'internal',
  source_system       text not null default 'portal',
  source_record_id    text,
  import_batch_id     uuid,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz
);

comment on table proj.projects is 'Projects (CORE_FOUNDATION §2, ADR-17): one district''s execution of something with an owner and a goal, on a pinned project-type version. Stage and canonical status are a read model maintained only by accepted events (proj.events); legs and project milestones come from the template on insert (DATABASE_DESIGN §14.1.2).';
comment on column proj.projects.geo_unit_id is 'Place of the project (required): the district unit for a district-wide project, or a mandal or village of the district. Drives RLS (read reaches: an APM sees district-wide projects and those of their mandal).';
comment on column proj.projects.code is 'Human code PRJ-{LGD district code}-{YYYY}-{NNNN}, generated per district and year (CORE_FOUNDATION §9), never reused.';
comment on column proj.projects.project_type_id is 'Pinned project-type version (proj.project_types; published, state or this district). Fixed after insert.';
comment on column proj.projects.programme_id is 'Programme, scheme or fund line (proj.programmes); defaults to the type''s programme.';
comment on column proj.projects.name_en is 'Project name in English (required).';
comment on column proj.projects.name_te is 'Project name in Telugu.';
comment on column proj.projects.description is 'What the project does.';
comment on column proj.projects.source_reference is 'Source letter or order as written (e.g. SERP letter number and date).';
comment on column proj.projects.sanctioned_on is 'Date of sanction (not in the future).';
comment on column proj.projects.start_date is 'Start date (required): the base of the template''s SLA offsets for project milestones.';
comment on column proj.projects.sanctioned_amount is 'Sanctioned amount in rupees.';
comment on column proj.projects.details is 'District-defined field values, validated against the template''s project_fields (proj.check_details).';
comment on column proj.projects.stage_code is 'Current stage (read model; set only from accepted events).';
comment on column proj.projects.canonical_status is 'Canonical status of the current stage (read model).';
comment on column proj.projects.progress_stage_code is 'Last non-exception stage reached (read model): the base of the next-stage rule and of cumulative counts.';
comment on column proj.projects.stage_changed_at is 'When the current stage was reached (occurred_at of the event).';
comment on column proj.projects.last_event_at is 'occurred_at of the latest accepted event (for the stale flag).';

create unique index projects_code_idx on proj.projects (code);
create index projects_district_idx on proj.projects (district_id);
create index projects_geo_path_gist on proj.projects using gist (geo_path);
create index projects_type_idx on proj.projects (project_type_id);
create index projects_programme_idx on proj.projects (programme_id) where programme_id is not null;
create unique index projects_source_idx on proj.projects (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.legs
-- ---------------------------------------------------------------------------------------------
create table proj.legs (
  id               uuid primary key default gen_random_uuid(),
  project_id       uuid not null references proj.projects (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  seq              smallint not null check (seq between 1 and 50),
  key              text not null check (key ~ '^[a-z][a-z0-9_]{0,39}$'),
  name_en          text not null check (length(btrim(name_en)) between 1 and 200),
  name_te          text check (name_te is null or length(name_te) <= 200),
  category_code    text check (category_code is null or (category_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' and length(category_code) <= 80)),
  is_lead          boolean not null default false,
  status           text not null default 'planned' check (status in ('planned', 'active', 'handed_over', 'closed')),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table proj.legs is 'Legs of a project (CORE_FOUNDATION §13, ADR-17 F10): every project has at least one; one is the lead (its category counts the project). Created from the template; district and geography follow the project. A handover is an event.';
comment on column proj.legs.project_id is 'The project (fixed after insert).';
comment on column proj.legs.seq is 'Order of the leg in the project.';
comment on column proj.legs.key is 'Leg key from the template.';
comment on column proj.legs.name_en is 'Leg name in English.';
comment on column proj.legs.name_te is 'Leg name in Telugu.';
comment on column proj.legs.category_code is 'Category node of the leg (leg-level measures count under it, F11).';
comment on column proj.legs.is_lead is 'true = the lead leg (exactly one per project).';
comment on column proj.legs.status is 'planned | active | handed_over | closed (handover events move it).';

create unique index legs_seq_idx on proj.legs (project_id, seq) where deleted_at is null;
create unique index legs_key_idx on proj.legs (project_id, key) where deleted_at is null;
create unique index legs_lead_idx on proj.legs (project_id) where is_lead and deleted_at is null;
create index legs_district_idx on proj.legs (district_id);
create index legs_geo_path_gist on proj.legs using gist (geo_path);
create unique index legs_source_idx on proj.legs (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.units
-- ---------------------------------------------------------------------------------------------
create table proj.units (
  id                  uuid primary key default gen_random_uuid(),
  project_id          uuid not null references proj.projects (id),
  leg_id              uuid references proj.legs (id),
  district_id         uuid not null references core.districts (id),
  geo_unit_id         uuid not null references geo.geo_units (id),
  geo_path            extensions.ltree,
  code                text not null check (code ~ '^UNT-[0-9]+-[0-9]{4}-[0-9]{6,}$'),
  unit_kind           text not null check (unit_kind in ('site', 'facility', 'asset', 'household', 'group_unit', 'individual_enterprise')),
  label               text check (label is null or length(btrim(label)) between 1 and 200),
  sector_code         text check (sector_code is null or sector_code ~ '^[a-z][a-z0-9_]{0,39}$'),
  activity_en         text check (activity_en is null or length(activity_en) <= 300),
  activity_te         text check (activity_te is null or length(activity_te) <= 300),
  is_new_enterprise   boolean,
  investment_amount   numeric(14, 2) check (investment_amount is null or investment_amount >= 0),
  credit_amount       numeric(14, 2) check (credit_amount is null or credit_amount >= 0),
  credit_programme_id uuid references proj.programmes (id),
  start_date          date not null,
  owner_member_id     uuid,
  details             jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  stage_code          text not null,
  canonical_status    text not null references proj.canonical_statuses (code),
  progress_stage_code text not null,
  stage_changed_at    timestamptz not null default now(),
  last_event_at       timestamptz,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level         core.trust_level not null default 'reported',
  data_class          core.data_class not null default 'internal',
  source_system       text not null default 'portal',
  source_record_id    text,
  import_batch_id     uuid,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint units_owner_member_blocked check (owner_member_id is null),
  constraint units_enterprise_no_label check (unit_kind <> 'individual_enterprise' or label is null)
);

comment on table proj.units is 'Units (CORE_FOUNDATION §2, ADR-17 F4): the thing that gets grounded and counted: a site, facility, asset, household, group unit or an individual enterprise (the women-entrepreneur pipeline). Counts always come from units. Stage and canonical status are a read model maintained only by accepted events. No member personal data in slice 1 (OPEN_DECISIONS #10, #100).';
comment on column proj.units.project_id is 'The project the unit belongs to (fixed after insert).';
comment on column proj.units.leg_id is 'Leg of the project (default: the lead leg).';
comment on column proj.units.geo_unit_id is 'Place of the unit (required): a mandal or village inside the project''s place. Drives RLS (proj.unit.read over this place).';
comment on column proj.units.code is 'Human code UNT-{LGD district code}-{YYYY}-{NNNNNN}, generated per district and year, never reused; how an individual enterprise is known.';
comment on column proj.units.unit_kind is 'site | facility | asset | household | group_unit | individual_enterprise; allowed kinds come from the template (unit.kinds). Fixed after insert.';
comment on column proj.units.label is 'Short label for a site, facility or asset (e.g. "PAVK 3"); always null for an individual enterprise (known by its code, no names).';
comment on column proj.units.sector_code is 'Livelihood sector code from the template''s unit.sectors (SCHEME_CATALOGUE §3 for the entrepreneur pipeline); the farm / non-farm split comes from its group.';
comment on column proj.units.activity_en is 'Activity in English (e.g. "Dairy, 2 milch animals"); no personal names.';
comment on column proj.units.activity_te is 'Activity in Telugu.';
comment on column proj.units.is_new_enterprise is 'true = a new enterprise, false = an existing one expanded (SERP''s new / existing split); null = not recorded.';
comment on column proj.units.investment_amount is 'Planned unit cost / investment in rupees (as in the micro credit plan).';
comment on column proj.units.credit_amount is 'Credit sanctioned in rupees.';
comment on column proj.units.credit_programme_id is 'Credit fund line (proj.programmes, e.g. bank linkage); null = none recorded.';
comment on column proj.units.start_date is 'Start date of the unit (required; default today IST): the base of unit SLA offsets.';
comment on column proj.units.owner_member_id is 'Reserved for the one owner member of an individual enterprise (CORE_FOUNDATION §14.5). BLOCKED: always null (check) until the DPDP review (OPEN_DECISIONS #100); no member is named in slice 1.';
comment on column proj.units.details is 'Further unit values (template-defined, reserved; empty in slice 1).';
comment on column proj.units.stage_code is 'Current stage (read model; set only from accepted events).';
comment on column proj.units.canonical_status is 'Canonical status of the current stage (read model).';
comment on column proj.units.progress_stage_code is 'Last non-exception stage reached (read model): the base of the next-stage rule and of cumulative pipeline counts.';
comment on column proj.units.stage_changed_at is 'When the current stage was reached (occurred_at of the event).';
comment on column proj.units.last_event_at is 'occurred_at of the latest accepted event.';

create unique index units_code_idx on proj.units (code);
create index units_district_idx on proj.units (district_id);
create index units_geo_path_gist on proj.units using gist (geo_path);
create index units_project_idx on proj.units (project_id);
create unique index units_source_idx on proj.units (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.events: append-only tracking history (CORE_FOUNDATION §4, F3)
-- ---------------------------------------------------------------------------------------------
create table proj.events (
  id               uuid primary key default gen_random_uuid(),
  project_id       uuid not null references proj.projects (id),
  unit_id          uuid references proj.units (id),
  leg_id           uuid references proj.legs (id),
  to_leg_id        uuid references proj.legs (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('created', 'status_change', 'progress_update', 'visit', 'fund_event', 'document',
                                                 'issue', 'handover', 'assignment_change', 'comment', 'system')),
  from_stage       text,
  to_stage         text,
  from_canonical   text references proj.canonical_statuses (code),
  to_canonical     text references proj.canonical_statuses (code),
  reason_code      text references proj.delay_reasons (code),
  note             text check (note is null or length(note) <= 2000),
  quantities       jsonb not null default '{}'::jsonb check (jsonb_typeof(quantities) = 'object'),
  occurred_at      timestamptz not null default now(),
  recorded_at      timestamptz not null default now(),
  actor_type       text not null default 'user' check (actor_type in ('user', 'partner', 'system', 'import')),
  source           text not null default 'portal' check (source in ('portal', 'field_app', 'partner_portal', 'import', 'api', 'ai_agent')),
  visibility       text not null default 'internal' check (visibility in ('internal', 'partner', 'public_eligible')),
  review_state     text not null default 'pending' check (review_state in ('auto_accepted', 'pending', 'accepted', 'returned')),
  reviewed_by      uuid references auth.users (id) on delete set null,
  reviewed_at      timestamptz,
  review_note      text check (review_note is null or length(review_note) <= 1000),
  client_uuid      uuid,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint events_never_deleted check (deleted_at is null),
  constraint events_status_change_stage check (kind <> 'status_change' or to_stage is not null),
  constraint events_handover_legs check (kind <> 'handover' or (leg_id is not null and to_leg_id is not null and leg_id <> to_leg_id)),
  constraint events_reviewed_stamped check (review_state not in ('accepted', 'returned') or reviewed_at is not null)
);

comment on table proj.events is 'Tracking history (CORE_FOUNDATION §4, ADR-17 F3): append-only events of a project or unit (status changes, progress updates, issues, handovers; visits, fund events and documents reserved for later slices). Current status is derived from accepted events. Never deleted or changed: after insert only pending -> accepted / returned (proj.tg_event_guard). Partner / CRP / APM updates enter as pending and a reviewer (never the author) accepts or returns them.';
comment on column proj.events.project_id is 'The project the event is about (fixed).';
comment on column proj.events.unit_id is 'The unit the event is about; null = the project itself.';
comment on column proj.events.leg_id is 'Leg the event belongs to (handover: the leg handing over).';
comment on column proj.events.to_leg_id is 'Handover only: the leg taking over.';
comment on column proj.events.geo_unit_id is 'Place of the subject (copied from the unit or project); drives RLS.';
comment on column proj.events.kind is 'created | status_change | progress_update | visit | fund_event | document | issue | handover | assignment_change | comment | system. The portal records status_change, progress_update, issue and handover in slice 1.';
comment on column proj.events.from_stage is 'Status change: the stage before (set by the guard).';
comment on column proj.events.to_stage is 'Status change: the stage reached (a stage of the pinned template).';
comment on column proj.events.from_canonical is 'Canonical status before.';
comment on column proj.events.to_canonical is 'Canonical status after (set by the guard from the template).';
comment on column proj.events.reason_code is 'Reason (proj.delay_reasons): required for on hold / cancelled, for a backward correction and when a milestone is reached late.';
comment on column proj.events.note is 'What happened, in the author''s words (required for an issue).';
comment on column proj.events.quantities is 'Progress figures as numbers, e.g. {"acres": 0.5, "farmers": 28} (validated: numbers only).';
comment on column proj.events.occurred_at is 'When it happened (not in the future).';
comment on column proj.events.recorded_at is 'When it was entered (set by the guard for portal entries; the field app sends its own capture time as occurred_at).';
comment on column proj.events.actor_type is 'user | partner | system | import.';
comment on column proj.events.source is 'portal | field_app | partner_portal | import | api | ai_agent.';
comment on column proj.events.visibility is 'internal | partner | public_eligible (public use needs the content workflow).';
comment on column proj.events.review_state is 'auto_accepted (the author holds proj.event.review) | pending | accepted | returned. Decided by permission, never chosen by the author; handovers are always pending.';
comment on column proj.events.reviewed_by is 'Reviewer (set from the session; never the author).';
comment on column proj.events.reviewed_at is 'When it was accepted or returned.';
comment on column proj.events.review_note is 'Reviewer''s note (required when returning).';
comment on column proj.events.client_uuid is 'Idempotency key from the client (offline field app, form retries): unique, so a retry never duplicates an event.';

create unique index events_client_uuid_idx on proj.events (client_uuid) where client_uuid is not null;
create index events_district_project_idx on proj.events (district_id, project_id, occurred_at);
create index events_unit_idx on proj.events (unit_id, occurred_at) where unit_id is not null;
create index events_geo_path_gist on proj.events using gist (geo_path);
create index events_pending_idx on proj.events (district_id) where review_state = 'pending';
create unique index events_one_pending_status_idx on proj.events (project_id, coalesce(unit_id, '00000000-0000-0000-0000-000000000000'::uuid))
  where kind = 'status_change' and review_state = 'pending';
create unique index events_source_idx on proj.events (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.milestones
-- ---------------------------------------------------------------------------------------------
create table proj.milestones (
  id                uuid primary key default gen_random_uuid(),
  project_id        uuid not null references proj.projects (id),
  unit_id           uuid references proj.units (id),
  leg_id            uuid references proj.legs (id),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  code              text not null check (code ~ '^[a-z][a-z0-9_]{0,39}$'),
  name_en           text not null check (length(btrim(name_en)) between 1 and 200),
  name_te           text check (name_te is null or length(name_te) <= 200),
  stage_code        text not null,
  seq               smallint not null check (seq between 1 and 200),
  planned_on        date,
  actual_on         date,
  reached_event_id  uuid references proj.events (id),
  delay_reason_code text references proj.delay_reasons (code),
  delay_note        text check (delay_note is null or length(delay_note) <= 1000),
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'portal',
  source_record_id  text,
  import_batch_id   uuid,
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz
);

comment on table proj.milestones is 'Milestones of a project or unit (CORE_FOUNDATION §5): generated from the template (planned = start date + SLA offset); actual = the date of the accepted event that reached the stage. A delay reason is required when one is reached late and can be given for one that is overdue. Users change only the delay reason and note.';
comment on column proj.milestones.project_id is 'The project (fixed).';
comment on column proj.milestones.unit_id is 'The unit for a unit milestone; null = a project milestone.';
comment on column proj.milestones.leg_id is 'Leg of the milestone (template leg; null = the project as a whole).';
comment on column proj.milestones.code is 'Milestone code from the template.';
comment on column proj.milestones.name_en is 'Milestone name in English (copied from the template version).';
comment on column proj.milestones.name_te is 'Milestone name in Telugu.';
comment on column proj.milestones.stage_code is 'Stage whose (accepted) arrival reaches the milestone.';
comment on column proj.milestones.seq is 'Order of the milestone in the template.';
comment on column proj.milestones.planned_on is 'Planned date: start date + sla_days (null when the template sets no SLA).';
comment on column proj.milestones.actual_on is 'Actual date: occurred_at (IST date) of the accepted event that reached the stage; cleared by a backward correction.';
comment on column proj.milestones.reached_event_id is 'The accepted event that reached the milestone.';
comment on column proj.milestones.delay_reason_code is 'Why it slipped (proj.delay_reasons); only for a late milestone.';
comment on column proj.milestones.delay_note is 'Details of the delay.';

create unique index milestones_subject_idx on proj.milestones (project_id, coalesce(unit_id, '00000000-0000-0000-0000-000000000000'::uuid), code)
  where deleted_at is null;
create index milestones_unit_idx on proj.milestones (unit_id) where unit_id is not null;
create index milestones_district_idx on proj.milestones (district_id);
create index milestones_geo_path_gist on proj.milestones using gist (geo_path);
create unique index milestones_source_idx on proj.milestones (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.assignments: the one assignment table (CORE_FOUNDATION §6, F5)
-- ---------------------------------------------------------------------------------------------
create table proj.assignments (
  id               uuid primary key default gen_random_uuid(),
  project_id       uuid not null references proj.projects (id),
  leg_id           uuid references proj.legs (id),
  unit_id          uuid references proj.units (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  assignee_user_id uuid not null references auth.users (id),
  role             text not null check (role in ('owner', 'updater', 'reviewer', 'watcher')),
  valid_from       date not null default ((now() at time zone 'Asia/Kolkata')::date),
  valid_to         date,
  note             text check (note is null or length(note) <= 500),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint assignments_period check (valid_to is null or valid_to >= valid_from)
);

comment on table proj.assignments is 'Who owns, updates, reviews or watches a project, leg or unit (CORE_FOUNDATION §6, ADR-17 F5): time-bound and audited; at most one current owner per subject. In slice 1 an assignment names people (RACI) but does not widen access: RLS is by place (OPEN_DECISIONS #103). Partner organisations as assignees come with the partner registry.';
comment on column proj.assignments.project_id is 'The project (fixed).';
comment on column proj.assignments.leg_id is 'Leg the assignment is for (null = the whole project).';
comment on column proj.assignments.unit_id is 'Unit the assignment is for (null = project or leg).';
comment on column proj.assignments.assignee_user_id is 'The person (auth.users id); must hold a current role assignment in the district when set (fixed after insert).';
comment on column proj.assignments.role is 'owner (accountable) | updater (responsible) | reviewer | watcher.';
comment on column proj.assignments.valid_from is 'First day of the assignment.';
comment on column proj.assignments.valid_to is 'Day the assignment ends (exclusive); null = open-ended. Ending an assignment keeps it as history.';
comment on column proj.assignments.note is 'Note, e.g. the order that assigned the person.';

create index assignments_project_idx on proj.assignments (project_id);
create index assignments_district_idx on proj.assignments (district_id);
create index assignments_geo_path_gist on proj.assignments using gist (geo_path);
create index assignments_user_idx on proj.assignments (assignee_user_id);
create unique index assignments_source_idx on proj.assignments (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- proj.links: the one typed link table (CORE_FOUNDATION §7, §14.4-§14.6, F6)
-- ---------------------------------------------------------------------------------------------
create table proj.links (
  id                 uuid primary key default gen_random_uuid(),
  project_id         uuid not null references proj.projects (id),
  unit_id            uuid references proj.units (id),
  leg_id             uuid references proj.legs (id),
  district_id        uuid not null references core.districts (id),
  geo_unit_id        uuid references geo.geo_units (id),
  geo_path           extensions.ltree,
  object_type        text not null check (object_type in ('geo_unit', 'institution', 'ifc_cluster', 'chc_centre', 'programme')),
  object_geo_unit_id uuid references geo.geo_units (id),
  institution_id     uuid references inst.institutions (id),
  ifc_cluster_id     uuid references ifc.clusters (id),
  chc_centre_id      uuid references chc.centres (id),
  programme_id       uuid references proj.programmes (id),
  role               text not null check (role ~ '^[a-z][a-z0-9_]{1,39}$'),
  members_covered    integer check (members_covered is null or members_covered between 0 and 100000),
  valid_from         date not null default ((now() at time zone 'Asia/Kolkata')::date),
  valid_to           date,
  note               text check (note is null or length(note) <= 500),
  record_status      text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level        core.trust_level not null default 'reported',
  data_class         core.data_class not null default 'internal',
  source_system      text not null default 'portal',
  source_record_id   text,
  import_batch_id    uuid,
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz,
  constraint links_one_object check (
    (object_type = 'geo_unit') = (object_geo_unit_id is not null)
    and (object_type = 'institution') = (institution_id is not null)
    and (object_type = 'ifc_cluster') = (ifc_cluster_id is not null)
    and (object_type = 'chc_centre') = (chc_centre_id is not null)
    and (object_type = 'programme') = (programme_id is not null)),
  constraint links_members_institution check (members_covered is null or object_type = 'institution'),
  constraint links_period check (valid_to is null or valid_to >= valid_from)
);

comment on table proj.links is 'Typed links of a project, leg or unit (CORE_FOUNDATION §7, ADR-17 F6): geography (location, coverage), institutions (beneficiary, implementing body, fund recipient, the SHG of an individual enterprise), IFC clusters, CHC centres and programmes. Same district only; institution links need a type whose link_roles has proj_<role> (configuration). Unlinking sets valid_to; history is kept.';
comment on column proj.links.project_id is 'The project (fixed).';
comment on column proj.links.unit_id is 'Unit the link is for (null = the project).';
comment on column proj.links.leg_id is 'Leg the link is for (null = the whole project).';
comment on column proj.links.object_type is 'geo_unit | institution | ifc_cluster | chc_centre | programme (exactly the matching object column is set).';
comment on column proj.links.object_geo_unit_id is 'Linked place (LGD mandal, village or SERP cluster) of the same district.';
comment on column proj.links.institution_id is 'Linked institution (inst.institutions) of the same district.';
comment on column proj.links.ifc_cluster_id is 'Linked IFC cluster (ifc.clusters) of the same district.';
comment on column proj.links.chc_centre_id is 'Linked Custom Hiring Centre (chc.centres) of the same district.';
comment on column proj.links.programme_id is 'Linked programme or fund line (proj.programmes).';
comment on column proj.links.role is 'Role of the link per object type: geo_unit location | coverage; institution beneficiary | implementing_body | fund_recipient | enterprise_shg; ifc_cluster located_in | covers | action_plan; chc_centre created_by_project | delivery_point; programme funded_by | counts_towards (proj.tg_link_guard).';
comment on column proj.links.members_covered is 'Institution links: SHG members covered, as a number (no names; CORE_FOUNDATION §14.5).';
comment on column proj.links.valid_from is 'Day the link starts.';
comment on column proj.links.valid_to is 'Day the link ended (exclusive); null = current.';
comment on column proj.links.note is 'Note on the link.';

create index links_project_idx on proj.links (project_id);
create index links_unit_idx on proj.links (unit_id) where unit_id is not null;
create index links_institution_idx on proj.links (institution_id) where institution_id is not null;
create index links_district_idx on proj.links (district_id);
create index links_geo_path_gist on proj.links using gist (geo_path);
create unique index links_current_idx on proj.links (project_id, coalesce(unit_id, '00000000-0000-0000-0000-000000000000'::uuid), object_type,
  coalesce(object_geo_unit_id, institution_id, ifc_cluster_id, chc_centre_id, programme_id), role)
  where deleted_at is null and valid_to is null;
create unique index links_source_idx on proj.links (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Trigger functions
-- ---------------------------------------------------------------------------------------------
create function proj.tg_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prefix text := case tg_table_name when 'projects' then 'PRJ' else 'UNT' end;
  v_width  integer := case tg_table_name when 'projects' then 4 else 6 end;
  v_year   text := to_char((now() at time zone 'Asia/Kolkata')::date, 'YYYY');
  v_lgd    text;
  v_stem   text;
  v_next   integer;
begin
  if tg_op = 'UPDATE' then
    new.code := old.code;
    return new;
  end if;
  if auth.uid() is null and new.code is not null then
    return new; -- an approved import keeps its code
  end if;
  select d.lgd_code into v_lgd from core.districts d where d.id = new.district_id;
  v_stem := v_prefix || '-' || v_lgd || '-' || v_year || '-';
  perform pg_advisory_xact_lock(hashtextextended('proj.code:' || v_stem, 0));
  if tg_table_name = 'projects' then
    select coalesce(max(split_part(p.code, '-', 4)::integer), 0) + 1 into v_next
      from proj.projects p where p.district_id = new.district_id and p.code like v_stem || '%';
  else
    select coalesce(max(split_part(u.code, '-', 4)::integer), 0) + 1 into v_next
      from proj.units u where u.district_id = new.district_id and u.code like v_stem || '%';
  end if;
  new.code := v_stem || lpad(v_next::text, v_width, '0');
  return new;
end;
$$;

comment on function proj.tg_code() is 'BEFORE INSERT/UPDATE on proj.projects and proj.units: generates PRJ-{LGD}-{YYYY}-{NNNN} / UNT-{LGD}-{YYYY}-{NNNNNN} per district and year (IST) under an advisory lock, counting every row ever created (soft-deleted ones too), so a code is never reused; the code is fixed after insert. A system import (no session) may bring its own code.';

-- Children of a project (legs, units, events, milestones, assignments, links): district from the project; geography
-- from the unit (unit-level rows) or the project, except units, which have their own place.
create function proj.tg_inherit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_project record;
  v_unit    record;
  v_unit_id uuid := case when tg_table_name = 'units' then null else (to_jsonb(new) ->> 'unit_id')::uuid end;
  v_leg_id  uuid := case when tg_table_name in ('legs') then null else (to_jsonb(new) ->> 'leg_id')::uuid end;
begin
  if tg_op = 'UPDATE' then
    if new.project_id is distinct from old.project_id then
      raise exception using errcode = '42501', message = 'projects: the project of an entry is fixed';
    end if;
    if tg_table_name <> 'units' and v_unit_id is distinct from (to_jsonb(old) ->> 'unit_id')::uuid then
      raise exception using errcode = '42501', message = 'projects: the unit of an entry is fixed';
    end if;
  end if;
  select p.district_id, p.geo_unit_id, p.deleted_at into v_project from proj.projects p where p.id = new.project_id;
  if not found then
    raise exception using errcode = '23503', message = 'projects: project not found';
  end if;
  new.district_id := v_project.district_id;
  if tg_table_name = 'units' then
    null; -- a unit keeps its own place (checked by proj.tg_unit_guard)
  elsif v_unit_id is not null then
    select u.project_id, u.geo_unit_id into v_unit from proj.units u where u.id = v_unit_id;
    if not found or v_unit.project_id <> new.project_id then
      raise exception using errcode = '23514', message = 'projects: the unit belongs to another project';
    end if;
    new.geo_unit_id := v_unit.geo_unit_id;
  else
    new.geo_unit_id := v_project.geo_unit_id;
  end if;
  if v_leg_id is not null and not exists (select 1 from proj.legs l where l.id = v_leg_id and l.project_id = new.project_id) then
    raise exception using errcode = '23514', message = 'projects: the leg belongs to another project';
  end if;
  return new;
end;
$$;

comment on function proj.tg_inherit() is 'BEFORE INSERT/UPDATE on the children of a project: the project (and unit) of an entry are fixed; district from the project; geography from the unit for unit-level rows, else from the project (units keep their own place); a named leg must belong to the same project.';

create function proj.tg_project_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_sys    boolean := pg_trigger_depth() > 1 or auth.uid() is null;
  v_type   record;
  v_level  text;
  v_first  record;
  v_model  text[] := array['stage_code', 'canonical_status', 'progress_stage_code', 'stage_changed_at', 'last_event_at'];
begin
  if tg_op = 'UPDATE' and (new.project_type_id is distinct from old.project_type_id or new.district_id is distinct from old.district_id) then
    raise exception using errcode = '42501', message = 'projects: the project type and district of a project are fixed';
  end if;
  select t.status, t.district_id, t.template, t.programme_id, t.deleted_at into v_type
    from proj.project_types t where t.id = new.project_type_id;
  if not found or v_type.deleted_at is not null then
    raise exception using errcode = '23503', message = 'projects: unknown project type';
  end if;

  if tg_op = 'UPDATE' and new.geo_unit_id is not distinct from old.geo_unit_id then
    null;
  else
    select g.level into v_level from geo.geo_units g
     where g.id = new.geo_unit_id and g.district_id = new.district_id and g.valid_to is null and g.deleted_at is null;
    if v_level is null or v_level not in ('district', 'mandal', 'village') then
      raise exception using errcode = '22023', message = 'projects: the place must be the district, or a current mandal or village of it';
    end if;
  end if;

  if tg_op = 'INSERT' then
    if v_type.status <> 'published' then
      raise exception using errcode = '22023', message = 'projects: pick a published project type';
    end if;
    if v_type.district_id is not null and v_type.district_id <> new.district_id then
      raise exception using errcode = '22023', message = 'projects: this project type belongs to another district';
    end if;
    select s.code, s.canonical into v_first from proj.stage_list(v_type.template, 'project') s where s.seq = 1;
    new.stage_code := v_first.code;
    new.progress_stage_code := v_first.code;
    new.canonical_status := v_first.canonical;
    new.stage_changed_at := now();
    new.last_event_at := null;
    new.programme_id := coalesce(new.programme_id, v_type.programme_id);
    if not v_sys and new.trust_level is distinct from 'reported'::core.trust_level then
      raise exception using errcode = '42501', message = 'projects: a new project starts as reported';
    end if;
  else
    if not v_sys and exists (select 1 from unnest(v_model) c where to_jsonb(new) -> c is distinct from to_jsonb(old) -> c) then
      raise exception using errcode = '42501', message = 'projects: the stage changes only through an accepted event';
    end if;
    if not v_sys and new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'projects: the trust level is not changed here';
    end if;
    if new.geo_unit_id is distinct from old.geo_unit_id and exists (
         select 1 from proj.units u join geo.geo_units g on g.id = new.geo_unit_id
          where u.project_id = new.id and u.deleted_at is null and not (u.geo_path operator(extensions.<@) g.path)) then
      raise exception using errcode = '23514', message = 'projects: a unit of the project lies outside the new place';
    end if;
  end if;

  if new.programme_id is not null and not exists (select 1 from proj.programmes p where p.id = new.programme_id and p.deleted_at is null) then
    raise exception using errcode = '23503', message = 'projects: unknown programme';
  end if;
  if v_uid is not null and new.sanctioned_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'projects: the sanction date cannot be in the future';
  end if;
  if tg_op = 'INSERT' or new.details is distinct from old.details then
    perform proj.check_details(v_type.template -> 'project_fields', new.details);
  end if;
  return new;
end;
$$;

comment on function proj.tg_project_guard() is 'BEFORE INSERT/UPDATE on proj.projects: a published type of the state or this district, fixed with the district; the place is the district or a current mandal / village of it; the first project stage is set on insert; the read model (stage, canonical status, progress, dates) changes only from accepted events (pg_trigger_depth() > 1); users insert reported rows; sanction date not in the future; district fields checked against the template; a move may not leave a unit outside the project''s place.';

create function proj.tg_unit_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sys     boolean := pg_trigger_depth() > 1 or auth.uid() is null;
  v_project record;
  v_unit    jsonb;
  v_kinds   text[];
  v_first   record;
  v_level   text;
  v_model   text[] := array['stage_code', 'canonical_status', 'progress_stage_code', 'stage_changed_at', 'last_event_at'];
begin
  select p.id, p.district_id, p.geo_path, p.deleted_at, t.template into v_project
    from proj.projects p join proj.project_types t on t.id = p.project_type_id where p.id = new.project_id;
  if v_project.id is null then
    raise exception using errcode = '23503', message = 'units: project not found';
  end if;
  v_unit := coalesce(v_project.template -> 'unit', '{}'::jsonb);
  v_kinds := coalesce((select array_agg(k) from jsonb_array_elements_text(v_unit -> 'kinds') k),
                      array['site', 'facility', 'asset', 'household', 'group_unit']);

  if tg_op = 'UPDATE' and (new.unit_kind is distinct from old.unit_kind) then
    raise exception using errcode = '42501', message = 'units: the kind of a unit is fixed';
  end if;
  if tg_op = 'INSERT' and v_project.deleted_at is not null then
    raise exception using errcode = '23503', message = 'units: project not found';
  end if;
  if not (new.unit_kind = any (v_kinds)) then
    raise exception using errcode = '22023', message = 'units: this kind of unit is not part of the project type';
  end if;
  if coalesce(v_unit ->> 'label', 'optional') = 'none' then
    new.label := null;
  elsif v_unit ->> 'label' = 'required' and nullif(btrim(coalesce(new.label, '')), '') is null then
    raise exception using errcode = '22023', message = 'units: a label is required for this project type';
  end if;
  if new.sector_code is not null and jsonb_typeof(v_unit -> 'sectors') = 'array'
     and not exists (select 1 from jsonb_array_elements(v_unit -> 'sectors') s where s ->> 'code' = new.sector_code) then
    raise exception using errcode = '22023', message = 'units: unknown sector for this project type';
  end if;
  if new.sector_code is null and coalesce((v_unit ->> 'sector_required')::boolean, false) then
    raise exception using errcode = '22023', message = 'units: the sector is required for this project type';
  end if;
  if new.credit_programme_id is not null and (tg_op = 'INSERT' or new.credit_programme_id is distinct from old.credit_programme_id)
     and not exists (select 1 from proj.programmes p where p.id = new.credit_programme_id and p.deleted_at is null) then
    raise exception using errcode = '23503', message = 'units: unknown credit fund line';
  end if;

  if tg_op = 'INSERT' or new.geo_unit_id is distinct from old.geo_unit_id then
    select g.level into v_level from geo.geo_units g
     where g.id = new.geo_unit_id and g.district_id = new.district_id and g.valid_to is null and g.deleted_at is null;
    if v_level is null or v_level not in ('mandal', 'village') then
      raise exception using errcode = '22023', message = 'units: the place must be a current mandal or village of the district';
    end if;
    if not (new.geo_path operator(extensions.<@) v_project.geo_path) then
      raise exception using errcode = '23514', message = 'units: the place must lie inside the project''s place';
    end if;
  end if;

  if tg_op = 'INSERT' then
    if new.leg_id is null then
      select l.id into new.leg_id from proj.legs l where l.project_id = new.project_id and l.is_lead and l.deleted_at is null;
    end if;
    select s.code, s.canonical into v_first from proj.stage_list(v_project.template, 'unit') s where s.seq = 1;
    new.stage_code := v_first.code;
    new.progress_stage_code := v_first.code;
    new.canonical_status := v_first.canonical;
    new.stage_changed_at := now();
    new.last_event_at := null;
    new.start_date := coalesce(new.start_date, (now() at time zone 'Asia/Kolkata')::date);
    if not v_sys and new.trust_level is distinct from 'reported'::core.trust_level then
      raise exception using errcode = '42501', message = 'units: a new unit starts as reported';
    end if;
  else
    if not v_sys and exists (select 1 from unnest(v_model) c where to_jsonb(new) -> c is distinct from to_jsonb(old) -> c) then
      raise exception using errcode = '42501', message = 'units: the stage changes only through an accepted event';
    end if;
    if not v_sys and new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'units: the trust level is not changed here';
    end if;
  end if;
  return new;
end;
$$;

comment on function proj.tg_unit_guard() is 'BEFORE INSERT/UPDATE on proj.units: the kind is allowed by the template (fixed after insert); label rule (none for individual enterprises), sector from the template, credit fund line live; the place is a current mandal or village inside the project''s place; the first unit stage and the lead leg are set on insert; the read model changes only from accepted events (pg_trigger_depth() > 1); users insert reported rows.';

-- Legs and project milestones from the template when a project is created; unit milestones when a unit is added.
create function proj.tg_init_from_template()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_template jsonb;
  v_item     jsonb;
  v_ord      integer;
  v_leg      uuid;
begin
  if tg_table_name = 'projects' then
    select t.template into v_template from proj.project_types t where t.id = new.project_type_id;
    for v_item, v_ord in select e.value, e.ordinality from jsonb_array_elements(v_template -> 'legs') with ordinality e loop
      insert into proj.legs (project_id, district_id, seq, key, name_en, name_te, category_code, is_lead, status)
      values (new.id, new.district_id, v_ord, v_item ->> 'key', v_item ->> 'name_en', v_item ->> 'name_te', v_item ->> 'category_code',
              coalesce((v_item ->> 'lead')::boolean, false), case when v_ord = 1 then 'active' else 'planned' end);
    end loop;
    for v_item, v_ord in select e.value, e.ordinality from jsonb_array_elements(coalesce(v_template -> 'milestones', '[]'::jsonb)) with ordinality e
                          where e.value ->> 'applies_to' = 'project' loop
      select l.id into v_leg from proj.legs l where l.project_id = new.id and l.key = v_item ->> 'leg';
      insert into proj.milestones (project_id, leg_id, district_id, code, name_en, name_te, stage_code, seq, planned_on)
      values (new.id, v_leg, new.district_id, v_item ->> 'code', v_item ->> 'name_en', v_item ->> 'name_te', v_item ->> 'stage', v_ord,
              case when jsonb_typeof(v_item -> 'sla_days') = 'number' then new.start_date + (v_item ->> 'sla_days')::integer end);
      v_leg := null;
    end loop;
  else
    select t.template into v_template from proj.projects p join proj.project_types t on t.id = p.project_type_id where p.id = new.project_id;
    for v_item, v_ord in select e.value, e.ordinality from jsonb_array_elements(coalesce(v_template -> 'milestones', '[]'::jsonb)) with ordinality e
                          where e.value ->> 'applies_to' = 'unit' loop
      insert into proj.milestones (project_id, unit_id, leg_id, district_id, code, name_en, name_te, stage_code, seq, planned_on)
      values (new.project_id, new.id, new.leg_id, new.district_id, v_item ->> 'code', v_item ->> 'name_en', v_item ->> 'name_te',
              v_item ->> 'stage', v_ord,
              case when jsonb_typeof(v_item -> 'sla_days') = 'number' then new.start_date + (v_item ->> 'sla_days')::integer end);
    end loop;
  end if;
  return null;
end;
$$;

comment on function proj.tg_init_from_template() is 'AFTER INSERT on proj.projects (legs, first one active, and project milestones) and proj.units (unit milestones) from the pinned template; planned date = start date + sla_days (null without an SLA).';

create function proj.tg_cascade()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.geo_unit_id is distinct from old.geo_unit_id then
    if tg_table_name = 'projects' then
      update proj.legs set geo_unit_id = new.geo_unit_id where project_id = new.id;
      update proj.events set geo_unit_id = new.geo_unit_id where project_id = new.id and unit_id is null;
      update proj.milestones set geo_unit_id = new.geo_unit_id where project_id = new.id and unit_id is null;
      update proj.assignments set geo_unit_id = new.geo_unit_id where project_id = new.id and unit_id is null;
      update proj.links set geo_unit_id = new.geo_unit_id where project_id = new.id and unit_id is null;
    else
      update proj.events set geo_unit_id = new.geo_unit_id where unit_id = new.id;
      update proj.milestones set geo_unit_id = new.geo_unit_id where unit_id = new.id;
      update proj.assignments set geo_unit_id = new.geo_unit_id where unit_id = new.id;
      update proj.links set geo_unit_id = new.geo_unit_id where unit_id = new.id;
    end if;
  end if;
  return null;
end;
$$;

comment on function proj.tg_cascade() is 'AFTER UPDATE on proj.projects / proj.units: when the place changes, the rows of that project (project level) or unit follow, so RLS stays with their subject.';

-- Transition rule for a status change (CORE_FOUNDATION §3, §14.7.2 "in sequence, no skipping").
create function proj.check_transition(p_template jsonb, p_level text, p_current text, p_progress text, p_to text, p_reason text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_to   record;
  v_cur  record;
  v_prog integer := proj.stage_seq(p_template, p_level, p_progress);
  v_next text;
begin
  select * into v_to from proj.stage_list(p_template, p_level) s where s.code = p_to;
  if not found then
    raise exception using errcode = '22023', message = 'events: unknown stage for this project type';
  end if;
  if p_to = p_current then
    raise exception using errcode = '22023', message = 'events: already at this stage';
  end if;
  if v_to.is_exception then
    if p_reason is null then
      raise exception using errcode = '22023', message = 'events: a reason is required for this stage';
    end if;
    return;
  end if;
  select * into v_cur from proj.stage_list(p_template, p_level) s where s.code = p_current;
  if v_to.seq = v_prog + 1 then
    return; -- the next stage (also from on hold)
  elsif v_to.seq = v_prog and v_cur.is_exception then
    return; -- resume where it stopped
  elsif v_to.seq < v_prog then
    if p_reason is null then
      raise exception using errcode = '22023', message = 'events: moving back to an earlier stage needs a reason';
    end if;
    return;
  end if;
  select s.code into v_next from proj.stage_list(p_template, p_level) s where s.seq = v_prog + 1;
  raise exception using errcode = '22023',
    message = format('events: stages are recorded in order; the next stage is %s', coalesce(v_next, 'none (last stage reached)'));
end;
$$;

comment on function proj.check_transition(jsonb, text, text, text, text, text) is 'Raises 22023 unless a status change is allowed: forward only to the next non-exception stage (no skipping); back to an earlier stage or onto an exception stage (on hold, cancelled) only with a reason; from an exception stage resume at the last stage or move to the next.';

create function proj.tg_event_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_template jsonb;
  v_level    text;
  v_current  text;
  v_progress text;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_on       date;
  v_to_seq   integer;
  v_prog_seq integer;
  v_reason   record;
  v_review   text[] := array['review_state', 'reviewed_by', 'reviewed_at', 'review_note', 'trust_level', 'updated_at', 'updated_by', 'row_version'];
  v_geo      text[] := array['geo_unit_id', 'geo_path', 'district_id', 'updated_at', 'updated_by', 'row_version'];
begin
  select t.template into v_template from proj.projects p join proj.project_types t on t.id = p.project_type_id where p.id = new.project_id;
  if new.unit_id is not null then
    v_level := 'unit';
    select u.stage_code, u.progress_stage_code into v_current, v_progress from proj.units u where u.id = new.unit_id;
  else
    v_level := 'project';
    select p.stage_code, p.progress_stage_code into v_current, v_progress from proj.projects p where p.id = new.project_id;
  end if;

  if tg_op = 'UPDATE' then
    if pg_trigger_depth() > 1 then
      if (to_jsonb(new) - v_geo) is distinct from (to_jsonb(old) - v_geo) then
        raise exception using errcode = '42501', message = 'events: an event is never changed';
      end if;
      return new;
    end if;
    if (to_jsonb(new) - v_review) is distinct from (to_jsonb(old) - v_review) then
      raise exception using errcode = '42501', message = 'events: an event is never changed; record a new one';
    end if;
    if new.review_state is not distinct from old.review_state then
      if new.review_note is distinct from old.review_note or new.reviewed_by is distinct from old.reviewed_by
         or new.reviewed_at is distinct from old.reviewed_at or new.trust_level is distinct from old.trust_level then
        raise exception using errcode = '42501', message = 'events: an event is never changed; record a new one';
      end if;
      return new;
    end if;
    if old.review_state <> 'pending' or new.review_state not in ('accepted', 'returned') then
      raise exception using errcode = '22023', message = 'events: only a pending update can be accepted or returned';
    end if;
    if v_uid is not null then
      if not authz.can('proj.event.review', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'events: reviewing needs proj.event.review';
      end if;
      if old.created_by is not distinct from v_uid then
        raise exception using errcode = '42501', message = 'events: you cannot review your own update';
      end if;
    end if;
    if new.review_state = 'returned' and nullif(btrim(coalesce(new.review_note, '')), '') is null then
      raise exception using errcode = '22023', message = 'events: say why the update is returned';
    end if;
    if new.review_state = 'accepted' and new.kind = 'status_change' then
      if v_current is distinct from old.from_stage then
        raise exception using errcode = '22023', message = 'events: the stage has changed since this update was recorded; return it';
      end if;
      perform proj.check_transition(v_template, v_level, v_current, v_progress, new.to_stage, new.reason_code);
    end if;
    if new.review_state = 'accepted' and new.kind = 'handover'
       and exists (select 1 from proj.legs l where l.id = new.leg_id and l.status in ('handed_over', 'closed')) then
      raise exception using errcode = '22023', message = 'events: this leg has already been handed over';
    end if;
    new.reviewed_by := v_uid;
    new.reviewed_at := now();
    new.trust_level := case when new.review_state = 'accepted' then 'verified'::core.trust_level else 'reported'::core.trust_level end;
    return new;
  end if;

  -- INSERT
  if v_uid is not null then
    if not authz.can('proj.event.create', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'events: recording needs proj.event.create';
    end if;
    if new.kind not in ('status_change', 'progress_update', 'issue', 'handover') then
      raise exception using errcode = '22023', message = 'events: this kind of event is not recorded from the portal yet';
    end if;
    if (new.occurred_at at time zone 'Asia/Kolkata')::date > v_today then
      raise exception using errcode = '22023', message = 'events: the date cannot be in the future';
    end if;
    new.recorded_at := now();
    new.actor_type := 'user';
    new.trust_level := 'reported';
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.review_note := null;
    new.from_stage := null;
    new.from_canonical := null;
    new.to_canonical := null;
  end if;
  if exists (select 1 from jsonb_each(new.quantities) q where jsonb_typeof(q.value) <> 'number' or q.key !~ '^[a-z][a-z0-9_]{0,39}$') then
    raise exception using errcode = '22023', message = 'events: quantities are numbers with short keys';
  end if;
  if new.reason_code is not null then
    select r.note_required, r.deleted_at into v_reason from proj.delay_reasons r where r.code = new.reason_code;
    if v_reason.deleted_at is not null then
      raise exception using errcode = '23503', message = 'events: unknown reason';
    end if;
    if v_reason.note_required and nullif(btrim(coalesce(new.note, '')), '') is null then
      raise exception using errcode = '22023', message = 'events: this reason needs a note';
    end if;
  end if;

  if new.kind = 'status_change' then
    perform proj.check_transition(v_template, v_level, v_current, v_progress, new.to_stage, new.reason_code);
    new.from_stage := v_current;
    select s.canonical into new.from_canonical from proj.stage_list(v_template, v_level) s where s.code = v_current;
    select s.canonical into new.to_canonical from proj.stage_list(v_template, v_level) s where s.code = new.to_stage;
    -- A forward move that reaches a milestone after its planned date needs a delay reason.
    v_to_seq := proj.stage_seq(v_template, v_level, new.to_stage);
    v_prog_seq := proj.stage_seq(v_template, v_level, v_progress);
    v_on := (new.occurred_at at time zone 'Asia/Kolkata')::date;
    if v_to_seq is not null and v_to_seq > v_prog_seq and new.reason_code is null and exists (
         select 1 from proj.milestones m
          where m.project_id = new.project_id and m.unit_id is not distinct from new.unit_id and m.deleted_at is null
            and m.actual_on is null and m.planned_on is not null and m.planned_on < v_on
            and proj.stage_seq(v_template, v_level, m.stage_code) <= v_to_seq) then
      raise exception using errcode = '22023', message = 'events: a milestone is reached after its planned date; give the delay reason';
    end if;
  elsif new.to_stage is not null or new.from_stage is not null then
    raise exception using errcode = '22023', message = 'events: only a status change names a stage';
  end if;
  if new.kind = 'handover' then
    if new.unit_id is not null then
      raise exception using errcode = '22023', message = 'events: a handover is between legs of the project';
    end if;
    if not exists (select 1 from proj.legs l where l.id = new.to_leg_id and l.project_id = new.project_id and l.deleted_at is null) then
      raise exception using errcode = '23514', message = 'projects: the leg belongs to another project';
    end if;
    if exists (select 1 from proj.legs l where l.id = new.leg_id and l.status in ('handed_over', 'closed')) then
      raise exception using errcode = '22023', message = 'events: this leg has already been handed over';
    end if;
  end if;
  if new.kind = 'issue' and nullif(btrim(coalesce(new.note, '')), '') is null then
    raise exception using errcode = '22023', message = 'events: describe the issue';
  end if;
  if new.kind = 'progress_update' and nullif(btrim(coalesce(new.note, '')), '') is null and new.quantities = '{}'::jsonb then
    raise exception using errcode = '22023', message = 'events: a progress update needs a note or a figure';
  end if;
  if v_uid is not null then
    new.review_state := case when new.kind = 'handover' then 'pending'
                             when authz.can('proj.event.review', new.district_id, new.geo_path) then 'auto_accepted'
                             else 'pending' end;
  end if;
  return new;
end;
$$;

comment on function proj.tg_event_guard() is 'BEFORE INSERT/UPDATE on proj.events (append-only). Insert: proj.event.create over the subject''s place; portal kinds status_change | progress_update | issue | handover; date not in the future; numeric quantities; a reason needing a note has one; a status change follows proj.check_transition and gives a delay reason when it reaches a milestone late; from/to canonical set from the template; review state by permission (auto_accepted with proj.event.review, else pending; handovers always pending). Update: nothing changes except pending -> accepted / returned by a holder of proj.event.review who is not the author (a return needs a note; acceptance re-checks the move against the current stage); internal geography cascades only.';

create function proj.tg_event_apply()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_template jsonb;
  v_level    text := case when new.unit_id is null then 'project' else 'unit' end;
  v_exc      boolean;
  v_to_seq   integer;
  v_on       date := (new.occurred_at at time zone 'Asia/Kolkata')::date;
begin
  if not ((tg_op = 'INSERT' and new.review_state in ('auto_accepted', 'accepted'))
          or (tg_op = 'UPDATE' and old.review_state = 'pending' and new.review_state = 'accepted')) then
    return null;
  end if;
  select t.template into v_template from proj.projects p join proj.project_types t on t.id = p.project_type_id where p.id = new.project_id;

  if new.kind = 'status_change' then
    select s.is_exception, s.seq into v_exc, v_to_seq from proj.stage_list(v_template, v_level) s where s.code = new.to_stage;
    if new.unit_id is not null then
      update proj.units
         set stage_code = new.to_stage, canonical_status = new.to_canonical, stage_changed_at = new.occurred_at,
             progress_stage_code = case when v_exc then progress_stage_code else new.to_stage end,
             last_event_at = greatest(coalesce(last_event_at, new.occurred_at), new.occurred_at)
       where id = new.unit_id;
    else
      update proj.projects
         set stage_code = new.to_stage, canonical_status = new.to_canonical, stage_changed_at = new.occurred_at,
             progress_stage_code = case when v_exc then progress_stage_code else new.to_stage end,
             last_event_at = greatest(coalesce(last_event_at, new.occurred_at), new.occurred_at)
       where id = new.project_id;
    end if;
    if not v_exc then
      update proj.milestones m
         set actual_on = v_on, reached_event_id = new.id,
             delay_reason_code = case when m.planned_on is not null and m.planned_on < v_on then coalesce(m.delay_reason_code, new.reason_code)
                                      else m.delay_reason_code end,
             delay_note = case when m.planned_on is not null and m.planned_on < v_on then coalesce(m.delay_note, new.note) else m.delay_note end
       where m.project_id = new.project_id and m.unit_id is not distinct from new.unit_id and m.deleted_at is null
         and m.actual_on is null and proj.stage_seq(v_template, v_level, m.stage_code) <= v_to_seq;
      -- A backward correction un-reaches the milestones after the stage (history stays in the events).
      update proj.milestones m
         set actual_on = null, reached_event_id = null
       where m.project_id = new.project_id and m.unit_id is not distinct from new.unit_id and m.deleted_at is null
         and m.actual_on is not null and proj.stage_seq(v_template, v_level, m.stage_code) > v_to_seq;
    end if;
  else
    if new.unit_id is not null then
      update proj.units set last_event_at = greatest(coalesce(last_event_at, new.occurred_at), new.occurred_at) where id = new.unit_id;
    else
      update proj.projects set last_event_at = greatest(coalesce(last_event_at, new.occurred_at), new.occurred_at) where id = new.project_id;
    end if;
    if new.kind = 'handover' then
      update proj.legs set status = 'handed_over' where id = new.leg_id;
      update proj.legs set status = 'active' where id = new.to_leg_id and status = 'planned';
    end if;
  end if;
  return null;
end;
$$;

comment on function proj.tg_event_apply() is 'AFTER INSERT/UPDATE on proj.events: applies an accepted (or auto-accepted) event. Status change: the subject''s stage, canonical status, progress stage and dates; milestones up to the stage reached get the event''s date (and its reason when late); a backward correction clears the later milestones. Handover: the leg handing over becomes handed_over, the next one active. Security definer: the read model is written by the spine, never by users.';

create function proj.tg_legs_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sys  boolean := pg_trigger_depth() > 1 or auth.uid() is null;
  v_free text[] := array['name_en', 'name_te', 'updated_at', 'updated_by', 'row_version', 'geo_unit_id', 'geo_path', 'district_id'];
begin
  if v_sys then
    return new;
  end if;
  if tg_op = 'INSERT' then
    raise exception using errcode = '42501', message = 'legs: legs come from the project type';
  end if;
  if (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then
    raise exception using errcode = '42501', message = 'legs: only the name of a leg can be changed; its status moves by handover';
  end if;
  return new;
end;
$$;

comment on function proj.tg_legs_guard() is 'BEFORE INSERT/UPDATE on proj.legs: legs are created from the template (by the spine) and their status moves by handover events; a user can rename a leg only.';

create function proj.tg_milestone_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sys    boolean := pg_trigger_depth() > 1 or auth.uid() is null;
  v_free   text[] := array['delay_reason_code', 'delay_note', 'updated_at', 'updated_by', 'row_version'];
  v_today  date := (now() at time zone 'Asia/Kolkata')::date;
  v_reason record;
begin
  if v_sys then
    return new;
  end if;
  if tg_op = 'INSERT' then
    raise exception using errcode = '42501', message = 'milestones: milestones come from the project type';
  end if;
  if (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then
    raise exception using errcode = '42501', message = 'milestones: only the delay reason and note of a milestone can be changed';
  end if;
  if new.delay_reason_code is not null then
    if not ((new.actual_on is not null and new.planned_on is not null and new.actual_on > new.planned_on)
            or (new.actual_on is null and new.planned_on is not null and new.planned_on < v_today)) then
      raise exception using errcode = '22023', message = 'milestones: a delay reason is given only for a late milestone';
    end if;
    select r.note_required, r.deleted_at into v_reason from proj.delay_reasons r where r.code = new.delay_reason_code;
    if v_reason.deleted_at is not null then
      raise exception using errcode = '23503', message = 'milestones: unknown reason';
    end if;
    if v_reason.note_required and nullif(btrim(coalesce(new.delay_note, '')), '') is null then
      raise exception using errcode = '22023', message = 'milestones: this reason needs a note';
    end if;
  end if;
  return new;
end;
$$;

comment on function proj.tg_milestone_guard() is 'BEFORE INSERT/UPDATE on proj.milestones: milestones are generated from the template and reached by events (the spine); a user changes only the delay reason and note, only on a late (or overdue) milestone, with a note when the reason needs one.';

create function proj.tg_assignment_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if tg_op = 'UPDATE' and (new.assignee_user_id is distinct from old.assignee_user_id or new.leg_id is distinct from old.leg_id) then
    raise exception using errcode = '42501', message = 'assignments: the person and subject of an assignment are fixed; end it and add a new one';
  end if;
  if tg_op = 'INSERT' and not exists (
       select 1 from iam.user_assignments a
        where a.user_id = new.assignee_user_id and a.deleted_at is null
          and (a.district_id = new.district_id or a.district_id is null)
          and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)) then
    raise exception using errcode = '23514', message = 'assignments: the person has no current role in this district';
  end if;
  if new.role = 'owner' and new.deleted_at is null and exists (
       select 1 from proj.assignments x
        where x.id <> new.id and x.project_id = new.project_id and x.deleted_at is null and x.role = 'owner'
          and x.leg_id is not distinct from new.leg_id and x.unit_id is not distinct from new.unit_id
          and x.valid_from < coalesce(new.valid_to, 'infinity'::date) and new.valid_from < coalesce(x.valid_to, 'infinity'::date)) then
    raise exception using errcode = '23514', message = 'assignments: this already has an owner for these dates; end that assignment first';
  end if;
  return new;
end;
$$;

comment on function proj.tg_assignment_guard() is 'BEFORE INSERT/UPDATE on proj.assignments: the assignee must hold a current role in the district; person and subject are fixed after insert; at most one owner per project / leg / unit for any day.';

create function proj.tg_link_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_obj   record;
  v_fixed text[] := array['object_type', 'object_geo_unit_id', 'institution_id', 'ifc_cluster_id', 'chc_centre_id', 'programme_id', 'role', 'leg_id'];
begin
  if tg_op = 'UPDATE' then
    if exists (select 1 from unnest(v_fixed) c where to_jsonb(new) -> c is distinct from to_jsonb(old) -> c) then
      raise exception using errcode = '42501', message = 'links: a link is ended and added again, not changed';
    end if;
    return new;
  end if;

  if not ((new.object_type = 'geo_unit' and new.role in ('location', 'coverage'))
       or (new.object_type = 'institution' and new.role in ('beneficiary', 'implementing_body', 'fund_recipient', 'enterprise_shg'))
       or (new.object_type = 'ifc_cluster' and new.role in ('located_in', 'covers', 'action_plan'))
       or (new.object_type = 'chc_centre' and new.role in ('created_by_project', 'delivery_point'))
       or (new.object_type = 'programme' and new.role in ('funded_by', 'counts_towards'))) then
    raise exception using errcode = '22023', message = 'links: this role does not exist for this kind of link';
  end if;

  if new.object_type = 'geo_unit' then
    select g.district_id, g.path as geo_path, g.level into v_obj from geo.geo_units g
     where g.id = new.object_geo_unit_id and g.valid_to is null and g.deleted_at is null;
    if not found or v_obj.district_id is distinct from new.district_id or v_obj.level = 'district'
       or (v_uid is not null and not authz.can_reach('geo.unit.read', v_obj.district_id, v_obj.geo_path)) then
      raise exception using errcode = '23514', message = 'links: not a current place of this district that you can see';
    end if;
  elsif new.object_type = 'institution' then
    select i.district_id, i.geo_path, i.status, i.record_status, i.deleted_at, t.link_roles into v_obj
      from inst.institutions i join inst.institution_types t on t.code = i.type_code where i.id = new.institution_id;
    if not found or v_obj.deleted_at is not null or v_obj.record_status = 'deleted' or v_obj.district_id is distinct from new.district_id
       or (v_uid is not null and not authz.can_reach('inst.institution.read', v_obj.district_id, v_obj.geo_path)) then
      raise exception using errcode = '23514', message = 'institution link: not a live institution of this district that you can read';
    end if;
    if not (('proj_' || new.role) = any (v_obj.link_roles)) then
      raise exception using errcode = '23514', message = format('institution link: this institution type cannot be linked as %s', new.role);
    end if;
    if v_obj.status not in ('active', 'dormant') then
      raise exception using errcode = '23514', message = 'institution link: a dissolved or merged institution cannot be linked';
    end if;
  elsif new.object_type = 'ifc_cluster' then
    select c.district_id, c.geo_path, c.deleted_at into v_obj from ifc.clusters c where c.id = new.ifc_cluster_id;
    if not found or v_obj.deleted_at is not null or v_obj.district_id is distinct from new.district_id
       or (v_uid is not null and not authz.can('ifc.cluster.read', v_obj.district_id, v_obj.geo_path)) then
      raise exception using errcode = '23514', message = 'links: not a cluster of this district that you can see';
    end if;
  elsif new.object_type = 'chc_centre' then
    select c.district_id, c.geo_path, c.deleted_at into v_obj from chc.centres c where c.id = new.chc_centre_id;
    if not found or v_obj.deleted_at is not null or v_obj.district_id is distinct from new.district_id
       or (v_uid is not null and not authz.can('chc.centre.read', v_obj.district_id, v_obj.geo_path)) then
      raise exception using errcode = '23514', message = 'links: not a centre of this district that you can see';
    end if;
  else
    if not exists (select 1 from proj.programmes p where p.id = new.programme_id and p.deleted_at is null) then
      raise exception using errcode = '23503', message = 'links: unknown programme';
    end if;
  end if;

  if new.role = 'enterprise_shg' then
    if new.unit_id is null or not exists (select 1 from proj.units u where u.id = new.unit_id and u.unit_kind = 'individual_enterprise') then
      raise exception using errcode = '22023', message = 'links: the SHG of an enterprise is linked to an individual-enterprise unit';
    end if;
    if exists (select 1 from proj.links l where l.unit_id = new.unit_id and l.role = 'enterprise_shg' and l.deleted_at is null
                  and (l.valid_to is null or l.valid_to > v_today)) then
      raise exception using errcode = '23514', message = 'links: this enterprise already has its SHG; end that link first';
    end if;
  end if;
  return new;
end;
$$;

comment on function proj.tg_link_guard() is 'BEFORE INSERT/UPDATE on proj.links: the role exists for the object type; the object is live, of the same district and readable by the signed-in user; an institution''s type must have link role proj_<role> (inst.institution_types.link_roles, configuration); enterprise_shg only on an individual-enterprise unit and at most one current; after insert only the end date, note and members covered change.';

-- ---------------------------------------------------------------------------------------------
-- Triggers (BEFORE triggers run in name order: inherit, code, geography, guard, housekeeping; audit last).
-- ---------------------------------------------------------------------------------------------
create trigger canonical_statuses_20_housekeeping before insert or update on proj.canonical_statuses for each row execute function core.tg_row_housekeeping();
create trigger canonical_statuses_90_audit after insert or update or delete on proj.canonical_statuses for each row execute function audit.tg_row_change('code', '', '');
create trigger delay_reasons_20_housekeeping before insert or update on proj.delay_reasons for each row execute function core.tg_row_housekeeping();
create trigger delay_reasons_90_audit after insert or update or delete on proj.delay_reasons for each row execute function audit.tg_row_change('code', '', '');
create trigger project_types_10_guard before insert or update on proj.project_types for each row execute function proj.tg_project_type_guard();
create trigger project_types_20_housekeeping before insert or update on proj.project_types for each row execute function core.tg_row_housekeeping();
create trigger project_types_90_audit after insert or update or delete on proj.project_types for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger projects_02_code before insert or update on proj.projects for each row execute function proj.tg_code();
create trigger projects_05_geo_path before insert or update on proj.projects for each row execute function geo.tg_set_geo_path();
create trigger projects_10_guard before insert or update on proj.projects for each row execute function proj.tg_project_guard();
create trigger projects_20_housekeeping before insert or update on proj.projects for each row execute function core.tg_row_housekeeping();
create trigger projects_70_init after insert on proj.projects for each row execute function proj.tg_init_from_template();
create trigger projects_80_cascade after update on proj.projects for each row execute function proj.tg_cascade();
create trigger projects_90_audit after insert or update or delete on proj.projects for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger legs_01_inherit before insert or update on proj.legs for each row execute function proj.tg_inherit();
create trigger legs_05_geo_path before insert or update on proj.legs for each row execute function geo.tg_set_geo_path();
create trigger legs_10_guard before insert or update on proj.legs for each row execute function proj.tg_legs_guard();
create trigger legs_20_housekeeping before insert or update on proj.legs for each row execute function core.tg_row_housekeeping();
create trigger legs_90_audit after insert or update or delete on proj.legs for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger units_01_inherit before insert or update on proj.units for each row execute function proj.tg_inherit();
create trigger units_02_code before insert or update on proj.units for each row execute function proj.tg_code();
create trigger units_05_geo_path before insert or update on proj.units for each row execute function geo.tg_set_geo_path();
create trigger units_10_guard before insert or update on proj.units for each row execute function proj.tg_unit_guard();
create trigger units_20_housekeeping before insert or update on proj.units for each row execute function core.tg_row_housekeeping();
create trigger units_70_init after insert on proj.units for each row execute function proj.tg_init_from_template();
create trigger units_80_cascade after update on proj.units for each row execute function proj.tg_cascade();
create trigger units_90_audit after insert or update or delete on proj.units for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger events_01_inherit before insert or update on proj.events for each row execute function proj.tg_inherit();
create trigger events_05_geo_path before insert or update on proj.events for each row execute function geo.tg_set_geo_path();
create trigger events_10_guard before insert or update on proj.events for each row execute function proj.tg_event_guard();
create trigger events_20_housekeeping before insert or update on proj.events for each row execute function core.tg_row_housekeeping();
create trigger events_70_apply after insert or update on proj.events for each row execute function proj.tg_event_apply();
create trigger events_90_audit after insert or update or delete on proj.events for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger milestones_01_inherit before insert or update on proj.milestones for each row execute function proj.tg_inherit();
create trigger milestones_05_geo_path before insert or update on proj.milestones for each row execute function geo.tg_set_geo_path();
create trigger milestones_10_guard before insert or update on proj.milestones for each row execute function proj.tg_milestone_guard();
create trigger milestones_20_housekeeping before insert or update on proj.milestones for each row execute function core.tg_row_housekeeping();
create trigger milestones_90_audit after insert or update or delete on proj.milestones for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger assignments_01_inherit before insert or update on proj.assignments for each row execute function proj.tg_inherit();
create trigger assignments_05_geo_path before insert or update on proj.assignments for each row execute function geo.tg_set_geo_path();
create trigger assignments_10_guard before insert or update on proj.assignments for each row execute function proj.tg_assignment_guard();
create trigger assignments_20_housekeeping before insert or update on proj.assignments for each row execute function core.tg_row_housekeeping();
create trigger assignments_90_audit after insert or update or delete on proj.assignments for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger links_01_inherit before insert or update on proj.links for each row execute function proj.tg_inherit();
create trigger links_05_geo_path before insert or update on proj.links for each row execute function geo.tg_set_geo_path();
create trigger links_10_guard before insert or update on proj.links for each row execute function proj.tg_link_guard();
create trigger links_20_housekeeping before insert or update on proj.links for each row execute function core.tg_row_housekeeping();
create trigger links_90_audit after insert or update or delete on proj.links for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. No delete policies (soft delete; events are never deleted).
-- ---------------------------------------------------------------------------------------------
alter table proj.canonical_statuses enable row level security;
alter table proj.delay_reasons enable row level security;
alter table proj.project_types enable row level security;
alter table proj.projects enable row level security;
alter table proj.legs enable row level security;
alter table proj.units enable row level security;
alter table proj.events enable row level security;
alter table proj.milestones enable row level security;
alter table proj.assignments enable row level security;
alter table proj.links enable row level security;

create policy canonical_statuses_select on proj.canonical_statuses for select to authenticated using (authz.is_member());
create policy canonical_statuses_insert on proj.canonical_statuses for insert to authenticated with check (authz.has_full_control());
create policy canonical_statuses_update on proj.canonical_statuses for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy delay_reasons_select on proj.delay_reasons for select to authenticated using (authz.is_member());
create policy delay_reasons_insert on proj.delay_reasons for insert to authenticated with check (authz.has_full_control());
create policy delay_reasons_update on proj.delay_reasons for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy project_types_select on proj.project_types for select to authenticated
  using (authz.is_member() and (district_id is null or authz.can_reach('proj.project.read', district_id, null)));
create policy project_types_insert on proj.project_types for insert to authenticated with check (authz.has_full_control());
create policy project_types_update on proj.project_types for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy projects_select on proj.projects for select to authenticated
  using (authz.can_reach('proj.project.read', district_id, geo_path));
create policy projects_insert on proj.projects for insert to authenticated
  with check (authz.can('proj.project.create', district_id, geo_path));
create policy projects_update on proj.projects for update to authenticated
  using (authz.can('proj.project.update', district_id, geo_path)) with check (authz.can('proj.project.update', district_id, geo_path));

create policy legs_select on proj.legs for select to authenticated
  using (authz.can_reach('proj.project.read', district_id, geo_path));
create policy legs_insert on proj.legs for insert to authenticated
  with check (authz.can('proj.project.update', district_id, geo_path));
create policy legs_update on proj.legs for update to authenticated
  using (authz.can('proj.project.update', district_id, geo_path)) with check (authz.can('proj.project.update', district_id, geo_path));

create policy units_select on proj.units for select to authenticated
  using (authz.can('proj.unit.read', district_id, geo_path));
create policy units_insert on proj.units for insert to authenticated
  with check (authz.can('proj.unit.create', district_id, geo_path));
create policy units_update on proj.units for update to authenticated
  using (authz.can('proj.unit.update', district_id, geo_path)) with check (authz.can('proj.unit.update', district_id, geo_path));

create policy events_select on proj.events for select to authenticated
  using ((unit_id is null and authz.can_reach('proj.project.read', district_id, geo_path))
         or (unit_id is not null and authz.can('proj.unit.read', district_id, geo_path)));
create policy events_insert on proj.events for insert to authenticated
  with check (authz.can('proj.event.create', district_id, geo_path));
create policy events_update on proj.events for update to authenticated
  using (authz.can('proj.event.review', district_id, geo_path)) with check (authz.can('proj.event.review', district_id, geo_path));

create policy milestones_select on proj.milestones for select to authenticated
  using ((unit_id is null and authz.can_reach('proj.project.read', district_id, geo_path))
         or (unit_id is not null and authz.can('proj.unit.read', district_id, geo_path)));
create policy milestones_insert on proj.milestones for insert to authenticated
  with check (authz.can('proj.project.update', district_id, geo_path));
create policy milestones_update on proj.milestones for update to authenticated
  using (authz.can('proj.project.update', district_id, geo_path) or (unit_id is not null and authz.can('proj.unit.update', district_id, geo_path)))
  with check (authz.can('proj.project.update', district_id, geo_path) or (unit_id is not null and authz.can('proj.unit.update', district_id, geo_path)));

create policy assignments_select on proj.assignments for select to authenticated
  using (authz.can_reach('proj.project.read', district_id, geo_path));
create policy assignments_insert on proj.assignments for insert to authenticated
  with check (authz.can('proj.project.update', district_id, geo_path));
create policy assignments_update on proj.assignments for update to authenticated
  using (authz.can('proj.project.update', district_id, geo_path)) with check (authz.can('proj.project.update', district_id, geo_path));

create policy links_select on proj.links for select to authenticated
  using ((unit_id is null and authz.can_reach('proj.project.read', district_id, geo_path))
         or (unit_id is not null and authz.can('proj.unit.read', district_id, geo_path)));
create policy links_insert on proj.links for insert to authenticated
  with check (authz.can('proj.project.update', district_id, geo_path) or (unit_id is not null and authz.can('proj.unit.update', district_id, geo_path)));
create policy links_update on proj.links for update to authenticated
  using (authz.can('proj.project.update', district_id, geo_path) or (unit_id is not null and authz.can('proj.unit.update', district_id, geo_path)))
  with check (authz.can('proj.project.update', district_id, geo_path) or (unit_id is not null and authz.can('proj.unit.update', district_id, geo_path)));

-- ---------------------------------------------------------------------------------------------
-- Unit-based achievement per programme (counts come from units, ADR-17 F4). Not wired to the dashboard yet (#104).
-- ---------------------------------------------------------------------------------------------
create function proj.unit_achievement_values(p_district_id uuid)
returns table (programme_id uuid, programme_code text, units_total bigint, units_achieved bigint, as_of date, source_note_en text)
language sql
stable
security invoker
set search_path = ''
as $$
  with gate as (
    select (now() at time zone 'Asia/Kolkata')::date as today
     where authz.can('proj.unit.read', p_district_id, null)
  ),
  u as (
    select p.programme_id, u.id,
           exists (select 1 from proj.stage_list(t.template, 'unit') s where s.code = u.progress_stage_code and s.achieves) as achieved
      from gate g
      cross join proj.units u
      join proj.projects p on p.id = u.project_id and p.deleted_at is null and p.record_status = 'active'
      join proj.project_types t on t.id = p.project_type_id
     where u.district_id = p_district_id and u.deleted_at is null and u.record_status = 'active'
       and u.canonical_status <> 'cancelled' and p.programme_id is not null
  )
  select u.programme_id, pr.code, count(*), count(*) filter (where u.achieved), (select g.today from gate g),
         'Counted from project units: units of the district''s projects under this programme (cancelled units left out); achieved = the unit''s stage counts as achievement in its project type'
    from u
    join proj.programmes pr on pr.id = u.programme_id
   group by u.programme_id, pr.code
   order by pr.code;
$$;

comment on function proj.unit_achievement_values(uuid) is 'Unit-based achievement per programme of a district (ADR-17 F4, DATABASE_DESIGN §14.1.2): live, not cancelled units of live projects with a programme, and those whose last non-exception stage counts as achievement in the pinned template, as of today (IST). Rows only for a caller who holds proj.unit.read district-wide (authz.can with a null path); security invoker, so units RLS applies too. For the dashboard to use later (OPEN_DECISIONS #104); not wired into the tiles.';

-- ---------------------------------------------------------------------------------------------
-- Grants (no delete). anon gets nothing.
-- ---------------------------------------------------------------------------------------------
grant select, insert, update on proj.canonical_statuses, proj.delay_reasons, proj.project_types, proj.projects, proj.legs,
  proj.units, proj.events, proj.milestones, proj.assignments, proj.links to authenticated;
grant all on proj.canonical_statuses, proj.delay_reasons, proj.project_types, proj.projects, proj.legs, proj.units, proj.events,
  proj.milestones, proj.assignments, proj.links to service_role;

revoke execute on function proj.stage_list(jsonb, text), proj.stage_seq(jsonb, text, text), proj.validate_stages(jsonb, text),
  proj.validate_template(jsonb), proj.check_details(jsonb, jsonb), proj.check_transition(jsonb, text, text, text, text, text),
  proj.unit_achievement_values(uuid), proj.tg_project_type_guard(), proj.tg_code(), proj.tg_inherit(), proj.tg_project_guard(),
  proj.tg_unit_guard(), proj.tg_init_from_template(), proj.tg_cascade(), proj.tg_event_guard(), proj.tg_event_apply(),
  proj.tg_legs_guard(), proj.tg_milestone_guard(), proj.tg_assignment_guard(), proj.tg_link_guard() from public;
grant execute on function proj.stage_list(jsonb, text), proj.stage_seq(jsonb, text, text), proj.unit_achievement_values(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Configuration: institution types that may be linked to projects (link_roles proj_<role>; OPEN_DECISIONS #105).
-- Set only while a type has no proj_* role yet, so a Super Admin edit is never reverted.
-- ---------------------------------------------------------------------------------------------
update inst.institution_types t
   set link_roles = t.link_roles || v.roles
  from (values ('fpo', array['proj_beneficiary', 'proj_implementing_body', 'proj_fund_recipient']),
               ('vo', array['proj_beneficiary', 'proj_fund_recipient']),
               ('ms', array['proj_implementing_body', 'proj_fund_recipient']),
               ('zs', array['proj_implementing_body', 'proj_fund_recipient']),
               ('shg', array['proj_beneficiary', 'proj_enterprise_shg'])) as v(code, roles)
 where t.code = v.code and not exists (select 1 from unnest(t.link_roles) r where r like 'proj\_%');

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of every new table (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['proj.canonical_statuses', 'proj.delay_reasons', 'proj.project_types', 'proj.projects', 'proj.legs',
                                 'proj.units', 'proj.events', 'proj.milestones', 'proj.assignments', 'proj.links'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id (UUID).'),
          ('district_id', 'District that owns the row (tenant); children copy it from their project.'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district; children copy it from their unit or project.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): reported when entered; an event accepted by a reviewer is verified.'),
          ('data_class', 'Data classification (internal: no personal data in the spine slice 1).'),
          ('source_system', 'Origin of the row: platform (configuration), portal (entered by staff), or an approved import.'),
          ('source_record_id', 'Id in the source system, when imported (templates: template:<code>:v<version>).'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for seeds and system processes.'),
          ('updated_at', 'When the row was last changed.'),
          ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
          ('row_version', 'Optimistic-locking counter, incremented on every update.'),
          ('deleted_at', 'Soft-delete time; hard delete only via an approved purge (events: always null, never deleted).')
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
