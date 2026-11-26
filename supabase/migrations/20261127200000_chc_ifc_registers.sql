-- Modules: chc + ifc · Custom Hiring Centres and Integrated Farming Clusters, slice 1 (DATABASE_DESIGN §14.4.1, §14.5.1).
-- District-owned registers with the standard columns (§2), verification on the trust ladder (reported -> verified,
-- ADR-08) and RLS through authz.can. Pilot depth is counts (OPEN_DECISIONS #10): no household or member records, no
-- phone, Aadhaar or bank numbers. The schemas are NOT exposed through the API: staff use the security-invoker
-- portal.chc_* / portal.ifc_* functions (next migration, ADR-22).
-- Columns that will reference inst.institutions and proj.units are nullable uuids WITHOUT a foreign key until those
-- modules are merged (OPEN_DECISIONS #70); the foreign keys are added later, additively.

create schema if not exists chc;
create schema if not exists ifc;

comment on schema chc is 'Custom Hiring Centres (DATABASE_DESIGN §14.4): centres, equipment, rate cards, the staff-entered hire log and maintenance. Not exposed through the API: staff use portal.chc_* functions.';
comment on schema ifc is 'Integrated Farming Clusters and Livelihood Service Centres (DATABASE_DESIGN §14.5): clusters, areas, quarterly action plan, achievements, LSCs and the LSC service log. Not exposed through the API: staff use portal.ifc_* functions.';

-- ---------------------------------------------------------------------------------------------
-- Shared trust guard (core): reported -> verified with separation of duties; any edit goes back to reported.
-- Args: tg_argv[0] update permission, tg_argv[1] verify permission, tg_argv[2] comma list of extra ignored columns.
-- ---------------------------------------------------------------------------------------------
create function core.tg_trust_verify_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_update  text := tg_argv[0];
  v_verify  text := tg_argv[1];
  v_ignore  text[] := array['trust_level', 'verified_by', 'verified_at', 'geo_path', 'created_at', 'created_by',
                            'updated_at', 'updated_by', 'row_version']
                      || coalesce(string_to_array(nullif(tg_argv[2], ''), ','), '{}'::text[]);
  v_changed boolean;
begin
  if v_uid is null then
    return new; -- system processes (imports, cascades without a session) manage trust themselves
  end if;
  if tg_op = 'INSERT' then
    if new.trust_level is distinct from 'reported'::core.trust_level then
      raise exception using errcode = '42501', message = 'trust: a new entry starts as reported';
    end if;
    new.verified_by := null;
    new.verified_at := null;
    return new;
  end if;

  v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
  if v_changed and not authz.can(v_update, new.district_id, new.geo_path) then
    raise exception using errcode = '42501', message = format('trust: changing this entry needs %s', v_update);
  end if;

  if new.trust_level is distinct from old.trust_level and new.trust_level = 'verified' then
    if v_changed then
      raise exception using errcode = '22023', message = 'trust: an entry is verified as it is (no other change in the same step)';
    end if;
    if not authz.can(v_verify, new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = format('trust: verifying needs %s', v_verify);
    end if;
    if old.trust_level <> 'reported' then
      raise exception using errcode = '22023', message = 'trust: only a reported entry can be verified';
    end if;
    if coalesce(old.updated_by, old.created_by) = v_uid then
      raise exception using errcode = '42501', message = 'trust: you cannot verify an entry you entered or last changed';
    end if;
    new.verified_by := v_uid;
    new.verified_at := now();
  elsif v_changed then
    -- An edit (or removal) of any entry makes it the editor's report again; an earlier verification no longer applies.
    new.trust_level := 'reported';
    new.verified_by := null;
    new.verified_at := null;
  else
    if new.trust_level is distinct from old.trust_level then
      raise exception using errcode = '42501', message = 'trust: the trust level changes only by verifying';
    end if;
    new.verified_by := old.verified_by;
    new.verified_at := old.verified_at;
  end if;
  return new;
end;
$$;

comment on function core.tg_trust_verify_guard() is 'BEFORE INSERT/UPDATE guard for registers on the trust ladder (ADR-08; DATABASE_DESIGN §14.4.1). Args: update permission, verify permission, extra ignored columns. Users insert reported rows; edits need the update permission and put the row back to reported; verified needs the verify permission, no other change and a different user than the last editor; verified_by/at come from the session only. No session user = not restricted.';
revoke execute on function core.tg_trust_verify_guard() from public;

-- ---------------------------------------------------------------------------------------------
-- chc.centres
-- ---------------------------------------------------------------------------------------------
create table chc.centres (
  id                        uuid primary key default gen_random_uuid(),
  district_id               uuid not null references core.districts (id),
  geo_unit_id               uuid not null references geo.geo_units (id),
  geo_path                  extensions.ltree,
  name_en                   text not null check (length(btrim(name_en)) between 1 and 200),
  name_te                   text check (name_te is null or length(name_te) <= 200),
  managed_by_kind           text check (managed_by_kind is null or managed_by_kind in ('fpo', 'vo', 'ms', 'other')),
  managed_by_institution_id uuid,
  opened_on                 date,
  committee_formed_on       date,
  committee_size            smallint check (committee_size is null or committee_size between 0 and 100),
  committee_note            text check (committee_note is null or length(committee_note) <= 500),
  status                    text not null default 'operational'
                            check (status in ('proposed', 'operational', 'not_operational', 'closed')),
  notes                     text check (notes is null or length(notes) <= 2000),
  verified_by               uuid references auth.users (id) on delete set null,
  verified_at               timestamptz,
  record_status             text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level               core.trust_level not null default 'reported',
  data_class                core.data_class not null default 'internal',
  source_system             text not null default 'portal',
  source_record_id          text,
  import_batch_id           uuid,
  created_at                timestamptz not null default now(),
  created_by                uuid references auth.users (id) on delete set null,
  updated_at                timestamptz not null default now(),
  updated_by                uuid references auth.users (id) on delete set null,
  row_version               integer not null default 1,
  deleted_at                timestamptz,
  constraint centres_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table chc.centres is 'Custom Hiring Centres of a district (DATABASE_DESIGN §14.4.1): name, LGD location, who manages it, opened on, committee (counts only) and status. Closed by status, never deleted.';
comment on column chc.centres.geo_unit_id is 'Location: a current LGD mandal or village of the district (required). Drives RLS through geo_path.';
comment on column chc.centres.name_en is 'Centre name in English (required).';
comment on column chc.centres.name_te is 'Centre name in Telugu.';
comment on column chc.centres.managed_by_kind is 'Kind of institution that runs the centre: fpo | vo | ms | other.';
comment on column chc.centres.managed_by_institution_id is 'The FPO / VO / MS that runs the centre (inst.institutions.id). No foreign key until the Institution Registry is merged (OPEN_DECISIONS #70); null = not linked yet.';
comment on column chc.centres.opened_on is 'Date the centre started operating.';
comment on column chc.centres.committee_formed_on is 'Date the CHC committee was formed.';
comment on column chc.centres.committee_size is 'Number of committee members (a count; no member names in slice 1, OPEN_DECISIONS #10).';
comment on column chc.centres.committee_note is 'Committee reference, e.g. the resolution that formed it.';
comment on column chc.centres.status is 'proposed | operational | not_operational | closed.';
comment on column chc.centres.notes is 'Free notes for staff.';
comment on column chc.centres.verified_by is 'auth.users id that verified the entry (set by trigger from the session).';
comment on column chc.centres.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create index centres_district_idx on chc.centres (district_id);
create index centres_geo_path_gist on chc.centres using gist (geo_path);
create unique index centres_source_idx on chc.centres (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- chc child tables (district and geography copied from the centre)
-- ---------------------------------------------------------------------------------------------
create table chc.equipment (
  id                 uuid primary key default gen_random_uuid(),
  centre_id          uuid not null references chc.centres (id),
  district_id        uuid not null references core.districts (id),
  geo_unit_id        uuid references geo.geo_units (id),
  geo_path           extensions.ltree,
  equipment_type     text not null check (equipment_type ~ '^[a-z][a-z0-9_]{1,39}$'),
  label              text not null check (length(btrim(label)) between 1 and 120),
  make               text check (make is null or length(make) <= 120),
  model              text check (model is null or length(model) <= 120),
  specification      text check (specification is null or length(specification) <= 500),
  registration_no    text check (registration_no is null or length(registration_no) <= 30),
  purchase_value     numeric(14, 2) check (purchase_value is null or purchase_value >= 0),
  purchased_on       date,
  condition          text check (condition is null or condition in ('new', 'good', 'fair', 'poor')),
  is_working         boolean not null default true,
  not_working_reason text check (not_working_reason is null or not_working_reason ~ '^[a-z][a-z0-9_]{1,39}$'),
  not_working_note   text check (not_working_note is null or length(not_working_note) <= 500),
  unit_id            uuid,
  verified_by        uuid references auth.users (id) on delete set null,
  verified_at        timestamptz,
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
  constraint equipment_reason_when_not_working check (is_working or not_working_reason is not null),
  constraint equipment_no_reason_when_working check (not is_working or (not_working_reason is null and not_working_note is null)),
  constraint equipment_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table chc.equipment is 'Every implement of a centre, tractors included: type, label, make, specification, purchase value, condition and working / not working with a reason (DATABASE_DESIGN §14.4.1). No photo in slice 1.';
comment on column chc.equipment.centre_id is 'The centre that holds the implement (fixed after insert).';
comment on column chc.equipment.equipment_type is 'Equipment type key (platform vocabulary in packages/db/src/chc.ts until the category registry, OPEN_DECISIONS #71).';
comment on column chc.equipment.label is 'How staff tell implements apart, e.g. "Tractor 1".';
comment on column chc.equipment.make is 'Manufacturer.';
comment on column chc.equipment.model is 'Model.';
comment on column chc.equipment.specification is 'Specification, e.g. horsepower or working width.';
comment on column chc.equipment.registration_no is 'Vehicle registration number (tractors, trailers); not personal data.';
comment on column chc.equipment.purchase_value is 'Purchase value in rupees.';
comment on column chc.equipment.purchased_on is 'Purchase or handover date.';
comment on column chc.equipment.condition is 'new | good | fair | poor.';
comment on column chc.equipment.is_working is 'True = working; false = not working (a reason is then required).';
comment on column chc.equipment.not_working_reason is 'Why it is not working (vocabulary key, e.g. repair_pending); required when not working, null when working.';
comment on column chc.equipment.not_working_note is 'Details of the reason.';
comment on column chc.equipment.unit_id is 'proj.units id when the implement is a counted project unit. No foreign key until the project spine exists (OPEN_DECISIONS #70).';
comment on column chc.equipment.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column chc.equipment.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table chc.rate_cards (
  id               uuid primary key default gen_random_uuid(),
  centre_id        uuid not null references chc.centres (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  equipment_type   text not null check (equipment_type ~ '^[a-z][a-z0-9_]{1,39}$'),
  charge_unit      text not null check (charge_unit in ('hour', 'acre', 'day', 'trip')),
  rate             numeric(12, 2) not null check (rate > 0),
  market_rate      numeric(12, 2) check (market_rate is null or market_rate >= 0),
  effective_from   date not null,
  effective_to     date,
  approved_note    text check (approved_note is null or length(approved_note) <= 300),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint rate_cards_period check (effective_to is null or effective_to >= effective_from),
  constraint rate_cards_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table chc.rate_cards is 'Committee / BoD-approved hire rate per equipment type and unit (hour, acre, day, trip) with effective dates and the local market rate for comparison (DATABASE_DESIGN §14.4.1).';
comment on column chc.rate_cards.centre_id is 'The centre the rate applies to (fixed after insert).';
comment on column chc.rate_cards.equipment_type is 'Equipment type key the rate is for.';
comment on column chc.rate_cards.charge_unit is 'Unit the rate is charged per: hour | acre | day | trip.';
comment on column chc.rate_cards.rate is 'Rate in rupees per charge unit.';
comment on column chc.rate_cards.market_rate is 'Local market rate in rupees per charge unit, for comparison.';
comment on column chc.rate_cards.effective_from is 'First day the rate applies.';
comment on column chc.rate_cards.effective_to is 'Last day the rate applies; null = until replaced.';
comment on column chc.rate_cards.approved_note is 'Approval reference, e.g. the committee or BoD resolution number and date.';
comment on column chc.rate_cards.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column chc.rate_cards.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table chc.bookings (
  id                   uuid primary key default gen_random_uuid(),
  centre_id            uuid not null references chc.centres (id),
  equipment_id         uuid not null references chc.equipment (id),
  district_id          uuid not null references core.districts (id),
  geo_unit_id          uuid references geo.geo_units (id),
  geo_path             extensions.ltree,
  hire_date            date not null,
  quantity             numeric(10, 2) not null check (quantity > 0),
  charge_unit          text not null check (charge_unit in ('hour', 'acre', 'day', 'trip')),
  rate                 numeric(12, 2) check (rate is null or rate >= 0),
  charges              numeric(14, 2) not null check (charges >= 0),
  amount_received      numeric(14, 2) not null default 0 check (amount_received >= 0),
  requester_name       text check (requester_name is null or length(requester_name) <= 120),
  requester_village_id uuid references geo.geo_units (id),
  status               text not null default 'completed' check (status in ('completed', 'cancelled')),
  notes                text check (notes is null or length(notes) <= 1000),
  verified_by          uuid references auth.users (id) on delete set null,
  verified_at          timestamptz,
  record_status        text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level          core.trust_level not null default 'reported',
  data_class           core.data_class not null default 'restricted',
  source_system        text not null default 'portal',
  source_record_id     text,
  import_batch_id      uuid,
  created_at           timestamptz not null default now(),
  created_by           uuid references auth.users (id) on delete set null,
  updated_at           timestamptz not null default now(),
  updated_by           uuid references auth.users (id) on delete set null,
  row_version          integer not null default 1,
  deleted_at           timestamptz,
  constraint bookings_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table chc.bookings is 'Hire log of a centre, entered by staff (DATABASE_DESIGN §14.4.1): date, implement, hours/acres/days/trips, charges and the amount received. The hirer is recorded minimally (name and village; no phone). Public booking requests come in a later slice.';
comment on column chc.bookings.centre_id is 'The centre (fixed after insert).';
comment on column chc.bookings.equipment_id is 'The implement hired; must belong to the same centre.';
comment on column chc.bookings.hire_date is 'Date of the hire (not in the future).';
comment on column chc.bookings.quantity is 'How much was hired, in charge_unit.';
comment on column chc.bookings.charge_unit is 'hour | acre | day | trip.';
comment on column chc.bookings.rate is 'Rate applied in rupees per charge unit.';
comment on column chc.bookings.charges is 'Amount billed in rupees (quantity x rate when not entered).';
comment on column chc.bookings.amount_received is 'Amount collected in rupees: the centre''s revenue from this hire.';
comment on column chc.bookings.requester_name is 'Name of the hirer as recorded (optional; personal data, redacted in the audit log; data_class restricted).';
comment on column chc.bookings.requester_village_id is 'LGD village of the hirer (optional), in the same district.';
comment on column chc.bookings.status is 'completed | cancelled (request and confirmation states arrive with public booking requests).';
comment on column chc.bookings.notes is 'Free notes for staff.';
comment on column chc.bookings.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column chc.bookings.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table chc.maintenance (
  id               uuid primary key default gen_random_uuid(),
  centre_id        uuid not null references chc.centres (id),
  equipment_id     uuid not null references chc.equipment (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('service', 'repair')),
  started_on       date not null,
  completed_on     date,
  downtime_days    numeric(6, 1) check (downtime_days is null or downtime_days >= 0),
  cost             numeric(14, 2) check (cost is null or cost >= 0),
  description      text not null check (length(btrim(description)) between 1 and 1000),
  done_by          text check (done_by is null or length(done_by) <= 200),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint maintenance_period check (completed_on is null or completed_on >= started_on),
  constraint maintenance_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table chc.maintenance is 'Service and repair log per implement, with cost and downtime (DATABASE_DESIGN §14.4.1).';
comment on column chc.maintenance.centre_id is 'The centre (fixed after insert).';
comment on column chc.maintenance.equipment_id is 'The implement serviced or repaired; must belong to the same centre.';
comment on column chc.maintenance.kind is 'service | repair.';
comment on column chc.maintenance.started_on is 'Day the implement went out of use for the work.';
comment on column chc.maintenance.completed_on is 'Day it was back in use; null = still in the workshop.';
comment on column chc.maintenance.downtime_days is 'Days out of use (completed_on - started_on when not entered).';
comment on column chc.maintenance.cost is 'Cost in rupees.';
comment on column chc.maintenance.description is 'What was done.';
comment on column chc.maintenance.done_by is 'Workshop or mechanic business that did the work (no personal phone numbers).';
comment on column chc.maintenance.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column chc.maintenance.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create index equipment_district_idx on chc.equipment (district_id);
create index equipment_geo_path_gist on chc.equipment using gist (geo_path);
create index equipment_centre_idx on chc.equipment (centre_id);
create unique index equipment_source_idx on chc.equipment (source_system, source_record_id) where source_record_id is not null;
create index rate_cards_district_idx on chc.rate_cards (district_id);
create index rate_cards_geo_path_gist on chc.rate_cards using gist (geo_path);
create index rate_cards_centre_idx on chc.rate_cards (centre_id);
create unique index rate_cards_source_idx on chc.rate_cards (source_system, source_record_id) where source_record_id is not null;
create index bookings_district_idx on chc.bookings (district_id);
create index bookings_geo_path_gist on chc.bookings using gist (geo_path);
create index bookings_centre_date_idx on chc.bookings (centre_id, hire_date);
create index bookings_equipment_idx on chc.bookings (equipment_id);
create unique index bookings_source_idx on chc.bookings (source_system, source_record_id) where source_record_id is not null;
create index maintenance_district_idx on chc.maintenance (district_id);
create index maintenance_geo_path_gist on chc.maintenance using gist (geo_path);
create index maintenance_centre_idx on chc.maintenance (centre_id);
create index maintenance_equipment_idx on chc.maintenance (equipment_id);
create unique index maintenance_source_idx on chc.maintenance (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- chc helpers: child rows inherit the centre's district and geography; a moved centre moves its rows.
-- ---------------------------------------------------------------------------------------------
create function chc.tg_inherit_centre()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_centre    chc.centres%rowtype;
  v_equipment uuid := (to_jsonb(new) ->> 'equipment_id')::uuid;
begin
  if tg_op = 'UPDATE' and new.centre_id is distinct from old.centre_id then
    raise exception using errcode = '42501', message = 'chc: the centre of an entry is fixed';
  end if;
  select * into v_centre from chc.centres c where c.id = new.centre_id;
  if not found then
    raise exception using errcode = '23503', message = 'chc: centre not found';
  end if;
  if v_equipment is not null and not exists (
       select 1 from chc.equipment e where e.id = v_equipment and e.centre_id = new.centre_id) then
    raise exception using errcode = '23514', message = 'chc: the implement belongs to another centre';
  end if;
  new.district_id := v_centre.district_id;
  new.geo_unit_id := v_centre.geo_unit_id;
  return new;
end;
$$;

comment on function chc.tg_inherit_centre() is 'BEFORE INSERT/UPDATE on chc child tables: the centre is fixed; district and geography are copied from it (RLS follows the centre); an implement referenced by a hire or maintenance entry must belong to the same centre.';
revoke execute on function chc.tg_inherit_centre() from public;

create function chc.tg_centre_cascade()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.geo_unit_id is distinct from old.geo_unit_id then
    update chc.equipment set geo_unit_id = new.geo_unit_id where centre_id = new.id;
    update chc.rate_cards set geo_unit_id = new.geo_unit_id where centre_id = new.id;
    update chc.bookings set geo_unit_id = new.geo_unit_id where centre_id = new.id;
    update chc.maintenance set geo_unit_id = new.geo_unit_id where centre_id = new.id;
  end if;
  return null;
end;
$$;

comment on function chc.tg_centre_cascade() is 'AFTER UPDATE on chc.centres: when a centre moves to another place, its child rows follow (geography and RLS stay with the centre).';
revoke execute on function chc.tg_centre_cascade() from public;

-- ---------------------------------------------------------------------------------------------
-- ifc.clusters and child tables
-- ---------------------------------------------------------------------------------------------
create table ifc.clusters (
  id                        uuid primary key default gen_random_uuid(),
  district_id               uuid not null references core.districts (id),
  geo_unit_id               uuid not null references geo.geo_units (id),
  geo_path                  extensions.ltree,
  cluster_code              text not null check (cluster_code ~ '^[A-Za-z0-9][A-Za-z0-9/_.-]{0,39}$'),
  name_en                   text not null check (length(btrim(name_en)) between 1 and 200),
  name_te                   text check (name_te is null or length(name_te) <= 200),
  phase                     text not null check (phase in ('I', 'II')),
  linked_fpo_institution_id uuid,
  target_households         integer check (target_households is null or target_households between 0 and 100000),
  covered_households        integer check (covered_households is null or covered_households between 0 and 100000),
  covered_as_of             date,
  covered_source            text check (covered_source is null or length(covered_source) <= 300),
  notes                     text check (notes is null or length(notes) <= 2000),
  verified_by               uuid references auth.users (id) on delete set null,
  verified_at               timestamptz,
  record_status             text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level               core.trust_level not null default 'reported',
  data_class                core.data_class not null default 'internal',
  source_system             text not null default 'portal',
  source_record_id          text,
  import_batch_id           uuid,
  created_at                timestamptz not null default now(),
  created_by                uuid references auth.users (id) on delete set null,
  updated_at                timestamptz not null default now(),
  updated_by                uuid references auth.users (id) on delete set null,
  row_version               integer not null default 1,
  deleted_at                timestamptz,
  constraint clusters_covered_dated check (covered_households is null or (covered_as_of is not null and covered_source is not null)),
  constraint clusters_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.clusters is 'Integrated Farming Clusters of a district (DATABASE_DESIGN §14.5.1): code, phase, primary mandal, linked FPO, target households and a covered-households COUNT with its as-of date and source (no household records, OPEN_DECISIONS #10).';
comment on column ifc.clusters.geo_unit_id is 'Primary LGD mandal of the cluster (required); RLS of the cluster and its rows follows it. Further mandals and villages are ifc.cluster_areas rows.';
comment on column ifc.clusters.cluster_code is 'Cluster code as used by SERP / the district, unique per district among live rows.';
comment on column ifc.clusters.name_en is 'Cluster name in English (required).';
comment on column ifc.clusters.name_te is 'Cluster name in Telugu.';
comment on column ifc.clusters.phase is 'I | II.';
comment on column ifc.clusters.linked_fpo_institution_id is 'The FPO linked to the cluster (inst.institutions.id). No foreign key until the Institution Registry is merged (OPEN_DECISIONS #70); null = not linked yet.';
comment on column ifc.clusters.target_households is 'Target number of households.';
comment on column ifc.clusters.covered_households is 'Number of households covered (a count, not records).';
comment on column ifc.clusters.covered_as_of is 'Date the covered count refers to (required with the count).';
comment on column ifc.clusters.covered_source is 'Where the covered count comes from (required with the count).';
comment on column ifc.clusters.notes is 'Free notes for staff.';
comment on column ifc.clusters.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.clusters.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create index clusters_district_idx on ifc.clusters (district_id);
create index clusters_geo_path_gist on ifc.clusters using gist (geo_path);
create unique index clusters_code_idx on ifc.clusters (district_id, upper(cluster_code)) where deleted_at is null;
create unique index clusters_source_idx on ifc.clusters (source_system, source_record_id) where source_record_id is not null;

create table ifc.cluster_areas (
  id               uuid primary key default gen_random_uuid(),
  cluster_id       uuid not null references ifc.clusters (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  area_unit_id     uuid not null references geo.geo_units (id),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint cluster_areas_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.cluster_areas is 'Further LGD mandals and the villages a cluster covers (DATABASE_DESIGN §14.5.1). District and geography (for RLS) come from the cluster; the covered unit is area_unit_id.';
comment on column ifc.cluster_areas.cluster_id is 'The cluster (fixed after insert).';
comment on column ifc.cluster_areas.area_unit_id is 'A current LGD mandal or village of the same district covered by the cluster; unique per cluster among live rows.';
comment on column ifc.cluster_areas.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.cluster_areas.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table ifc.plan_lines (
  id               uuid primary key default gen_random_uuid(),
  cluster_id       uuid not null references ifc.clusters (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  activity_en      text not null check (length(btrim(activity_en)) between 1 and 200),
  activity_te      text check (activity_te is null or length(activity_te) <= 200),
  category         text not null check (category ~ '^[a-z][a-z0-9_]{1,39}$'),
  funding_source   text check (funding_source is null or length(funding_source) <= 200),
  period_month     date not null check (extract(day from period_month) = 1),
  target_value     numeric(12, 2) not null check (target_value >= 0),
  target_unit      text not null check (target_unit in ('households', 'number', 'acres', 'tonnes')),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint plan_lines_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.plan_lines is 'Quarterly action plan of a cluster: one row per activity x month x funding source with its target (DATABASE_DESIGN §14.5.1).';
comment on column ifc.plan_lines.cluster_id is 'The cluster (fixed after insert).';
comment on column ifc.plan_lines.activity_en is 'Activity in English as written in the plan.';
comment on column ifc.plan_lines.activity_te is 'Activity in Telugu.';
comment on column ifc.plan_lines.category is 'Activity category key (agri, livestock, fishery, production, marketing, service, trading, other; vocabulary in packages/db until the category registry, OPEN_DECISIONS #71).';
comment on column ifc.plan_lines.funding_source is 'Funding source as written in the plan (text until proj.programmes exists, OPEN_DECISIONS #74).';
comment on column ifc.plan_lines.period_month is 'Month of the target (first day of the month).';
comment on column ifc.plan_lines.target_value is 'Target for the month in target_unit.';
comment on column ifc.plan_lines.target_unit is 'households | number | acres | tonnes.';
comment on column ifc.plan_lines.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.plan_lines.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table ifc.achievements (
  id               uuid primary key default gen_random_uuid(),
  plan_line_id     uuid not null references ifc.plan_lines (id),
  cluster_id       uuid not null references ifc.clusters (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  achieved_on      date not null,
  value            numeric(12, 2) not null check (value > 0),
  source_note      text not null check (length(btrim(source_note)) between 1 and 300),
  notes            text check (notes is null or length(notes) <= 1000),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint achievements_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.achievements is 'Achievement entries against a plan line, each with its source and trust level (DATABASE_DESIGN §14.5.1). Counts, never household records.';
comment on column ifc.achievements.plan_line_id is 'The plan line achieved against (fixed after insert).';
comment on column ifc.achievements.cluster_id is 'The cluster of the plan line (copied by trigger).';
comment on column ifc.achievements.achieved_on is 'Date of the achievement (not in the future).';
comment on column ifc.achievements.value is 'Amount achieved in the plan line''s unit.';
comment on column ifc.achievements.source_note is 'Where the figure comes from, e.g. the CRP monthly report (required).';
comment on column ifc.achievements.notes is 'Free notes for staff.';
comment on column ifc.achievements.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.achievements.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table ifc.lscs (
  id               uuid primary key default gen_random_uuid(),
  cluster_id       uuid not null references ifc.clusters (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  name_en          text not null check (length(btrim(name_en)) between 1 and 200),
  name_te          text check (name_te is null or length(name_te) <= 200),
  status           text not null default 'not_started' check (status in ('not_started', 'premises_identified', 'operational')),
  services         text[] not null default '{}'::text[],
  location_unit_id uuid references geo.geo_units (id),
  location_note    text check (location_note is null or length(location_note) <= 300),
  opened_on        date,
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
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
  constraint lscs_opened_when_operational check (status <> 'operational' or opened_on is not null),
  constraint lscs_services_keys check (array_to_string(services, ',') ~ '^([a-z][a-z0-9_]{1,39}(,[a-z][a-z0-9_]{1,39})*)?$'),
  constraint lscs_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.lscs is 'Livelihood Service Centre of a cluster (one live LSC per cluster): status, services offered and location (DATABASE_DESIGN §14.5.1).';
comment on column ifc.lscs.cluster_id is 'The cluster (fixed after insert); one live LSC per cluster.';
comment on column ifc.lscs.name_en is 'LSC name in English (required).';
comment on column ifc.lscs.name_te is 'LSC name in Telugu.';
comment on column ifc.lscs.status is 'not_started | premises_identified | operational.';
comment on column ifc.lscs.services is 'Service keys offered (inputs, chc_booking, advisory, aggregation, market_linkage).';
comment on column ifc.lscs.location_unit_id is 'LGD mandal or village where the LSC is (same district).';
comment on column ifc.lscs.location_note is 'Premises, e.g. the building used.';
comment on column ifc.lscs.opened_on is 'Date the LSC became operational (required when operational).';
comment on column ifc.lscs.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.lscs.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create table ifc.lsc_services (
  id                uuid primary key default gen_random_uuid(),
  lsc_id            uuid not null references ifc.lscs (id),
  cluster_id        uuid not null references ifc.clusters (id),
  district_id       uuid not null references core.districts (id),
  geo_unit_id       uuid references geo.geo_units (id),
  geo_path          extensions.ltree,
  service           text not null check (service ~ '^[a-z][a-z0-9_]{1,39}$'),
  served_on         date not null,
  households_served integer check (households_served is null or households_served between 0 and 100000),
  value_inr         numeric(14, 2) check (value_inr is null or value_inr >= 0),
  description       text check (description is null or length(description) <= 1000),
  verified_by       uuid references auth.users (id) on delete set null,
  verified_at       timestamptz,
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
  deleted_at        timestamptz,
  constraint lsc_services_verified_stamped check (trust_level <> 'verified' or verified_at is not null)
);

comment on table ifc.lsc_services is 'Service log of an LSC: service, date, households served (a count) and value (DATABASE_DESIGN §14.5.1).';
comment on column ifc.lsc_services.lsc_id is 'The LSC (fixed after insert).';
comment on column ifc.lsc_services.cluster_id is 'The cluster of the LSC (copied by trigger).';
comment on column ifc.lsc_services.service is 'Service key (inputs, chc_booking, advisory, aggregation, market_linkage).';
comment on column ifc.lsc_services.served_on is 'Date of the service (not in the future).';
comment on column ifc.lsc_services.households_served is 'Number of households served (a count).';
comment on column ifc.lsc_services.value_inr is 'Value in rupees (e.g. inputs supplied), optional.';
comment on column ifc.lsc_services.description is 'What was provided.';
comment on column ifc.lsc_services.verified_by is 'auth.users id that verified the entry (set by trigger).';
comment on column ifc.lsc_services.verified_at is 'When the entry was verified (set by trigger); cleared by any later edit.';

create index cluster_areas_district_idx on ifc.cluster_areas (district_id);
create index cluster_areas_geo_path_gist on ifc.cluster_areas using gist (geo_path);
create unique index cluster_areas_unit_idx on ifc.cluster_areas (cluster_id, area_unit_id) where deleted_at is null;
create unique index cluster_areas_source_idx on ifc.cluster_areas (source_system, source_record_id) where source_record_id is not null;
create index plan_lines_district_idx on ifc.plan_lines (district_id);
create index plan_lines_geo_path_gist on ifc.plan_lines using gist (geo_path);
create index plan_lines_cluster_month_idx on ifc.plan_lines (cluster_id, period_month);
create unique index plan_lines_unique_idx on ifc.plan_lines (cluster_id, lower(activity_en), period_month, lower(coalesce(funding_source, '')))
  where deleted_at is null;
create unique index plan_lines_source_idx on ifc.plan_lines (source_system, source_record_id) where source_record_id is not null;
create index achievements_district_idx on ifc.achievements (district_id);
create index achievements_geo_path_gist on ifc.achievements using gist (geo_path);
create index achievements_plan_line_idx on ifc.achievements (plan_line_id);
create index achievements_cluster_idx on ifc.achievements (cluster_id);
create unique index achievements_source_idx on ifc.achievements (source_system, source_record_id) where source_record_id is not null;
create index lscs_district_idx on ifc.lscs (district_id);
create index lscs_geo_path_gist on ifc.lscs using gist (geo_path);
create unique index lscs_cluster_idx on ifc.lscs (cluster_id) where deleted_at is null;
create unique index lscs_source_idx on ifc.lscs (source_system, source_record_id) where source_record_id is not null;
create index lsc_services_district_idx on ifc.lsc_services (district_id);
create index lsc_services_geo_path_gist on ifc.lsc_services using gist (geo_path);
create index lsc_services_lsc_idx on ifc.lsc_services (lsc_id, served_on);
create unique index lsc_services_source_idx on ifc.lsc_services (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- ifc helpers
-- ---------------------------------------------------------------------------------------------
create function ifc.tg_inherit_cluster()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cluster ifc.clusters%rowtype;
  v_parent  uuid;
begin
  if tg_table_name = 'achievements' then
    if tg_op = 'UPDATE' and new.plan_line_id is distinct from old.plan_line_id then
      raise exception using errcode = '42501', message = 'ifc: the plan line of an achievement is fixed';
    end if;
    select p.cluster_id into v_parent from ifc.plan_lines p where p.id = new.plan_line_id;
    if v_parent is null then
      raise exception using errcode = '23503', message = 'ifc: plan line not found';
    end if;
    new.cluster_id := v_parent;
  elsif tg_table_name = 'lsc_services' then
    if tg_op = 'UPDATE' and new.lsc_id is distinct from old.lsc_id then
      raise exception using errcode = '42501', message = 'ifc: the LSC of a service entry is fixed';
    end if;
    select l.cluster_id into v_parent from ifc.lscs l where l.id = new.lsc_id;
    if v_parent is null then
      raise exception using errcode = '23503', message = 'ifc: LSC not found';
    end if;
    new.cluster_id := v_parent;
  elsif tg_op = 'UPDATE' and new.cluster_id is distinct from old.cluster_id then
    raise exception using errcode = '42501', message = 'ifc: the cluster of an entry is fixed';
  end if;

  select * into v_cluster from ifc.clusters c where c.id = new.cluster_id;
  if not found then
    raise exception using errcode = '23503', message = 'ifc: cluster not found';
  end if;
  new.district_id := v_cluster.district_id;
  new.geo_unit_id := v_cluster.geo_unit_id;
  return new;
end;
$$;

comment on function ifc.tg_inherit_cluster() is 'BEFORE INSERT/UPDATE on ifc child tables: the parent (cluster, plan line or LSC) is fixed; cluster, district and geography are copied from it, so RLS follows the cluster''s primary mandal.';
revoke execute on function ifc.tg_inherit_cluster() from public;

create function ifc.tg_cluster_cascade()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.geo_unit_id is distinct from old.geo_unit_id then
    update ifc.cluster_areas set geo_unit_id = new.geo_unit_id where cluster_id = new.id;
    update ifc.plan_lines set geo_unit_id = new.geo_unit_id where cluster_id = new.id;
    update ifc.achievements set geo_unit_id = new.geo_unit_id where cluster_id = new.id;
    update ifc.lscs set geo_unit_id = new.geo_unit_id where cluster_id = new.id;
    update ifc.lsc_services set geo_unit_id = new.geo_unit_id where cluster_id = new.id;
  end if;
  return null;
end;
$$;

comment on function ifc.tg_cluster_cascade() is 'AFTER UPDATE on ifc.clusters: when the primary mandal changes, every row of the cluster follows (geography and RLS stay with the cluster).';
revoke execute on function ifc.tg_cluster_cascade() from public;

-- ---------------------------------------------------------------------------------------------
-- Triggers (names order the BEFORE triggers: inherit, geography, trust, housekeeping; audit after).
-- Child tables ignore geo_unit_id in the trust guard: it only follows the parent.
-- ---------------------------------------------------------------------------------------------
create trigger centres_05_geo_path before insert or update on chc.centres for each row execute function geo.tg_set_geo_path();
create trigger centres_10_trust before insert or update on chc.centres for each row execute function core.tg_trust_verify_guard('chc.centre.update', 'chc.centre.verify', '');
create trigger centres_20_housekeeping before insert or update on chc.centres for each row execute function core.tg_row_housekeeping();
create trigger centres_80_cascade after update on chc.centres for each row execute function chc.tg_centre_cascade();
create trigger centres_90_audit after insert or update or delete on chc.centres for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger equipment_03_inherit before insert or update on chc.equipment for each row execute function chc.tg_inherit_centre();
create trigger equipment_05_geo_path before insert or update on chc.equipment for each row execute function geo.tg_set_geo_path();
create trigger equipment_10_trust before insert or update on chc.equipment for each row execute function core.tg_trust_verify_guard('chc.centre.update', 'chc.centre.verify', 'geo_unit_id');
create trigger equipment_20_housekeeping before insert or update on chc.equipment for each row execute function core.tg_row_housekeeping();
create trigger equipment_90_audit after insert or update or delete on chc.equipment for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger rate_cards_03_inherit before insert or update on chc.rate_cards for each row execute function chc.tg_inherit_centre();
create trigger rate_cards_05_geo_path before insert or update on chc.rate_cards for each row execute function geo.tg_set_geo_path();
create trigger rate_cards_10_trust before insert or update on chc.rate_cards for each row execute function core.tg_trust_verify_guard('chc.centre.update', 'chc.centre.verify', 'geo_unit_id');
create trigger rate_cards_20_housekeeping before insert or update on chc.rate_cards for each row execute function core.tg_row_housekeeping();
create trigger rate_cards_90_audit after insert or update or delete on chc.rate_cards for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger bookings_03_inherit before insert or update on chc.bookings for each row execute function chc.tg_inherit_centre();
create trigger bookings_05_geo_path before insert or update on chc.bookings for each row execute function geo.tg_set_geo_path();
create trigger bookings_10_trust before insert or update on chc.bookings for each row execute function core.tg_trust_verify_guard('chc.centre.update', 'chc.centre.verify', 'geo_unit_id');
create trigger bookings_20_housekeeping before insert or update on chc.bookings for each row execute function core.tg_row_housekeeping();
create trigger bookings_90_audit after insert or update or delete on chc.bookings for each row execute function audit.tg_row_change('id', 'district_id', 'requester_name');

create trigger maintenance_03_inherit before insert or update on chc.maintenance for each row execute function chc.tg_inherit_centre();
create trigger maintenance_05_geo_path before insert or update on chc.maintenance for each row execute function geo.tg_set_geo_path();
create trigger maintenance_10_trust before insert or update on chc.maintenance for each row execute function core.tg_trust_verify_guard('chc.centre.update', 'chc.centre.verify', 'geo_unit_id');
create trigger maintenance_20_housekeeping before insert or update on chc.maintenance for each row execute function core.tg_row_housekeeping();
create trigger maintenance_90_audit after insert or update or delete on chc.maintenance for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger clusters_05_geo_path before insert or update on ifc.clusters for each row execute function geo.tg_set_geo_path();
create trigger clusters_10_trust before insert or update on ifc.clusters for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', '');
create trigger clusters_20_housekeeping before insert or update on ifc.clusters for each row execute function core.tg_row_housekeeping();
create trigger clusters_80_cascade after update on ifc.clusters for each row execute function ifc.tg_cluster_cascade();
create trigger clusters_90_audit after insert or update or delete on ifc.clusters for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger cluster_areas_03_inherit before insert or update on ifc.cluster_areas for each row execute function ifc.tg_inherit_cluster();
create trigger cluster_areas_05_geo_path before insert or update on ifc.cluster_areas for each row execute function geo.tg_set_geo_path();
create trigger cluster_areas_10_trust before insert or update on ifc.cluster_areas for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', 'geo_unit_id');
create trigger cluster_areas_20_housekeeping before insert or update on ifc.cluster_areas for each row execute function core.tg_row_housekeeping();
create trigger cluster_areas_90_audit after insert or update or delete on ifc.cluster_areas for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger plan_lines_03_inherit before insert or update on ifc.plan_lines for each row execute function ifc.tg_inherit_cluster();
create trigger plan_lines_05_geo_path before insert or update on ifc.plan_lines for each row execute function geo.tg_set_geo_path();
create trigger plan_lines_10_trust before insert or update on ifc.plan_lines for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', 'geo_unit_id');
create trigger plan_lines_20_housekeeping before insert or update on ifc.plan_lines for each row execute function core.tg_row_housekeeping();
create trigger plan_lines_90_audit after insert or update or delete on ifc.plan_lines for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger achievements_03_inherit before insert or update on ifc.achievements for each row execute function ifc.tg_inherit_cluster();
create trigger achievements_05_geo_path before insert or update on ifc.achievements for each row execute function geo.tg_set_geo_path();
create trigger achievements_10_trust before insert or update on ifc.achievements for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', 'geo_unit_id,cluster_id');
create trigger achievements_20_housekeeping before insert or update on ifc.achievements for each row execute function core.tg_row_housekeeping();
create trigger achievements_90_audit after insert or update or delete on ifc.achievements for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger lscs_03_inherit before insert or update on ifc.lscs for each row execute function ifc.tg_inherit_cluster();
create trigger lscs_05_geo_path before insert or update on ifc.lscs for each row execute function geo.tg_set_geo_path();
create trigger lscs_10_trust before insert or update on ifc.lscs for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', 'geo_unit_id');
create trigger lscs_20_housekeeping before insert or update on ifc.lscs for each row execute function core.tg_row_housekeeping();
create trigger lscs_90_audit after insert or update or delete on ifc.lscs for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger lsc_services_03_inherit before insert or update on ifc.lsc_services for each row execute function ifc.tg_inherit_cluster();
create trigger lsc_services_05_geo_path before insert or update on ifc.lsc_services for each row execute function geo.tg_set_geo_path();
create trigger lsc_services_10_trust before insert or update on ifc.lsc_services for each row execute function core.tg_trust_verify_guard('ifc.cluster.update', 'ifc.cluster.verify', 'geo_unit_id,cluster_id');
create trigger lsc_services_20_housekeeping before insert or update on ifc.lsc_services for each row execute function core.tg_row_housekeeping();
create trigger lsc_services_90_audit after insert or update or delete on ifc.lsc_services for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security: read / create / update(+verify) through authz.can over district + geography.
-- No delete policies (soft delete, SECURITY_DESIGN §2.3). No anon access at all.
-- ---------------------------------------------------------------------------------------------
alter table chc.centres enable row level security;
alter table chc.equipment enable row level security;
alter table chc.rate_cards enable row level security;
alter table chc.bookings enable row level security;
alter table chc.maintenance enable row level security;
alter table ifc.clusters enable row level security;
alter table ifc.cluster_areas enable row level security;
alter table ifc.plan_lines enable row level security;
alter table ifc.achievements enable row level security;
alter table ifc.lscs enable row level security;
alter table ifc.lsc_services enable row level security;

create policy centres_select on chc.centres for select to authenticated
  using (authz.can('chc.centre.read', district_id, geo_path));
create policy centres_insert on chc.centres for insert to authenticated
  with check (authz.can('chc.centre.create', district_id, geo_path));
create policy centres_update on chc.centres for update to authenticated
  using (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path))
  with check (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path));

create policy equipment_select on chc.equipment for select to authenticated
  using (authz.can('chc.centre.read', district_id, geo_path));
create policy equipment_insert on chc.equipment for insert to authenticated
  with check (authz.can('chc.centre.update', district_id, geo_path));
create policy equipment_update on chc.equipment for update to authenticated
  using (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path))
  with check (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path));

create policy rate_cards_select on chc.rate_cards for select to authenticated
  using (authz.can('chc.centre.read', district_id, geo_path));
create policy rate_cards_insert on chc.rate_cards for insert to authenticated
  with check (authz.can('chc.centre.update', district_id, geo_path));
create policy rate_cards_update on chc.rate_cards for update to authenticated
  using (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path))
  with check (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path));

create policy bookings_select on chc.bookings for select to authenticated
  using (authz.can('chc.centre.read', district_id, geo_path));
create policy bookings_insert on chc.bookings for insert to authenticated
  with check (authz.can('chc.centre.update', district_id, geo_path));
create policy bookings_update on chc.bookings for update to authenticated
  using (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path))
  with check (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path));

create policy maintenance_select on chc.maintenance for select to authenticated
  using (authz.can('chc.centre.read', district_id, geo_path));
create policy maintenance_insert on chc.maintenance for insert to authenticated
  with check (authz.can('chc.centre.update', district_id, geo_path));
create policy maintenance_update on chc.maintenance for update to authenticated
  using (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path))
  with check (authz.can('chc.centre.update', district_id, geo_path) or authz.can('chc.centre.verify', district_id, geo_path));

create policy clusters_select on ifc.clusters for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy clusters_insert on ifc.clusters for insert to authenticated
  with check (authz.can('ifc.cluster.create', district_id, geo_path));
create policy clusters_update on ifc.clusters for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

create policy cluster_areas_select on ifc.cluster_areas for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy cluster_areas_insert on ifc.cluster_areas for insert to authenticated
  with check (authz.can('ifc.cluster.update', district_id, geo_path));
create policy cluster_areas_update on ifc.cluster_areas for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

create policy plan_lines_select on ifc.plan_lines for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy plan_lines_insert on ifc.plan_lines for insert to authenticated
  with check (authz.can('ifc.cluster.update', district_id, geo_path));
create policy plan_lines_update on ifc.plan_lines for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

create policy achievements_select on ifc.achievements for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy achievements_insert on ifc.achievements for insert to authenticated
  with check (authz.can('ifc.cluster.update', district_id, geo_path));
create policy achievements_update on ifc.achievements for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

create policy lscs_select on ifc.lscs for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy lscs_insert on ifc.lscs for insert to authenticated
  with check (authz.can('ifc.cluster.update', district_id, geo_path));
create policy lscs_update on ifc.lscs for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

create policy lsc_services_select on ifc.lsc_services for select to authenticated
  using (authz.can('ifc.cluster.read', district_id, geo_path));
create policy lsc_services_insert on ifc.lsc_services for insert to authenticated
  with check (authz.can('ifc.cluster.update', district_id, geo_path));
create policy lsc_services_update on ifc.lsc_services for update to authenticated
  using (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path))
  with check (authz.can('ifc.cluster.update', district_id, geo_path) or authz.can('ifc.cluster.verify', district_id, geo_path));

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in staff select/insert/update (no delete); anon nothing.
-- ---------------------------------------------------------------------------------------------
grant usage on schema chc, ifc to authenticated, service_role;
grant select, insert, update on chc.centres, chc.equipment, chc.rate_cards, chc.bookings, chc.maintenance to authenticated;
grant select, insert, update on ifc.clusters, ifc.cluster_areas, ifc.plan_lines, ifc.achievements, ifc.lscs, ifc.lsc_services to authenticated;
grant all on chc.centres, chc.equipment, chc.rate_cards, chc.bookings, chc.maintenance to service_role;
grant all on ifc.clusters, ifc.cluster_areas, ifc.plan_lines, ifc.achievements, ifc.lscs, ifc.lsc_services to service_role;

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of every new table (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['chc.centres', 'chc.equipment', 'chc.rate_cards', 'chc.bookings', 'chc.maintenance',
                                 'ifc.clusters', 'ifc.cluster_areas', 'ifc.plan_lines', 'ifc.achievements', 'ifc.lscs',
                                 'ifc.lsc_services'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id.'),
          ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district; child rows copy it from their centre or cluster.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): reported when entered or edited; verified by a verifier (core.tg_trust_verify_guard).'),
          ('data_class', 'Data classification (internal; restricted where a hirer''s name is recorded).'),
          ('source_system', 'Origin of the row: portal unless imported.'),
          ('source_record_id', 'Id in the source system, when imported.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
          ('created_at', 'When the row was created.'),
          ('created_by', 'auth.users id that created the row; null for system processes.'),
          ('updated_at', 'When the row was last changed.'),
          ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
          ('row_version', 'Optimistic-locking counter, incremented on every update.'),
          ('deleted_at', 'Soft-delete time (entry removed with a reason); hard delete only via an approved purge.')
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
