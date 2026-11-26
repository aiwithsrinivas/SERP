-- Module: institutions · Institution Registry, pilot depth (DATABASE_DESIGN §4, §4.5; OPEN_DECISIONS #10).
-- One model for every community institution (SHG, VO, CLF, MS, ZS, FPO, FPG): typed by configuration
-- (inst.institution_types), with time-bound federation links, registrations and two small extension tables that hold
-- COUNTS with an as-of date. No person rows, memberships, office bearers, documents, bank details or meetings yet.
-- Trust ladder: rows start reported; a holder of inst.institution.verify moves them to verified (never their own change);
-- any later data change sends a verified row back to reported.
-- Schema inst is NOT exposed through the API in this slice: staff use the portal.inst_* functions (ADR-22).
-- Rule triggers are SECURITY INVOKER: statements of API roles are checked against RLS and permissions; statements inside
-- the security-definer import functions (inst.exchange_*, next migration) run as their owner and are checked there.

create schema if not exists inst;
comment on schema inst is 'Institution Registry: institution types, institutions, federation links, registrations, SHG and FPO details (DATABASE_DESIGN §4.5). Not exposed through the API in slice 1; staff use portal.inst_* functions.';

-- ---------------------------------------------------------------------------------------------
-- inst.institution_types (platform configuration, seeded below; Super Admin edits)
-- ---------------------------------------------------------------------------------------------
create table inst.institution_types (
  code               text primary key check (code ~ '^[a-z][a-z0-9_]*$' and length(code) <= 30),
  name_en            text not null check (length(name_en) between 1 and 120),
  name_te            text check (name_te is null or length(name_te) <= 120),
  plural_en          text not null check (length(plural_en) between 1 and 120),
  plural_te          text check (plural_te is null or length(plural_te) <= 120),
  short_en           text not null check (length(short_en) between 1 and 12),
  short_te           text check (short_te is null or length(short_te) <= 24),
  sort_order         integer not null default 100,
  member_kinds       text[] not null default '{}'::text[],
  parent_types       jsonb not null default '[]'::jsonb check (
                       jsonb_typeof(parent_types) = 'array'
                       and not jsonb_path_exists(parent_types, '$[*] ? (!(@.type.type() == "string") || !(@.link_kind == "member_of" || @.link_kind == "promoted_by" || @.link_kind == "supported_by"))')),
  geo_levels         text[] not null check (cardinality(geo_levels) >= 1
                       and geo_levels <@ array['district', 'mandal', 'cluster', 'village', 'habitation']::text[]),
  details_kind       text check (details_kind is null or details_kind in ('shg', 'fpo')),
  registration_types text[] not null default '{}'::text[],
  completeness_rules text[] not null default '{}'::text[] check (
                       completeness_rules <@ array['name_te', 'official_code', 'formed_on', 'geo_lowest', 'parent', 'registration', 'details']::text[]),
  record_status      text not null default 'active' check (record_status in ('active', 'inactive')),
  created_at         timestamptz not null default now(),
  created_by         uuid references auth.users (id) on delete set null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null,
  row_version        integer not null default 1,
  deleted_at         timestamptz
);

comment on table inst.institution_types is 'Institution types (DATABASE_DESIGN §4.1): names, allowed parents and link kinds, geography levels, extension table, registration types and completeness rules. Platform configuration seeded by this migration and editable by the Super Admin; a new type is a row, not code.';
comment on column inst.institution_types.code is 'Type code (e.g. shg, vo, ms, zs, clf, fpo, fpg).';
comment on column inst.institution_types.name_en is 'Type name, singular (English).';
comment on column inst.institution_types.name_te is 'Type name, singular (Telugu; working translation until reviewed).';
comment on column inst.institution_types.plural_en is 'Type name, plural (English), for lists and navigation.';
comment on column inst.institution_types.plural_te is 'Type name, plural (Telugu).';
comment on column inst.institution_types.short_en is 'Short badge (e.g. SHG).';
comment on column inst.institution_types.short_te is 'Short badge in Telugu (null = the English badge).';
comment on column inst.institution_types.sort_order is 'Order in the pyramid and the navigation (lower = higher level).';
comment on column inst.institution_types.member_kinds is 'What its members are: person and/or institution type codes (informational in slice 1: member counts only).';
comment on column inst.institution_types.parent_types is 'Allowed parents: [{"type": <type code>, "link_kind": member_of | promoted_by | supported_by}]. Checked by inst.tg_link_rules.';
comment on column inst.institution_types.geo_levels is 'Geography levels a record of this type may be placed at, lowest (preferred) first.';
comment on column inst.institution_types.details_kind is 'Extension table with type-specific fields: shg (inst.shg_details) | fpo (inst.fpo_details) | null.';
comment on column inst.institution_types.registration_types is 'Registration types this institution type may hold (codes; labels in the i18n catalogue).';
comment on column inst.institution_types.completeness_rules is 'What profile completeness counts (each rule = equal share): name_te, official_code, formed_on, geo_lowest (placed at the first level of geo_levels), parent, registration, details.';
comment on column inst.institution_types.record_status is 'active | inactive (inactive types accept no new records).';
comment on column inst.institution_types.created_at is 'When the row was created.';
comment on column inst.institution_types.created_by is 'auth.users id that created the row; null for system processes.';
comment on column inst.institution_types.updated_at is 'When the row was last changed.';
comment on column inst.institution_types.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column inst.institution_types.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column inst.institution_types.deleted_at is 'Soft-delete time.';

-- ---------------------------------------------------------------------------------------------
-- inst.institutions
-- ---------------------------------------------------------------------------------------------
create table inst.institutions (
  id                   uuid primary key default gen_random_uuid(),
  district_id          uuid not null references core.districts (id),
  geo_unit_id          uuid not null references geo.geo_units (id),
  geo_path             extensions.ltree,
  type_code            text not null references inst.institution_types (code),
  official_code        text check (official_code is null or (length(official_code) between 1 and 60 and official_code !~ '[[:cntrl:]]')),
  name_en              text not null check (length(name_en) between 1 and 200),
  name_te              text check (name_te is null or length(name_te) <= 200),
  formed_on            date,
  status               text not null default 'active' check (status in ('active', 'dormant', 'dissolved', 'merged')),
  profile_completeness integer not null default 0 check (profile_completeness between 0 and 100),
  verified_by          uuid references auth.users (id) on delete set null,
  verified_at          timestamptz,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level          core.trust_level not null default 'reported',
  data_class           core.data_class not null default 'internal',
  source_system        text not null default 'portal',
  source_record_id     text,
  import_batch_id      uuid references exchange.import_batches (id),
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz
);

comment on table inst.institutions is 'Every community institution of a district, one row each (DATABASE_DESIGN §4.5): type, official code, names, place, formation date, status, computed profile completeness and the trust ladder. Pilot depth: no member, office-bearer, document, bank or meeting data (OPEN_DECISIONS #10).';
comment on column inst.institutions.geo_unit_id is 'Place of the institution (a geography unit of the same district at a level allowed by its type).';
comment on column inst.institutions.type_code is 'Institution type (inst.institution_types.code); fixed after insert.';
comment on column inst.institutions.official_code is 'Official code (SERP code, CIN or registration number) used to match imports; unique per district and type among live rows (case-insensitive).';
comment on column inst.institutions.name_en is 'Name in English (as registered or as known).';
comment on column inst.institutions.name_te is 'Name in Telugu.';
comment on column inst.institutions.formed_on is 'Date the institution was formed (not in the future).';
comment on column inst.institutions.status is 'active | dormant | dissolved | merged.';
comment on column inst.institutions.profile_completeness is 'Computed % of the type''s completeness rules met (set by trigger; never written by clients).';
comment on column inst.institutions.verified_by is 'Who verified the record (set by trigger from the session); null unless trust_level = verified.';
comment on column inst.institutions.verified_at is 'When the record was verified (set by trigger).';

create index institutions_district_idx on inst.institutions (district_id, type_code);
create index institutions_geo_path_gist on inst.institutions using gist (geo_path);
create unique index institutions_code_idx on inst.institutions (district_id, type_code, lower(official_code))
  where official_code is not null and deleted_at is null;
create unique index institutions_source_idx on inst.institutions (source_system, source_record_id) where source_record_id is not null;
create index institutions_name_idx on inst.institutions (district_id, type_code, lower(name_en));

-- ---------------------------------------------------------------------------------------------
-- inst.institution_links (time-bound federation and promotion)
-- ---------------------------------------------------------------------------------------------
create table inst.institution_links (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  parent_id        uuid not null references inst.institutions (id),
  child_id         uuid not null references inst.institutions (id),
  link_kind        text not null check (link_kind in ('member_of', 'promoted_by', 'supported_by')),
  valid_from       date not null default current_date,
  valid_to         date,
  geo_mismatch     boolean not null default false,
  note             text check (note is null or length(note) <= 500),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'internal',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid references exchange.import_batches (id),
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint institution_links_not_self check (parent_id <> child_id),
  constraint institution_links_dates check (valid_to is null or valid_to >= valid_from)
);

comment on table inst.institution_links is 'Time-bound links between institutions (DATABASE_DESIGN §4.3): member_of (federation, e.g. SHG -> VO -> MS -> ZS) and promoted_by (e.g. FPO promoted by an MS). Checked by inst.tg_link_rules: allowed by the child''s type, same district only; a child outside its parent''s geography is flagged (geo_mismatch), not blocked. Re-federation closes the old link (valid_to) and opens a new one, so history is kept.';
comment on column inst.institution_links.geo_unit_id is 'Place of the child (copied by trigger); drives RLS together with geo_path.';
comment on column inst.institution_links.parent_id is 'The federation or promoting institution (fixed after insert).';
comment on column inst.institution_links.child_id is 'The member or promoted institution (fixed after insert).';
comment on column inst.institution_links.link_kind is 'member_of | promoted_by | supported_by (fixed after insert).';
comment on column inst.institution_links.valid_from is 'First day of the link.';
comment on column inst.institution_links.valid_to is 'Day the link ended (exclusive); null = current.';
comment on column inst.institution_links.geo_mismatch is 'True when a member_of child does not lie inside its parent''s geography (set by trigger; a data-quality flag for review).';
comment on column inst.institution_links.note is 'Why the link was opened or closed (optional).';

create index institution_links_district_idx on inst.institution_links (district_id);
create index institution_links_geo_path_gist on inst.institution_links using gist (geo_path);
create index institution_links_parent_idx on inst.institution_links (parent_id) where deleted_at is null;
create index institution_links_child_idx on inst.institution_links (child_id) where deleted_at is null;
create unique index institution_links_one_federation_idx on inst.institution_links (child_id)
  where link_kind = 'member_of' and valid_to is null and deleted_at is null;
create unique index institution_links_open_idx on inst.institution_links (child_id, parent_id, link_kind)
  where valid_to is null and deleted_at is null;
create unique index institution_links_source_idx on inst.institution_links (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- inst.registrations
-- ---------------------------------------------------------------------------------------------
create table inst.registrations (
  id                uuid primary key default gen_random_uuid(),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  institution_id    uuid not null references inst.institutions (id),
  registration_type text not null check (registration_type ~ '^[a-z][a-z0-9_]*$' and length(registration_type) <= 40),
  authority         text check (authority is null or length(authority) <= 200),
  number            text check (number is null or (length(number) <= 100 and number !~ '[[:cntrl:]]')),
  registered_on     date,
  valid_until       date,
  compliance_status text not null default 'unknown' check (compliance_status in ('compliant', 'due', 'overdue', 'unknown')),
  note              text check (note is null or length(note) <= 500),
  verified_by       uuid references auth.users (id) on delete set null,
  verified_at       timestamptz,
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'portal',
  source_record_id  text,
  import_batch_id   uuid references exchange.import_batches (id),
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint registrations_dates check (valid_until is null or registered_on is null or valid_until >= registered_on)
);

comment on table inst.registrations is 'Registrations of an institution (DATABASE_DESIGN §4.2): type (allowed by the institution type), authority, number, dates and compliance status, each on the trust ladder. District and geography come from the institution. No bank account numbers (CLAUDE.md compliance).';
comment on column inst.registrations.institution_id is 'Institution registered (fixed after insert).';
comment on column inst.registrations.registration_type is 'Registration type code (must be in the institution type''s registration_types), e.g. societies, macs, companies_act_pc, cooperative, gst, fssai.';
comment on column inst.registrations.authority is 'Registering authority as written on the certificate.';
comment on column inst.registrations.number is 'Registration or licence number (never a bank account number).';
comment on column inst.registrations.registered_on is 'Date of registration (not in the future).';
comment on column inst.registrations.valid_until is 'Expiry or renewal date, when the registration has one.';
comment on column inst.registrations.compliance_status is 'compliant | due | overdue | unknown (annual returns, audit, renewals).';
comment on column inst.registrations.note is 'Remarks (optional).';
comment on column inst.registrations.verified_by is 'Who verified the registration (set by trigger from the session).';
comment on column inst.registrations.verified_at is 'When the registration was verified (set by trigger).';

create index registrations_district_idx on inst.registrations (district_id);
create index registrations_geo_path_gist on inst.registrations using gist (geo_path);
create unique index registrations_type_idx on inst.registrations (institution_id, registration_type) where deleted_at is null;
create unique index registrations_source_idx on inst.registrations (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- inst.shg_details and inst.fpo_details (counts with an as-of date; no person rows)
-- ---------------------------------------------------------------------------------------------
create table inst.shg_details (
  id                uuid primary key default gen_random_uuid(),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  institution_id    uuid not null references inst.institutions (id),
  members_count     integer check (members_count is null or members_count between 0 and 1000),
  members_as_of     date,
  grade             text check (grade is null or (length(grade) <= 20 and grade !~ '[[:cntrl:]]')),
  meeting_frequency text check (meeting_frequency is null or meeting_frequency in ('weekly', 'fortnightly', 'monthly', 'irregular')),
  bank_linked       boolean,
  verified_by       uuid references auth.users (id) on delete set null,
  verified_at       timestamptz,
  record_status     text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level       core.trust_level not null default 'reported',
  data_class        core.data_class not null default 'internal',
  source_system     text not null default 'portal',
  source_record_id  text,
  import_batch_id   uuid references exchange.import_batches (id),
  created_at        timestamptz not null default now(),
  created_by        uuid references auth.users (id) on delete set null,
  updated_at        timestamptz not null default now(),
  updated_by        uuid references auth.users (id) on delete set null,
  row_version       integer not null default 1,
  deleted_at        timestamptz,
  constraint shg_details_count_dated check (members_count is null or members_as_of is not null)
);

comment on table inst.shg_details is 'SHG extension (DATABASE_DESIGN §4.3): member COUNT with its as-of date, grade, meeting frequency and whether the group has a bank linkage. No member names, no bank account numbers (OPEN_DECISIONS #10). One live row per SHG; trust follows the record''s verification.';
comment on column inst.shg_details.institution_id is 'The SHG (an institution whose type has details_kind shg; fixed after insert).';
comment on column inst.shg_details.members_count is 'Number of members as of members_as_of (0-1000).';
comment on column inst.shg_details.members_as_of is 'Date the member count refers to (required with a count; not in the future).';
comment on column inst.shg_details.grade is 'Grade as recorded by SERP or the DRDA (values to confirm with SERP).';
comment on column inst.shg_details.meeting_frequency is 'weekly | fortnightly | monthly | irregular.';
comment on column inst.shg_details.bank_linked is 'Whether the SHG has a bank linkage (yes/no only; never an account number).';
comment on column inst.shg_details.verified_by is 'Who verified these details with the record (set by trigger).';
comment on column inst.shg_details.verified_at is 'When these details were verified (set by trigger).';

create index shg_details_district_idx on inst.shg_details (district_id);
create index shg_details_geo_path_gist on inst.shg_details using gist (geo_path);
create unique index shg_details_institution_idx on inst.shg_details (institution_id) where deleted_at is null;
create unique index shg_details_source_idx on inst.shg_details (source_system, source_record_id) where source_record_id is not null;

create table inst.fpo_details (
  id                       uuid primary key default gen_random_uuid(),
  district_id              uuid not null references core.districts (id),
  geo_unit_id              uuid references geo.geo_units (id),
  geo_path                 extensions.ltree,
  institution_id           uuid not null references inst.institutions (id),
  legal_form               text check (legal_form is null or legal_form in ('producer_company', 'cooperative', 'society', 'other')),
  shareholders_count       integer check (shareholders_count is null or shareholders_count between 0 and 1000000),
  women_shareholders_count integer check (women_shareholders_count is null or women_shareholders_count >= 0),
  shareholders_as_of       date,
  share_capital_inr        numeric(14, 2) check (share_capital_inr is null or share_capital_inr >= 0),
  commodities              text[] not null default '{}'::text[] check (cardinality(commodities) <= 20),
  ceo_in_place             boolean,
  turnover_inr             numeric(16, 2) check (turnover_inr is null or turnover_inr >= 0),
  turnover_fy              text check (turnover_fy is null or turnover_fy ~ '^[0-9]{4}-[0-9]{2}$'),
  verified_by              uuid references auth.users (id) on delete set null,
  verified_at              timestamptz,
  record_status            text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level              core.trust_level not null default 'reported',
  data_class               core.data_class not null default 'internal',
  source_system            text not null default 'portal',
  source_record_id         text,
  import_batch_id          uuid references exchange.import_batches (id),
  created_at               timestamptz not null default now(),
  created_by               uuid references auth.users (id) on delete set null,
  updated_at               timestamptz not null default now(),
  updated_by               uuid references auth.users (id) on delete set null,
  row_version              integer not null default 1,
  deleted_at               timestamptz,
  constraint fpo_details_count_dated check (shareholders_count is null or shareholders_as_of is not null),
  constraint fpo_details_women check (women_shareholders_count is null or shareholders_count is null or women_shareholders_count <= shareholders_count),
  constraint fpo_details_turnover check (turnover_inr is null or turnover_fy is not null)
);

comment on table inst.fpo_details is 'FPO extension (DATABASE_DESIGN §4.3): legal form, shareholder COUNTS with their as-of date, share capital, commodities, CEO in place and turnover for one financial year. No shareholder names (OPEN_DECISIONS #10). One live row per FPO; trust follows the record''s verification.';
comment on column inst.fpo_details.institution_id is 'The FPO (an institution whose type has details_kind fpo; fixed after insert).';
comment on column inst.fpo_details.legal_form is 'producer_company | cooperative | society | other.';
comment on column inst.fpo_details.shareholders_count is 'Number of shareholders as of shareholders_as_of.';
comment on column inst.fpo_details.women_shareholders_count is 'Number of women shareholders (not more than all shareholders).';
comment on column inst.fpo_details.shareholders_as_of is 'Date the shareholder counts refer to (required with a count; not in the future).';
comment on column inst.fpo_details.share_capital_inr is 'Paid-up share capital in rupees.';
comment on column inst.fpo_details.commodities is 'Main commodities handled (free text, up to 20).';
comment on column inst.fpo_details.ceo_in_place is 'Whether a CEO is in position (yes/no).';
comment on column inst.fpo_details.turnover_inr is 'Turnover in rupees for turnover_fy.';
comment on column inst.fpo_details.turnover_fy is 'Financial year of the turnover (YYYY-YY).';
comment on column inst.fpo_details.verified_by is 'Who verified these details with the record (set by trigger).';
comment on column inst.fpo_details.verified_at is 'When these details were verified (set by trigger).';

create index fpo_details_district_idx on inst.fpo_details (district_id);
create index fpo_details_geo_path_gist on inst.fpo_details using gist (geo_path);
create unique index fpo_details_institution_idx on inst.fpo_details (institution_id) where deleted_at is null;
create unique index fpo_details_source_idx on inst.fpo_details (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Completeness (security definer: counts the record's own children regardless of the caller's scope)
-- ---------------------------------------------------------------------------------------------
create function inst.compute_completeness(p_type_code text, p_id uuid, p_name_te text, p_official_code text,
                                          p_formed_on date, p_geo_unit_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  with t as (select * from inst.institution_types where code = p_type_code),
  r as (
    select rule,
           case rule
             when 'name_te' then p_name_te is not null
             when 'official_code' then p_official_code is not null
             when 'formed_on' then p_formed_on is not null
             when 'geo_lowest' then exists (select 1 from geo.geo_units g, t where g.id = p_geo_unit_id and g.level = t.geo_levels[1])
             when 'parent' then exists (select 1 from inst.institution_links l where l.child_id = p_id and l.valid_to is null and l.deleted_at is null)
             when 'registration' then exists (select 1 from inst.registrations x where x.institution_id = p_id and x.deleted_at is null)
             when 'details' then exists (select 1 from inst.shg_details x where x.institution_id = p_id and x.deleted_at is null and x.members_count is not null)
                              or exists (select 1 from inst.fpo_details x where x.institution_id = p_id and x.deleted_at is null and x.shareholders_count is not null)
             else false
           end as ok
      from t, unnest(t.completeness_rules) as rule
  )
  select case when count(*) = 0 then 100 else round(100.0 * count(*) filter (where ok) / count(*))::int end from r;
$$;

comment on function inst.compute_completeness(text, uuid, text, text, date, uuid) is 'Profile completeness % of one institution: the share of its type''s completeness_rules that are met (name_te, official_code, formed_on, geo_lowest, parent, registration, details). A type without rules is 100.';

create function inst.refresh_completeness(p_institution_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_row inst.institutions%rowtype;
  v_pct integer;
begin
  select * into v_row from inst.institutions where id = p_institution_id;
  if not found then return; end if;
  v_pct := inst.compute_completeness(v_row.type_code, v_row.id, v_row.name_te, v_row.official_code, v_row.formed_on, v_row.geo_unit_id);
  if v_pct is distinct from v_row.profile_completeness then
    update inst.institutions set profile_completeness = v_pct where id = p_institution_id;
  end if;
end;
$$;

comment on function inst.refresh_completeness(uuid) is 'Recomputes the stored profile_completeness of one institution after a change to its links, registrations or details (called by their triggers; updates only when the value changes).';

-- ---------------------------------------------------------------------------------------------
-- Rule triggers
-- ---------------------------------------------------------------------------------------------
-- Trust ladder for inst.institutions, registrations, shg_details and fpo_details.
create function inst.tg_trust_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_api     boolean := current_user in ('authenticated', 'anon');
  v_ignore  text[] := array['trust_level', 'verified_by', 'verified_at', 'profile_completeness', 'created_at', 'created_by',
                            'updated_at', 'updated_by', 'row_version', 'geo_path'];
  v_changed boolean;
begin
  if tg_op = 'INSERT' then
    if v_api then
      if new.trust_level <> 'reported' then
        raise exception using errcode = '42501', message = 'institutions: a new record starts as reported';
      end if;
    end if;
    new.verified_by := null; new.verified_at := null;
    if new.trust_level = 'verified' then new.trust_level := 'reported'; end if;
    return new;
  end if;

  v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
  if v_api and v_changed and not authz.can('inst.institution.update', new.district_id, new.geo_path) then
    raise exception using errcode = '42501', message = 'institutions: changing a record needs inst.institution.update';
  end if;

  if new.trust_level is distinct from old.trust_level then
    if new.trust_level not in ('reported', 'verified') then
      raise exception using errcode = '42501', message = 'institutions: records move only between reported and verified in this slice';
    end if;
    if new.trust_level = 'verified' then
      if v_api and not authz.can('inst.institution.verify', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'institutions: verifying needs inst.institution.verify';
      end if;
      if v_changed then
        raise exception using errcode = '22023', message = 'institutions: verify a record without changing it';
      end if;
      if v_api and v_uid is not null and old.updated_by = v_uid then
        raise exception using errcode = '42501', message = 'institutions: you cannot verify your own change';
      end if;
      new.verified_by := v_uid; new.verified_at := now();
    else
      new.verified_by := null; new.verified_at := null;
    end if;
  else
    new.verified_by := old.verified_by; new.verified_at := old.verified_at;
    if v_changed and old.trust_level = 'verified' then
      new.trust_level := 'reported'; new.verified_by := null; new.verified_at := null;
    end if;
  end if;
  return new;
end;
$$;

comment on function inst.tg_trust_guard() is 'BEFORE INSERT/UPDATE on inst tables with a trust level: new rows are reported; a data change needs inst.institution.update and sends a verified row back to reported; reported -> verified needs inst.institution.verify, no data change in the same step and a different user than the last editor (separation of duties); approved/published are not used in this slice. verified_by/at come from the session. API roles only; the import functions check their own permission.';

create function inst.tg_institution_rules()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_type  inst.institution_types%rowtype;
  v_level text;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if tg_op = 'UPDATE' then
    if new.type_code is distinct from old.type_code then
      raise exception using errcode = '22023', message = 'institutions: the type of a record is fixed';
    end if;
    if new.district_id is distinct from old.district_id then
      raise exception using errcode = '42501', message = 'institutions: the district of a record is fixed';
    end if;
  end if;
  select * into v_type from inst.institution_types t where t.code = new.type_code and t.deleted_at is null;
  if not found or (tg_op = 'INSERT' and v_type.record_status <> 'active') then
    raise exception using errcode = '22023', message = 'institutions: unknown or inactive institution type';
  end if;
  new.official_code := nullif(btrim(new.official_code), '');
  new.name_en := btrim(new.name_en);
  new.name_te := nullif(btrim(new.name_te), '');
  if new.geo_unit_id is distinct from (case when tg_op = 'UPDATE' then old.geo_unit_id end) then
    select g.level into v_level from geo.geo_units g
     where g.id = new.geo_unit_id and g.district_id = new.district_id and g.valid_to is null and g.deleted_at is null;
    if v_level is null then
      raise exception using errcode = '22023', message = 'institutions: the place is not a current geography unit of this district in your scope';
    end if;
    if not (v_level = any (v_type.geo_levels)) then
      raise exception using errcode = '22023', message = format('institutions: a %s is placed at %s level', v_type.name_en, array_to_string(v_type.geo_levels, ' or '));
    end if;
  end if;
  if new.formed_on is not null and new.formed_on > v_today then
    raise exception using errcode = '22023', message = 'institutions: the formation date cannot be in the future';
  end if;
  new.profile_completeness := inst.compute_completeness(new.type_code, new.id, new.name_te, new.official_code, new.formed_on, new.geo_unit_id);
  return new;
end;
$$;

comment on function inst.tg_institution_rules() is 'BEFORE INSERT/UPDATE on inst.institutions: type and district fixed; type active for new rows; the place is a current unit of the district at a level the type allows (and visible to the caller); formation date not in the future; names and code trimmed; profile_completeness computed.';

create function inst.tg_institution_after()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.geo_unit_id is distinct from old.geo_unit_id then
    update inst.registrations set geo_unit_id = new.geo_unit_id where institution_id = new.id and geo_unit_id is distinct from new.geo_unit_id;
    update inst.shg_details set geo_unit_id = new.geo_unit_id where institution_id = new.id and geo_unit_id is distinct from new.geo_unit_id;
    update inst.fpo_details set geo_unit_id = new.geo_unit_id where institution_id = new.id and geo_unit_id is distinct from new.geo_unit_id;
    update inst.institution_links set geo_unit_id = new.geo_unit_id where child_id = new.id and geo_unit_id is distinct from new.geo_unit_id;
  end if;
  if new.geo_path::text is distinct from old.geo_path::text then
    update inst.institution_links l
       set geo_mismatch = (l.link_kind = 'member_of' and not (c.geo_path operator(extensions.<@) p.geo_path))
      from inst.institutions c, inst.institutions p
     where (l.child_id = new.id or l.parent_id = new.id)
       and c.id = l.child_id and p.id = l.parent_id and l.deleted_at is null
       and l.geo_mismatch is distinct from (l.link_kind = 'member_of' and not (c.geo_path operator(extensions.<@) p.geo_path));
  end if;
  return null;
end;
$$;

comment on function inst.tg_institution_after() is 'AFTER UPDATE on inst.institutions: a moved institution moves its registrations, details and links (child side) with it, and the geography flags of its links are recomputed.';

create function inst.tg_link_rules()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_child  inst.institutions%rowtype;
  v_parent inst.institutions%rowtype;
begin
  if tg_op = 'UPDATE' and (new.parent_id is distinct from old.parent_id or new.child_id is distinct from old.child_id
                           or new.link_kind is distinct from old.link_kind or new.valid_from is distinct from old.valid_from) then
    raise exception using errcode = '22023', message = 'institutions: a link''s parent, child, kind and start are fixed; close it and open a new one';
  end if;
  select * into v_child from inst.institutions where id = new.child_id and deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'institutions: the member institution is not in your scope';
  end if;
  select * into v_parent from inst.institutions where id = new.parent_id and deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'institutions: the parent institution is not in your scope';
  end if;
  if v_child.district_id <> v_parent.district_id then
    raise exception using errcode = '23514', message = 'institutions: links across districts are not allowed';
  end if;
  if tg_op = 'INSERT' and not exists (
       select 1 from inst.institution_types t, jsonb_array_elements(t.parent_types) e
        where t.code = v_child.type_code and e ->> 'type' = v_parent.type_code and e ->> 'link_kind' = new.link_kind) then
    raise exception using errcode = '23514',
      message = format('institutions: a %s cannot be %s a %s', v_child.type_code, new.link_kind, v_parent.type_code);
  end if;
  new.district_id := v_child.district_id;
  new.geo_unit_id := v_child.geo_unit_id;
  new.geo_mismatch := new.link_kind = 'member_of' and not (v_child.geo_path operator(extensions.<@) v_parent.geo_path);
  return new;
end;
$$;

comment on function inst.tg_link_rules() is 'BEFORE INSERT/UPDATE on inst.institution_links: parent, child, kind and start fixed; both institutions live and visible; same district (cross-district = 23514); allowed by the child type''s parent_types (23514); district and geography from the child; geo_mismatch flags a member_of child outside its parent''s geography (not blocked).';

-- Registrations and details inherit district and geography from their institution.
create function inst.tg_child_inherit()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_inst  inst.institutions%rowtype;
  v_type  inst.institution_types%rowtype;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if tg_op = 'UPDATE' and new.institution_id is distinct from old.institution_id then
    raise exception using errcode = '22023', message = 'institutions: the institution of a registration or details row is fixed';
  end if;
  select * into v_inst from inst.institutions where id = new.institution_id and deleted_at is null;
  if not found then
    raise exception using errcode = '23503', message = 'institutions: the institution is not in your scope';
  end if;
  select * into v_type from inst.institution_types where code = v_inst.type_code;
  new.district_id := v_inst.district_id;
  new.geo_unit_id := v_inst.geo_unit_id;
  if tg_table_name = 'registrations' then
    if not (new.registration_type = any (v_type.registration_types)) then
      raise exception using errcode = '22023', message = format('institutions: a %s cannot hold a %s registration', v_type.name_en, new.registration_type);
    end if;
    if new.registered_on is not null and new.registered_on > v_today then
      raise exception using errcode = '22023', message = 'institutions: the registration date cannot be in the future';
    end if;
    new.authority := nullif(btrim(new.authority), '');
    new.number := nullif(btrim(new.number), '');
  elsif tg_table_name = 'shg_details' then
    if v_type.details_kind is distinct from 'shg' then
      raise exception using errcode = '22023', message = 'institutions: SHG details belong to an institution of an SHG type';
    end if;
    if new.members_as_of is not null and new.members_as_of > v_today then
      raise exception using errcode = '22023', message = 'institutions: the as-of date cannot be in the future';
    end if;
  elsif tg_table_name = 'fpo_details' then
    if v_type.details_kind is distinct from 'fpo' then
      raise exception using errcode = '22023', message = 'institutions: FPO details belong to an institution of an FPO type';
    end if;
    if new.shareholders_as_of is not null and new.shareholders_as_of > v_today then
      raise exception using errcode = '22023', message = 'institutions: the as-of date cannot be in the future';
    end if;
  end if;
  return new;
end;
$$;

comment on function inst.tg_child_inherit() is 'BEFORE INSERT/UPDATE on inst.registrations, inst.shg_details, inst.fpo_details: institution fixed and visible; district and geography copied from it; registration type allowed by the institution type; details only for the matching details_kind; dates not in the future.';

-- After a change to links, registrations or details: completeness of the institution(s) concerned; a details change
-- sends a verified institution back to reported (the counts are part of what was verified).
create function inst.tg_child_after()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ignore text[] := array['trust_level', 'verified_by', 'verified_at', 'created_at', 'created_by', 'updated_at', 'updated_by', 'row_version', 'geo_path', 'geo_unit_id'];
begin
  if tg_table_name = 'institution_links' then
    perform inst.refresh_completeness(new.child_id);
  else
    perform inst.refresh_completeness(new.institution_id);
    if tg_table_name in ('shg_details', 'fpo_details')
       and (tg_op = 'INSERT' or (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore)) then
      update inst.institutions set trust_level = 'reported'
       where id = new.institution_id and trust_level = 'verified';
    end if;
  end if;
  return null;
end;
$$;

comment on function inst.tg_child_after() is 'AFTER INSERT/UPDATE on inst links, registrations and details: refreshes the institution''s profile completeness; a details change sends a verified institution back to reported.';

revoke execute on function inst.compute_completeness(text, uuid, text, text, date, uuid), inst.refresh_completeness(uuid),
  inst.tg_trust_guard(), inst.tg_institution_rules(), inst.tg_institution_after(), inst.tg_link_rules(),
  inst.tg_child_inherit(), inst.tg_child_after() from public;
grant execute on function inst.compute_completeness(text, uuid, text, text, date, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Triggers (BEFORE order by name: rules / inherit, geography, trust, housekeeping; audit and after-effects last)
-- ---------------------------------------------------------------------------------------------
create trigger institution_types_20_housekeeping before insert or update on inst.institution_types for each row execute function core.tg_row_housekeeping();
create trigger institution_types_90_audit after insert or update or delete on inst.institution_types for each row execute function audit.tg_row_change('code', '', '');

create trigger institutions_03_rules before insert or update on inst.institutions for each row execute function inst.tg_institution_rules();
create trigger institutions_05_geo_path before insert or update on inst.institutions for each row execute function geo.tg_set_geo_path();
create trigger institutions_10_trust before insert or update on inst.institutions for each row execute function inst.tg_trust_guard();
create trigger institutions_20_housekeeping before insert or update on inst.institutions for each row execute function core.tg_row_housekeeping();
create trigger institutions_80_after after update on inst.institutions for each row execute function inst.tg_institution_after();
create trigger institutions_90_audit after insert or update or delete on inst.institutions for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger institution_links_03_rules before insert or update on inst.institution_links for each row execute function inst.tg_link_rules();
create trigger institution_links_05_geo_path before insert or update on inst.institution_links for each row execute function geo.tg_set_geo_path();
create trigger institution_links_20_housekeeping before insert or update on inst.institution_links for each row execute function core.tg_row_housekeeping();
create trigger institution_links_80_after after insert or update on inst.institution_links for each row execute function inst.tg_child_after();
create trigger institution_links_90_audit after insert or update or delete on inst.institution_links for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger registrations_03_inherit before insert or update on inst.registrations for each row execute function inst.tg_child_inherit();
create trigger registrations_05_geo_path before insert or update on inst.registrations for each row execute function geo.tg_set_geo_path();
create trigger registrations_10_trust before insert or update on inst.registrations for each row execute function inst.tg_trust_guard();
create trigger registrations_20_housekeeping before insert or update on inst.registrations for each row execute function core.tg_row_housekeeping();
create trigger registrations_80_after after insert or update on inst.registrations for each row execute function inst.tg_child_after();
create trigger registrations_90_audit after insert or update or delete on inst.registrations for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger shg_details_03_inherit before insert or update on inst.shg_details for each row execute function inst.tg_child_inherit();
create trigger shg_details_05_geo_path before insert or update on inst.shg_details for each row execute function geo.tg_set_geo_path();
create trigger shg_details_10_trust before insert or update on inst.shg_details for each row execute function inst.tg_trust_guard();
create trigger shg_details_20_housekeeping before insert or update on inst.shg_details for each row execute function core.tg_row_housekeeping();
create trigger shg_details_80_after after insert or update on inst.shg_details for each row execute function inst.tg_child_after();
create trigger shg_details_90_audit after insert or update or delete on inst.shg_details for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger fpo_details_03_inherit before insert or update on inst.fpo_details for each row execute function inst.tg_child_inherit();
create trigger fpo_details_05_geo_path before insert or update on inst.fpo_details for each row execute function geo.tg_set_geo_path();
create trigger fpo_details_10_trust before insert or update on inst.fpo_details for each row execute function inst.tg_trust_guard();
create trigger fpo_details_20_housekeeping before insert or update on inst.fpo_details for each row execute function core.tg_row_housekeeping();
create trigger fpo_details_80_after after insert or update on inst.fpo_details for each row execute function inst.tg_child_after();
create trigger fpo_details_90_audit after insert or update or delete on inst.fpo_details for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. Read uses authz.can_reach so a user also sees the institutions placed ABOVE their scope (the
-- federation chain: an APM sees the MS of their mandal and the ZS); writes use authz.can (own scope only).
-- No delete policies (soft delete; records leave by status, SECURITY_DESIGN §2.3).
-- ---------------------------------------------------------------------------------------------
alter table inst.institution_types enable row level security;
alter table inst.institutions enable row level security;
alter table inst.institution_links enable row level security;
alter table inst.registrations enable row level security;
alter table inst.shg_details enable row level security;
alter table inst.fpo_details enable row level security;

create policy institution_types_select on inst.institution_types for select to authenticated using (authz.is_member());
create policy institution_types_insert on inst.institution_types for insert to authenticated with check (authz.has_full_control());
create policy institution_types_update on inst.institution_types for update to authenticated
  using (authz.has_full_control()) with check (authz.has_full_control());

create policy institutions_select on inst.institutions for select to authenticated
  using (authz.can_reach('inst.institution.read', district_id, geo_path));
create policy institutions_insert on inst.institutions for insert to authenticated
  with check (authz.can('inst.institution.create', district_id, geo_path));
create policy institutions_update on inst.institutions for update to authenticated
  using (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path))
  with check (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path));

create policy institution_links_select on inst.institution_links for select to authenticated
  using (authz.can_reach('inst.institution.read', district_id, geo_path));
create policy institution_links_insert on inst.institution_links for insert to authenticated
  with check (authz.can('inst.institution.create', district_id, geo_path) or authz.can('inst.institution.update', district_id, geo_path));
create policy institution_links_update on inst.institution_links for update to authenticated
  using (authz.can('inst.institution.update', district_id, geo_path))
  with check (authz.can('inst.institution.update', district_id, geo_path));

create policy registrations_select on inst.registrations for select to authenticated
  using (authz.can_reach('inst.institution.read', district_id, geo_path));
create policy registrations_insert on inst.registrations for insert to authenticated
  with check (authz.can('inst.institution.update', district_id, geo_path));
create policy registrations_update on inst.registrations for update to authenticated
  using (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path))
  with check (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path));

create policy shg_details_select on inst.shg_details for select to authenticated
  using (authz.can_reach('inst.institution.read', district_id, geo_path));
create policy shg_details_insert on inst.shg_details for insert to authenticated
  with check (authz.can('inst.institution.create', district_id, geo_path) or authz.can('inst.institution.update', district_id, geo_path));
create policy shg_details_update on inst.shg_details for update to authenticated
  using (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path))
  with check (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path));

create policy fpo_details_select on inst.fpo_details for select to authenticated
  using (authz.can_reach('inst.institution.read', district_id, geo_path));
create policy fpo_details_insert on inst.fpo_details for insert to authenticated
  with check (authz.can('inst.institution.create', district_id, geo_path) or authz.can('inst.institution.update', district_id, geo_path));
create policy fpo_details_update on inst.fpo_details for update to authenticated
  using (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path))
  with check (authz.can('inst.institution.update', district_id, geo_path) or authz.can('inst.institution.verify', district_id, geo_path));

grant usage on schema inst to authenticated, service_role;
grant select, insert, update on inst.institution_types, inst.institutions, inst.institution_links, inst.registrations,
  inst.shg_details, inst.fpo_details to authenticated;
grant all on inst.institution_types, inst.institutions, inst.institution_links, inst.registrations,
  inst.shg_details, inst.fpo_details to service_role;

-- ---------------------------------------------------------------------------------------------
-- Institution types (platform configuration; insert-if-missing so a Super Admin edit is never reverted).
-- Telugu names are working translations pending native-speaker review (OPEN_DECISIONS #60).
-- ---------------------------------------------------------------------------------------------
insert into inst.institution_types (code, name_en, name_te, plural_en, plural_te, short_en, short_te, sort_order, member_kinds,
                                    parent_types, geo_levels, details_kind, registration_types, completeness_rules) values
  ('zs', 'Zilla Samakhya', 'జిల్లా సమాఖ్య', 'Zilla Samakhyas', 'జిల్లా సమాఖ్యలు', 'ZS', null, 10, '{ms}',
   '[]', '{district}', null, '{societies,macs}', '{name_te,official_code,formed_on,registration}'),
  ('ms', 'Mandal Samakhya', 'మండల సమాఖ్య', 'Mandal Samakhyas', 'మండల సమాఖ్యలు', 'MS', null, 20, '{vo,clf}',
   '[{"type": "zs", "link_kind": "member_of"}]', '{mandal}', null, '{societies,macs}',
   '{name_te,official_code,formed_on,parent,registration}'),
  ('clf', 'Cluster Level Federation', 'క్లస్టర్ స్థాయి సమాఖ్య', 'Cluster Level Federations', 'క్లస్టర్ స్థాయి సమాఖ్యలు', 'CLF', null, 30, '{vo}',
   '[{"type": "ms", "link_kind": "member_of"}]', '{cluster,mandal}', null, '{societies,macs}',
   '{name_te,official_code,formed_on,parent}'),
  ('vo', 'Village Organisation', 'గ్రామ సమాఖ్య', 'Village Organisations', 'గ్రామ సమాఖ్యలు', 'VO', null, 40, '{shg}',
   '[{"type": "ms", "link_kind": "member_of"}, {"type": "clf", "link_kind": "member_of"}]', '{village,mandal}', null, '{societies,macs}',
   '{name_te,official_code,formed_on,geo_lowest,parent,registration}'),
  ('shg', 'Self Help Group', 'స్వయం సహాయక సంఘం', 'Self Help Groups', 'స్వయం సహాయక సంఘాలు', 'SHG', null, 50, '{person}',
   '[{"type": "vo", "link_kind": "member_of"}]', '{village,mandal}', 'shg', '{}',
   '{name_te,official_code,formed_on,geo_lowest,parent,details}'),
  ('fpo', 'Farmer Producer Organisation', 'రైతు ఉత్పత్తిదారుల సంస్థ', 'Farmer Producer Organisations', 'రైతు ఉత్పత్తిదారుల సంస్థలు', 'FPO', null, 60,
   '{person,shg,fpg}',
   '[{"type": "ms", "link_kind": "promoted_by"}, {"type": "vo", "link_kind": "promoted_by"}, {"type": "zs", "link_kind": "promoted_by"}, {"type": "clf", "link_kind": "promoted_by"}]',
   '{mandal,village,district}', 'fpo', '{companies_act_pc,cooperative,gst,fssai,seed_licence,fertiliser_licence,other}',
   '{name_te,official_code,formed_on,parent,registration,details}'),
  ('fpg', 'Farmer Producer Group', 'రైతు ఉత్పత్తిదారుల బృందం', 'Farmer Producer Groups', 'రైతు ఉత్పత్తిదారుల బృందాలు', 'FPG', null, 70, '{person}',
   '[{"type": "fpo", "link_kind": "member_of"}]', '{village,mandal}', null, '{}',
   '{name_te,formed_on,geo_lowest,parent}')
on conflict (code) do nothing;

-- Standard column comments of the district tables (DATABASE_DESIGN §2).
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['inst.institutions', 'inst.institution_links', 'inst.registrations', 'inst.shg_details', 'inst.fpo_details'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id.'),
          ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted (deleted = soft-deleted, e.g. by an import rollback).'),
          ('trust_level', 'Trust ladder (ADR-08): reported until a holder of inst.institution.verify verifies it; a later change sends it back to reported.'),
          ('data_class', 'Data classification (internal: staff only; SHGs and VOs appear publicly only as aggregates).'),
          ('source_system', 'Origin of the row: portal, or the exchange.external_systems code of the import that created it.'),
          ('source_record_id', 'Id in the source system (<type>:<official code> for imported institutions).'),
          ('import_batch_id', 'Data Exchange batch that last wrote the row (exchange.import_batches.id).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for system processes.'),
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
