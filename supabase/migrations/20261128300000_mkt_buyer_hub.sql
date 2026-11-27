-- Module: market · Buyer hub slice 1 (DATABASE_DESIGN §14.6.1; ADR-19; OPEN_DECISIONS #32, #33, #140-#151).
-- District-owned registers with the standard columns (§2) and RLS through authz.can:
--   mkt.commodities   platform vocabulary (seeded EMPTY: no commodity list exists in the sources, #144)
--   mkt.lots          buyer lots: generated code, quantity rule, APM check (mkt.lot.check), PD publish (mkt.lot.publish)
--   mkt.lot_producers the HIDDEN producers of a lot (-> inst.institutions), never readable by anon
--   mkt.buyers        staff-maintained registry of buyer organisations (contact restricted and masked)
--   mkt.enquiries     purchase enquiries ENTERED BY STAFF ONLY in this slice (no public form, #141)
--   mkt.lot_matches   producers matched to an enquiry (several rows = a combined order)
-- The schema is NOT exposed through the API: staff use the security-invoker portal.mkt_* functions (next migration) and
-- the public site reads published lots only through authz.public_buyer_lots / public_site.buyer_lots (third migration).
-- anon gets nothing in this schema. Contact columns are not encrypted at rest (no approved key management yet, #142):
-- they have no select grant for signed-in users; lists read generated masked columns and the full value comes only from
-- the audited security-definer mkt.reveal_contact (next migration).

create schema if not exists mkt;
comment on schema mkt is 'Produce and buyers (DATABASE_DESIGN §14.6): commodity register, buyer lots with hidden producers, buyer registry, staff-entered purchase enquiries and producer matches (ADR-19). Not exposed through the API: staff use portal.mkt_* functions; the public site reads published lots through public_site.buyer_lots only.';

-- ---------------------------------------------------------------------------------------------
-- Pure helpers (immutable; used by check constraints and generated columns)
-- ---------------------------------------------------------------------------------------------
create function mkt.mask_phone(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
           when p_value is null or btrim(p_value) = '' then null
           else repeat('•', greatest(length(regexp_replace(p_value, '\D', '', 'g')) - 4, 2))
                || right(regexp_replace(p_value, '\D', '', 'g'), 4)
         end;
$$;

comment on function mkt.mask_phone(text) is 'Masked phone number for lists: bullets and the last four digits (e.g. ••••••3210).';

create function mkt.mask_email(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
           when p_value is null or btrim(p_value) = '' then null
           when position('@' in p_value) = 0 then left(p_value, 1) || '•••'
           else left(split_part(p_value, '@', 1), 1) || '•••@' || split_part(p_value, '@', 2)
         end;
$$;

comment on function mkt.mask_email(text) is 'Masked e-mail address for lists: first letter, bullets and the domain (e.g. r•••@example.com).';

create function mkt.mask_name(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_value is null or btrim(p_value) = '' then null else left(btrim(p_value), 1) || '•••' end;
$$;

comment on function mkt.mask_name(text) is 'Masked person name for lists: the first letter and bullets.';

create function mkt.labels_ok(p_labels text[], p_max integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(x is not null and length(btrim(x)) between 1 and p_max), true) from unnest(p_labels) as u(x);
$$;

comment on function mkt.labels_ok(text[], integer) is 'True when every label of the array is a non-empty text of at most p_max characters (check constraint helper).';

revoke execute on function mkt.mask_phone(text), mkt.mask_email(text), mkt.mask_name(text), mkt.labels_ok(text[], integer) from public;
grant execute on function mkt.mask_phone(text), mkt.mask_email(text), mkt.mask_name(text), mkt.labels_ok(text[], integer)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- mkt.commodities (platform vocabulary; no district)
-- ---------------------------------------------------------------------------------------------
create table mkt.commodities (
  id               uuid primary key default gen_random_uuid(),
  code             text not null check (code ~ '^[a-z][a-z0-9_]{1,39}$'),
  kind             text not null check (kind in ('produce', 'product', 'service')),
  name_en          text not null check (length(btrim(name_en)) between 1 and 120),
  name_te          text check (name_te is null or length(name_te) <= 120),
  source_note      text check (source_note is null or length(source_note) <= 300),
  sort_order       integer not null default 100 check (sort_order between 0 and 10000),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive')),
  source_system    text not null default 'portal',
  source_record_id text,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz
);

comment on table mkt.commodities is 'Commodity register (DATABASE_DESIGN §14.6.1): the produce, products and services a buyer lot can offer. Platform vocabulary, seeded empty (no source lists them, OPEN_DECISIONS #144); added by holders of mkt.commodity.manage (State Admin, Super Admin). Retired by record_status inactive, never deleted.';
comment on column mkt.commodities.id is 'Row id.';
comment on column mkt.commodities.code is 'Stable key (lower case, digits, underscore), used in lot codes; unique among live rows.';
comment on column mkt.commodities.kind is 'produce (FPO harvests) | product (SHG enterprise products in trade quantities) | service (job-work, storage, machinery hire).';
comment on column mkt.commodities.name_en is 'Name in English (required).';
comment on column mkt.commodities.name_te is 'Name in Telugu (working translation until reviewed).';
comment on column mkt.commodities.source_note is 'Where the name or grade standard comes from, when there is a reference.';
comment on column mkt.commodities.sort_order is 'Display order in pickers (lower first).';
comment on column mkt.commodities.record_status is 'active | inactive (inactive commodities cannot be used for new lots).';
comment on column mkt.commodities.source_system is 'Origin of the row: portal unless imported.';
comment on column mkt.commodities.source_record_id is 'Id in the source system, when imported.';
comment on column mkt.commodities.created_at is 'When the row was created.';
comment on column mkt.commodities.created_by is 'auth.users id that created the row.';
comment on column mkt.commodities.updated_at is 'When the row was last changed.';
comment on column mkt.commodities.updated_by is 'auth.users id that last changed the row.';
comment on column mkt.commodities.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column mkt.commodities.deleted_at is 'Soft-delete time; hard delete only via an approved purge.';

create unique index commodities_code_idx on mkt.commodities (code) where deleted_at is null;
create unique index commodities_source_idx on mkt.commodities (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- mkt.lots
-- ---------------------------------------------------------------------------------------------
create table mkt.lots (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid not null references geo.geo_units (id),
  geo_path         extensions.ltree,
  code             text not null check (code ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(code) <= 120),
  kind             text not null check (kind in ('produce', 'product', 'service')),
  commodity_id     uuid not null references mkt.commodities (id),
  product_id       uuid,
  variety          text check (variety is null or length(variety) <= 120),
  stage            text check (stage is null or stage in ('expected', 'stock')),
  qty_low_t        numeric(12, 2),
  qty_high_t       numeric(12, 2),
  qty_t            numeric(12, 2),
  qty_per          text check (qty_per is null or qty_per in ('week', 'month')),
  capacity_text    text check (capacity_text is null or length(capacity_text) <= 300),
  months           smallint[] not null,
  season_year      smallint not null check (season_year between 2020 and 2100),
  grade            text check (grade is null or length(grade) <= 120),
  certifications   text[] not null default '{}'::text[],
  packing          text check (packing is null or length(packing) <= 200),
  link_page        text check (link_page is null or link_page ~ '^[a-z0-9-]{1,40}$'),
  notes            text check (notes is null or length(notes) <= 2000),
  status           text not null default 'draft' check (status in ('draft', 'published', 'withdrawn')),
  verified_by      uuid references auth.users (id) on delete set null,
  verified_at      timestamptz,
  check_note       text check (check_note is null or length(check_note) <= 500),
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz,
  withdrawn_by     uuid references auth.users (id) on delete set null,
  withdrawn_at     timestamptz,
  withdrawn_reason text check (withdrawn_reason is null or length(withdrawn_reason) <= 500),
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
  constraint lots_quantity_rule check (
    (kind in ('produce', 'product') and (
       (stage = 'expected' and qty_low_t is not null and qty_high_t is not null and qty_low_t > 0 and qty_low_t <= qty_high_t
          and qty_t is null)
       or (stage = 'stock' and qty_t is not null and qty_t > 0 and qty_low_t is null and qty_high_t is null)))
    or (kind = 'service' and stage is null and qty_low_t is null and qty_high_t is null and qty_t is null
        and capacity_text is not null and length(btrim(capacity_text)) > 0)),
  constraint lots_months check (cardinality(months) between 1 and 12 and months <@ array[1,2,3,4,5,6,7,8,9,10,11,12]::smallint[]),
  constraint lots_certifications check (cardinality(certifications) <= 10 and mkt.labels_ok(certifications, 80)),
  constraint lots_published_checked check (status <> 'published' or verified_at is not null),
  constraint lots_published_stamped check (status <> 'published' or published_at is not null),
  constraint lots_withdrawn_reason check (status <> 'withdrawn' or (withdrawn_reason is not null and withdrawn_at is not null)),
  constraint lots_verified_stamped check (trust_level not in ('verified', 'published') or verified_at is not null)
);

comment on table mkt.lots is 'Buyer lots shown on the public "For buyers" pages once published (ADR-19, DATABASE_DESIGN §14.6.1): what is offered, when, how much (range for expected harvests, exact tonnes for stock in hand) and at what quality. No producer column: producers are in mkt.lot_producers. Checked by the APM (mkt.lot.check), published by the PD (mkt.lot.publish); the guard mkt.tg_lot_guard decides every step.';
comment on column mkt.lots.geo_unit_id is 'INTERNAL location of the lot: a current LGD mandal or village of the district (required). Drives RLS and the APM check; never shown on the public site.';
comment on column mkt.lots.code is 'Lot code, generated on insert: district code - commodity code - season year - sequence (e.g. district-commodity-2026-001); unique per district, fixed. Used in the public lot address.';
comment on column mkt.lots.kind is 'produce | product | service (the tab on "For buyers"); must equal the commodity''s kind; fixed after insert.';
comment on column mkt.lots.commodity_id is 'The commodity, product or service offered (mkt.commodities); fixed after insert.';
comment on column mkt.lots.product_id is 'content.products id of an SHG product lot. No foreign key until the product catalogue exists (OPEN_DECISIONS #145); null in slice 1.';
comment on column mkt.lots.variety is 'Variety or product description, e.g. a seed variety or pack type.';
comment on column mkt.lots.stage is 'expected (a harvest to come: quantity as a range) | stock (in hand now: exact tonnes); null for services.';
comment on column mkt.lots.qty_low_t is 'Expected quantity, lower end, in tonnes (required when expected).';
comment on column mkt.lots.qty_high_t is 'Expected quantity, upper end, in tonnes (required when expected; at least the lower end).';
comment on column mkt.lots.qty_t is 'Quantity in hand in tonnes (required when stock).';
comment on column mkt.lots.qty_per is 'null = one lot | week | month: the quantity is a regular supply per week or month.';
comment on column mkt.lots.capacity_text is 'Capacity of a service in words, e.g. machine hours per day or storage space (required for services).';
comment on column mkt.lots.months is 'Months of availability (1-12), shown on the supply calendar.';
comment on column mkt.lots.season_year is 'Season year of the lot (part of the code).';
comment on column mkt.lots.grade is 'Grade or quality as checked, e.g. FAQ or a moisture limit.';
comment on column mkt.lots.certifications is 'Certifications held, as written on the certificate (up to 10).';
comment on column mkt.lots.packing is 'Packing offered, e.g. 50 kg bags.';
comment on column mkt.lots.link_page is 'Optional public page key the lot links to (e.g. a services page); shown only when the site has that page.';
comment on column mkt.lots.notes is 'Internal notes for staff; never public.';
comment on column mkt.lots.status is 'draft | published (on the public site) | withdrawn. Published needs a check (lots_published_checked).';
comment on column mkt.lots.verified_by is 'auth.users id of the APM (or other mkt.lot.check holder) who checked the lot; set from the session.';
comment on column mkt.lots.verified_at is 'When the lot was checked; cleared by any later edit.';
comment on column mkt.lots.check_note is 'What the check confirmed (e.g. weighment slip number, FPO business plan, CRP crop update).';
comment on column mkt.lots.published_by is 'auth.users id of the PD (mkt.lot.publish holder) who published the lot; set from the session.';
comment on column mkt.lots.published_at is 'When the lot was (last) published.';
comment on column mkt.lots.withdrawn_by is 'auth.users id that withdrew the lot from the public site.';
comment on column mkt.lots.withdrawn_at is 'When the lot was withdrawn.';
comment on column mkt.lots.withdrawn_reason is 'Why the lot was withdrawn (required).';

create index lots_district_idx on mkt.lots (district_id);
create index lots_geo_path_gist on mkt.lots using gist (geo_path);
create index lots_status_idx on mkt.lots (district_id, status) where deleted_at is null;
create index lots_commodity_idx on mkt.lots (commodity_id);
create unique index lots_code_idx on mkt.lots (district_id, code);
create unique index lots_source_idx on mkt.lots (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- mkt.lot_producers (internal)
-- ---------------------------------------------------------------------------------------------
create table mkt.lot_producers (
  id               uuid primary key default gen_random_uuid(),
  lot_id           uuid not null references mkt.lots (id),
  institution_id   uuid not null references inst.institutions (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  share_t          numeric(12, 2) check (share_t is null or share_t > 0),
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
  deleted_at       timestamptz
);

comment on table mkt.lot_producers is 'INTERNAL producers of a lot (ADR-19): the FPOs, SHGs, MSs or VOs (Institution Registry) that supply it, with an optional planned share. Never readable by anon and never part of any public result. District and geography follow the lot.';
comment on column mkt.lot_producers.lot_id is 'The lot (fixed after insert).';
comment on column mkt.lot_producers.institution_id is 'The producer institution (inst.institutions); its type must have the link role mkt_producer (configuration). Fixed after insert.';
comment on column mkt.lot_producers.share_t is 'Planned share of this producer in tonnes (optional).';
comment on column mkt.lot_producers.note is 'Internal note, e.g. what the producer confirmed.';

create index lot_producers_district_idx on mkt.lot_producers (district_id);
create index lot_producers_geo_path_gist on mkt.lot_producers using gist (geo_path);
create index lot_producers_lot_idx on mkt.lot_producers (lot_id);
create index lot_producers_institution_idx on mkt.lot_producers (institution_id);
create unique index lot_producers_unique_idx on mkt.lot_producers (lot_id, institution_id) where deleted_at is null;
create unique index lot_producers_source_idx on mkt.lot_producers (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- mkt.buyers (staff-maintained registry of organisations)
-- ---------------------------------------------------------------------------------------------
create table mkt.buyers (
  id                   uuid primary key default gen_random_uuid(),
  district_id          uuid not null references core.districts (id),
  geo_unit_id          uuid references geo.geo_units (id),
  geo_path             extensions.ltree,
  name                 text not null check (length(btrim(name)) between 1 and 200),
  buyer_type           text not null check (buyer_type in ('trader', 'processor', 'retailer', 'exporter', 'institution', 'other')),
  place                text check (place is null or length(place) <= 200),
  contact_phone        text check (contact_phone is null or contact_phone ~ '^\+?[0-9][0-9 -]{5,19}$'),
  contact_email        text check (contact_email is null or (length(contact_email) <= 200 and contact_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  contact_phone_masked text generated always as (mkt.mask_phone(contact_phone)) stored,
  contact_email_masked text generated always as (mkt.mask_email(contact_email)) stored,
  website              text check (website is null or (length(website) <= 300 and website ~ '^https://')),
  notes                text check (notes is null or length(notes) <= 2000),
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
  constraint buyers_district_level check (geo_unit_id is null)
);

comment on table mkt.buyers is 'Buyer registry of a district (DATABASE_DESIGN §14.6.1): organisations that buy (traders, processors, retailers, exporters, institutions), kept by staff. Organisation-level contact only, restricted: masked in lists, the full value only through mkt.reveal_contact (audited). District level (no geography).';
comment on column mkt.buyers.geo_unit_id is 'Always null: buyers are kept at district level (only district-wide holders of mkt.buyer.read see them).';
comment on column mkt.buyers.name is 'Organisation name (required; unique per district among live rows).';
comment on column mkt.buyers.buyer_type is 'trader | processor | retailer | exporter | institution | other.';
comment on column mkt.buyers.place is 'Where the organisation is based (town, district or state), as told.';
comment on column mkt.buyers.contact_phone is 'Organisation phone number (restricted; no select grant for signed-in users; read through mkt.reveal_contact).';
comment on column mkt.buyers.contact_email is 'Organisation e-mail address (restricted; no select grant for signed-in users; read through mkt.reveal_contact).';
comment on column mkt.buyers.contact_phone_masked is 'Masked phone number for lists (generated).';
comment on column mkt.buyers.contact_email_masked is 'Masked e-mail address for lists (generated).';
comment on column mkt.buyers.website is 'Organisation website (https only).';
comment on column mkt.buyers.notes is 'Internal notes for staff.';

create index buyers_district_idx on mkt.buyers (district_id);
create index buyers_geo_path_gist on mkt.buyers using gist (geo_path);
create unique index buyers_name_idx on mkt.buyers (district_id, lower(btrim(name))) where deleted_at is null;
create unique index buyers_source_idx on mkt.buyers (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- mkt.enquiries (staff-entered in slice 1)
-- ---------------------------------------------------------------------------------------------
create table mkt.enquiries (
  id                   uuid primary key default gen_random_uuid(),
  district_id          uuid not null references core.districts (id),
  geo_unit_id          uuid references geo.geo_units (id),
  geo_path             extensions.ltree,
  lot_id               uuid references mkt.lots (id),
  commodity_id         uuid not null references mkt.commodities (id),
  buyer_id             uuid references mkt.buyers (id),
  organisation         text not null check (length(btrim(organisation)) between 1 and 200),
  buyer_type           text not null check (buyer_type in ('trader', 'processor', 'retailer', 'exporter', 'institution', 'other')),
  contact_name         text check (contact_name is null or length(contact_name) <= 120),
  contact_phone        text check (contact_phone is null or contact_phone ~ '^\+?[0-9][0-9 -]{5,19}$'),
  contact_email        text check (contact_email is null or (length(contact_email) <= 200 and contact_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  contact_name_masked  text generated always as (mkt.mask_name(contact_name)) stored,
  contact_phone_masked text generated always as (mkt.mask_phone(contact_phone)) stored,
  contact_email_masked text generated always as (mkt.mask_email(contact_email)) stored,
  channel              text not null check (channel in ('phone', 'email', 'letter', 'visit', 'other')),
  received_on          date not null,
  quantity_t           numeric(12, 2) check (quantity_t is null or quantity_t > 0),
  delivery_place       text check (delivery_place is null or length(delivery_place) <= 200),
  preferred_from       date,
  preferred_to         date,
  quality_requirements text check (quality_requirements is null or length(quality_requirements) <= 1000),
  consent_at           timestamptz not null,
  buyer_checked_by     uuid references auth.users (id) on delete set null,
  buyer_checked_at     timestamptz,
  buyer_check_note     text check (buyer_check_note is null or length(buyer_check_note) <= 500),
  stage                text not null default 'enquiry'
                       check (stage in ('enquiry', 'matched', 'introduced', 'sample', 'order', 'delivered', 'closed')),
  introduced_by        uuid references auth.users (id) on delete set null,
  introduced_at        timestamptz,
  closed_at            timestamptz,
  closed_reason        text check (closed_reason is null or length(closed_reason) <= 500),
  notes                text check (notes is null or length(notes) <= 2000),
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
  constraint enquiries_contact check (contact_phone is not null or contact_email is not null),
  constraint enquiries_district_level check (geo_unit_id is null),
  constraint enquiries_dates check (preferred_to is null or preferred_from is null or preferred_to >= preferred_from),
  constraint enquiries_introduced_stamped check (stage not in ('introduced', 'sample', 'order', 'delivered') or introduced_at is not null),
  constraint enquiries_closed_reason check (stage <> 'closed' or (closed_reason is not null and closed_at is not null))
);

comment on table mkt.enquiries is 'Purchase enquiries for a lot or a commodity (ADR-19, DATABASE_DESIGN §14.6.1), ENTERED BY STAFF in slice 1 from the calls, e-mails and letters the DRDA receives (no public form, OPEN_DECISIONS #141). Pipeline enquiry -> matched -> introduced -> sample -> order -> delivered (or closed), guarded by mkt.tg_enquiry_guard. Contact restricted and masked; district level.';
comment on column mkt.enquiries.geo_unit_id is 'Always null: enquiries are district level (only district-wide holders of mkt.enquiry.read see them).';
comment on column mkt.enquiries.lot_id is 'The lot asked about; null = a commodity-level enquiry. Changeable only at stage enquiry.';
comment on column mkt.enquiries.commodity_id is 'The commodity asked about (copied from the lot when a lot is set).';
comment on column mkt.enquiries.buyer_id is 'The buyer organisation in the registry, when known (same district).';
comment on column mkt.enquiries.organisation is 'Buyer organisation as told (required).';
comment on column mkt.enquiries.buyer_type is 'trader | processor | retailer | exporter | institution | other.';
comment on column mkt.enquiries.contact_name is 'Name of the buyer''s contact person (restricted; no select grant for signed-in users; read through mkt.reveal_contact).';
comment on column mkt.enquiries.contact_phone is 'Contact phone (restricted; read through mkt.reveal_contact). Phone or e-mail is required.';
comment on column mkt.enquiries.contact_email is 'Contact e-mail (restricted; read through mkt.reveal_contact). Phone or e-mail is required.';
comment on column mkt.enquiries.contact_name_masked is 'Masked contact name for lists (generated).';
comment on column mkt.enquiries.contact_phone_masked is 'Masked phone for lists (generated).';
comment on column mkt.enquiries.contact_email_masked is 'Masked e-mail for lists (generated).';
comment on column mkt.enquiries.channel is 'How the enquiry reached the DRDA: phone | email | letter | visit | other.';
comment on column mkt.enquiries.received_on is 'Date the DRDA received the enquiry (not in the future, IST).';
comment on column mkt.enquiries.quantity_t is 'Quantity needed in tonnes.';
comment on column mkt.enquiries.delivery_place is 'Where the buyer wants delivery.';
comment on column mkt.enquiries.preferred_from is 'Preferred delivery window, first day.';
comment on column mkt.enquiries.preferred_to is 'Preferred delivery window, last day.';
comment on column mkt.enquiries.quality_requirements is 'Quality, grade or packing the buyer asks for.';
comment on column mkt.enquiries.consent_at is 'When staff recorded that the buyer agreed the DRDA keeps the contact to handle this enquiry (required).';
comment on column mkt.enquiries.buyer_checked_by is 'auth.users id that recorded the call-back check of the buyer (OPEN_DECISIONS #33); from the session.';
comment on column mkt.enquiries.buyer_checked_at is 'When the buyer was checked by a call-back; cleared when the organisation or contact changes. Needed before matching.';
comment on column mkt.enquiries.buyer_check_note is 'What the call-back confirmed.';
comment on column mkt.enquiries.stage is 'enquiry | matched | introduced | sample | order | delivered | closed (mkt.tg_enquiry_guard).';
comment on column mkt.enquiries.introduced_by is 'auth.users id that introduced the buyer and the matched producers (mkt.enquiry.reveal); from the session.';
comment on column mkt.enquiries.introduced_at is 'When the buyer and producers were introduced.';
comment on column mkt.enquiries.closed_at is 'When the enquiry was closed.';
comment on column mkt.enquiries.closed_reason is 'Why it was closed (required when closed).';
comment on column mkt.enquiries.notes is 'Internal notes for staff.';

create index enquiries_district_idx on mkt.enquiries (district_id);
create index enquiries_geo_path_gist on mkt.enquiries using gist (geo_path);
create index enquiries_stage_idx on mkt.enquiries (district_id, stage) where deleted_at is null;
create index enquiries_lot_idx on mkt.enquiries (lot_id) where lot_id is not null;
create unique index enquiries_source_idx on mkt.enquiries (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- mkt.lot_matches
-- ---------------------------------------------------------------------------------------------
create table mkt.lot_matches (
  id               uuid primary key default gen_random_uuid(),
  enquiry_id       uuid not null references mkt.enquiries (id),
  lot_id           uuid references mkt.lots (id),
  institution_id   uuid not null references inst.institutions (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  qty_t            numeric(12, 2) check (qty_t is null or qty_t > 0),
  note             text check (note is null or length(note) <= 500),
  matched_by       uuid references auth.users (id) on delete set null,
  matched_at       timestamptz,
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
  constraint lot_matches_district_level check (geo_unit_id is null)
);

comment on table mkt.lot_matches is 'Producers matched to one enquiry (ADR-19): several rows = the DRDA combines producers to fill one order. Internal; district and geography follow the enquiry. Insert needs mkt.enquiry.match.';
comment on column mkt.lot_matches.enquiry_id is 'The enquiry (fixed after insert).';
comment on column mkt.lot_matches.lot_id is 'The lot this producer''s share comes from (optional; same district).';
comment on column mkt.lot_matches.institution_id is 'The matched producer institution (inst.institutions; link role mkt_producer). Fixed after insert.';
comment on column mkt.lot_matches.geo_unit_id is 'Always null: matches follow their district-level enquiry.';
comment on column mkt.lot_matches.qty_t is 'Quantity this producer supplies, in tonnes (optional).';
comment on column mkt.lot_matches.note is 'Internal note, e.g. what was agreed with the producer.';
comment on column mkt.lot_matches.matched_by is 'auth.users id that made the match (from the session).';
comment on column mkt.lot_matches.matched_at is 'When the match was made.';

create index lot_matches_district_idx on mkt.lot_matches (district_id);
create index lot_matches_geo_path_gist on mkt.lot_matches using gist (geo_path);
create index lot_matches_enquiry_idx on mkt.lot_matches (enquiry_id);
create unique index lot_matches_unique_idx on mkt.lot_matches (enquiry_id, institution_id) where deleted_at is null;
create unique index lot_matches_source_idx on mkt.lot_matches (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Guards
-- ---------------------------------------------------------------------------------------------
create function mkt.tg_lot_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_ignore    text[] := array['status', 'trust_level', 'verified_by', 'verified_at', 'check_note', 'published_by', 'published_at',
                              'withdrawn_by', 'withdrawn_at', 'withdrawn_reason', 'geo_path', 'created_at', 'created_by',
                              'updated_at', 'updated_by', 'row_version', 'code'];
  v_changed   boolean;
  v_commodity record;
  v_district  text;
  v_seq       integer;
begin
  if tg_op = 'INSERT' then
    select c.code, c.kind, c.record_status, c.deleted_at into v_commodity from mkt.commodities c where c.id = new.commodity_id;
    if not found or v_commodity.deleted_at is not null or v_commodity.record_status <> 'active' then
      raise exception using errcode = '23514', message = 'mkt: the commodity is not an active commodity of the register';
    end if;
    if v_commodity.kind <> new.kind then
      raise exception using errcode = '23514', message = 'mkt: the commodity is not of the lot''s kind';
    end if;
    if v_uid is not null then
      if new.status <> 'draft' or new.trust_level <> 'reported' then
        raise exception using errcode = '42501', message = 'mkt: a new lot starts as an unchecked draft';
      end if;
      new.verified_by := null; new.verified_at := null; new.check_note := null;
      new.published_by := null; new.published_at := null;
      new.withdrawn_by := null; new.withdrawn_at := null; new.withdrawn_reason := null;
    end if;
    select d.code into v_district from core.districts d where d.id = new.district_id;
    select coalesce(max((regexp_match(l.code, '-([0-9]+)$'))[1]::integer), 0) + 1 into v_seq
      from mkt.lots l
     where l.district_id = new.district_id and l.commodity_id = new.commodity_id and l.season_year = new.season_year;
    new.code := v_district || '-' || replace(v_commodity.code, '_', '-') || '-' || new.season_year::text || '-' || lpad(v_seq::text, 3, '0');
    return new;
  end if;

  if new.code is distinct from old.code or new.kind is distinct from old.kind or new.commodity_id is distinct from old.commodity_id
     or new.district_id is distinct from old.district_id then
    raise exception using errcode = '42501', message = 'mkt: the code, kind, commodity and district of a lot are fixed';
  end if;
  if v_uid is null then
    return new; -- system processes (imports, cascades without a session) manage the workflow themselves
  end if;

  v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
  if v_changed then
    if not authz.can('mkt.lot.update', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: changing a lot needs mkt.lot.update';
    end if;
    if old.status = 'published' then
      raise exception using errcode = '22023', message = 'mkt: withdraw a published lot before changing it';
    end if;
    if new.status is distinct from old.status and not (old.status = 'withdrawn' and new.status = 'draft') then
      raise exception using errcode = '22023', message = 'mkt: a change and a status step cannot be made together';
    end if;
    -- Any change makes the lot an unchecked draft again: an earlier check or publication no longer applies.
    new.status := 'draft';
    new.trust_level := 'reported';
    new.verified_by := null; new.verified_at := null; new.check_note := null;
    new.published_by := null; new.published_at := null;
    new.withdrawn_by := null; new.withdrawn_at := null; new.withdrawn_reason := null;
    return new;
  end if;

  if old.status = 'draft' and new.status = 'draft' and old.verified_at is null and new.verified_at is not null then
    -- check
    if not authz.can('mkt.lot.check', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: checking a lot needs mkt.lot.check';
    end if;
    if coalesce(old.updated_by, old.created_by) = v_uid then
      raise exception using errcode = '42501', message = 'mkt: you cannot check a lot you entered or last changed';
    end if;
    new.verified_by := v_uid;
    new.verified_at := now();
    new.check_note := nullif(btrim(new.check_note), '');
    new.trust_level := 'verified';
  elsif old.status = 'draft' and new.status = 'draft' and old.verified_at is not null and new.verified_at is null then
    -- uncheck
    if not authz.can('mkt.lot.check', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: unchecking a lot needs mkt.lot.check';
    end if;
    new.verified_by := null; new.check_note := null;
    new.trust_level := 'reported';
  elsif old.status in ('draft', 'withdrawn') and new.status = 'published' then
    if not authz.can('mkt.lot.publish', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: publishing a lot needs mkt.lot.publish';
    end if;
    if old.verified_at is null then
      raise exception using errcode = '22023', message = 'mkt: a lot must be checked before it is published';
    end if;
    if old.verified_by = v_uid then
      raise exception using errcode = '42501', message = 'mkt: the person who checked a lot cannot also publish it';
    end if;
    new.verified_by := old.verified_by; new.verified_at := old.verified_at; new.check_note := old.check_note;
    new.published_by := v_uid;
    new.published_at := now();
    new.withdrawn_by := null; new.withdrawn_at := null; new.withdrawn_reason := null;
    new.trust_level := 'published';
  elsif old.status = 'published' and new.status = 'withdrawn' then
    if not authz.can('mkt.lot.publish', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: withdrawing a lot needs mkt.lot.publish';
    end if;
    if nullif(btrim(new.withdrawn_reason), '') is null then
      raise exception using errcode = '22023', message = 'mkt: a reason is required to withdraw a lot';
    end if;
    new.verified_by := old.verified_by; new.verified_at := old.verified_at; new.check_note := old.check_note;
    new.published_by := old.published_by; new.published_at := old.published_at;
    new.withdrawn_by := v_uid;
    new.withdrawn_at := now();
    new.withdrawn_reason := btrim(new.withdrawn_reason);
    new.trust_level := 'verified';
  elsif new.status = old.status then
    -- no workflow step: the stamps and the trust level stay as they are
    new.verified_by := old.verified_by; new.verified_at := old.verified_at; new.check_note := old.check_note;
    new.published_by := old.published_by; new.published_at := old.published_at;
    new.withdrawn_by := old.withdrawn_by; new.withdrawn_at := old.withdrawn_at; new.withdrawn_reason := old.withdrawn_reason;
    new.trust_level := old.trust_level;
  else
    raise exception using errcode = '22023', message = format('mkt: a lot cannot go from %s to %s', old.status, new.status);
  end if;
  return new;
end;
$$;

comment on function mkt.tg_lot_guard() is 'BEFORE INSERT/UPDATE guard of mkt.lots (DATABASE_DESIGN §14.6.1): generates the code; new lots are unchecked drafts; code, kind, commodity and district are fixed; edits need mkt.lot.update, are refused while published and make the lot an unchecked draft; check (mkt.lot.check, not by the last editor), uncheck, publish (mkt.lot.publish, checked, not by the checker) and withdraw (reason) set their stamps from the session; every other status step is refused. No session user = not restricted.';
revoke execute on function mkt.tg_lot_guard() from public;

create function mkt.tg_enquiry_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_ignore    text[] := array['stage', 'introduced_by', 'introduced_at', 'closed_at', 'closed_reason', 'buyer_checked_by',
                              'buyer_checked_at', 'buyer_check_note', 'geo_path', 'created_at', 'created_by', 'updated_at',
                              'updated_by', 'row_version', 'contact_name_masked', 'contact_phone_masked', 'contact_email_masked',
                              'trust_level'];
  v_contact   text[] := array['organisation', 'contact_name', 'contact_phone', 'contact_email'];
  v_changed   boolean;
  v_lot       record;
  v_matches   bigint;
  v_checked   boolean;
begin
  -- The lot (when set) fixes the commodity; lot and buyer must belong to the enquiry's district.
  if new.lot_id is not null and (tg_op = 'INSERT' or new.lot_id is distinct from old.lot_id) then
    select l.district_id, l.commodity_id, l.deleted_at into v_lot from mkt.lots l where l.id = new.lot_id;
    if not found or v_lot.deleted_at is not null or v_lot.district_id <> new.district_id then
      raise exception using errcode = '23514', message = 'mkt: the lot is not a live lot of this district';
    end if;
    new.commodity_id := v_lot.commodity_id;
  end if;
  if new.buyer_id is not null and (tg_op = 'INSERT' or new.buyer_id is distinct from old.buyer_id)
     and not exists (select 1 from mkt.buyers b where b.id = new.buyer_id and b.district_id = new.district_id and b.deleted_at is null) then
    raise exception using errcode = '23514', message = 'mkt: the buyer is not in this district''s registry';
  end if;

  if tg_op = 'INSERT' then
    if v_uid is not null then
      if new.stage <> 'enquiry' then
        raise exception using errcode = '42501', message = 'mkt: a new enquiry starts at stage enquiry';
      end if;
      if new.received_on > (now() at time zone 'Asia/Kolkata')::date then
        raise exception using errcode = '22023', message = 'mkt: the date received is in the future';
      end if;
      new.trust_level := 'reported';
      new.buyer_checked_by := null; new.buyer_checked_at := null; new.buyer_check_note := null;
      new.introduced_by := null; new.introduced_at := null; new.closed_at := null; new.closed_reason := null;
    end if;
    return new;
  end if;

  if new.district_id is distinct from old.district_id then
    raise exception using errcode = '42501', message = 'mkt: the district of an enquiry is fixed';
  end if;
  if v_uid is null then
    return new;
  end if;

  v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
  if v_changed then
    if not authz.can('mkt.enquiry.update', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: changing an enquiry needs mkt.enquiry.update';
    end if;
    if new.lot_id is distinct from old.lot_id and old.stage <> 'enquiry' then
      raise exception using errcode = '22023', message = 'mkt: the lot of an enquiry can change only before matching';
    end if;
    if new.received_on > (now() at time zone 'Asia/Kolkata')::date then
      raise exception using errcode = '22023', message = 'mkt: the date received is in the future';
    end if;
  end if;

  -- The call-back check of the buyer (OPEN_DECISIONS #33).
  if (new.buyer_checked_at, new.buyer_checked_by, new.buyer_check_note) is distinct from
     (old.buyer_checked_at, old.buyer_checked_by, old.buyer_check_note) then
    if old.buyer_checked_at is not null or new.buyer_checked_at is null then
      raise exception using errcode = '22023', message = 'mkt: the buyer check is recorded once (a contact change clears it)';
    end if;
    if not authz.can('mkt.enquiry.update', new.district_id, new.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: recording the buyer check needs mkt.enquiry.update';
    end if;
    new.buyer_checked_by := v_uid;
    new.buyer_checked_at := now();
    new.buyer_check_note := nullif(btrim(new.buyer_check_note), '');
  end if;
  if (to_jsonb(new) -> 'organisation', to_jsonb(new) -> 'contact_name', to_jsonb(new) -> 'contact_phone', to_jsonb(new) -> 'contact_email')
     is distinct from
     (to_jsonb(old) -> 'organisation', to_jsonb(old) -> 'contact_name', to_jsonb(old) -> 'contact_phone', to_jsonb(old) -> 'contact_email') then
    if old.buyer_checked_at is null and new.buyer_checked_at is not null then
      raise exception using errcode = '22023', message = 'mkt: record the buyer check after the contact is saved';
    end if;
    new.buyer_checked_by := null; new.buyer_checked_at := null; new.buyer_check_note := null;
  end if;
  v_checked := new.buyer_checked_at is not null;

  if new.stage is distinct from old.stage then
    select count(*) into v_matches from mkt.lot_matches m where m.enquiry_id = new.id and m.deleted_at is null;
    if old.stage = 'enquiry' and new.stage = 'matched' then
      if not authz.can('mkt.enquiry.match', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'mkt: matching needs mkt.enquiry.match';
      end if;
      if not v_checked then
        raise exception using errcode = '22023', message = 'mkt: call the buyer back and record the check before matching';
      end if;
      if v_matches = 0 then
        raise exception using errcode = '22023', message = 'mkt: an enquiry is matched only with at least one producer';
      end if;
    elsif old.stage = 'matched' and new.stage = 'enquiry' then
      if not authz.can('mkt.enquiry.match', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'mkt: matching needs mkt.enquiry.match';
      end if;
      if v_matches > 0 then
        raise exception using errcode = '22023', message = 'mkt: remove the matches first';
      end if;
    elsif old.stage = 'matched' and new.stage = 'introduced' then
      if not authz.can('mkt.enquiry.reveal', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'mkt: introducing the buyer needs mkt.enquiry.reveal';
      end if;
      if not v_checked then
        raise exception using errcode = '22023', message = 'mkt: call the buyer back and record the check before the introduction';
      end if;
      if v_matches = 0 then
        raise exception using errcode = '22023', message = 'mkt: an enquiry needs at least one matched producer before the introduction';
      end if;
      new.introduced_by := v_uid;
      new.introduced_at := now();
    elsif (old.stage, new.stage) in (('introduced', 'sample'), ('introduced', 'order'), ('sample', 'order'), ('order', 'delivered')) then
      if not authz.can('mkt.enquiry.match', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'mkt: moving an enquiry on needs mkt.enquiry.match';
      end if;
    elsif new.stage = 'closed' and old.stage <> 'closed' then
      if not authz.can('mkt.enquiry.update', new.district_id, new.geo_path) then
        raise exception using errcode = '42501', message = 'mkt: closing an enquiry needs mkt.enquiry.update';
      end if;
      if nullif(btrim(new.closed_reason), '') is null then
        raise exception using errcode = '22023', message = 'mkt: a reason is required to close an enquiry';
      end if;
      new.closed_reason := btrim(new.closed_reason);
      new.closed_at := now();
    else
      raise exception using errcode = '22023', message = format('mkt: an enquiry cannot go from %s to %s', old.stage, new.stage);
    end if;
  end if;

  -- Stamps change only with their own step.
  if not (old.stage = 'matched' and new.stage = 'introduced') then
    new.introduced_by := old.introduced_by; new.introduced_at := old.introduced_at;
  end if;
  if not (new.stage = 'closed' and old.stage <> 'closed') then
    new.closed_at := old.closed_at; new.closed_reason := old.closed_reason;
  end if;
  new.trust_level := old.trust_level;
  return new;
end;
$$;

comment on function mkt.tg_enquiry_guard() is 'BEFORE INSERT/UPDATE guard of mkt.enquiries (DATABASE_DESIGN §14.6.1): lot and buyer of the same district (the lot fixes the commodity); new enquiries at stage enquiry; edits need mkt.enquiry.update; the buyer call-back check is stamped from the session once and cleared by a contact change; stage moves: matched (match, buyer checked, >= 1 match), back to enquiry (no match left), introduced (mkt.enquiry.reveal, buyer checked, >= 1 match), sample / order / delivered (match), closed (update, reason). No session user = not restricted.';
revoke execute on function mkt.tg_enquiry_guard() from public;

create function mkt.tg_inherit_parent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_parent record;
begin
  if tg_table_name = 'lot_producers' then
    if tg_op = 'UPDATE' and (new.lot_id is distinct from old.lot_id or new.institution_id is distinct from old.institution_id) then
      raise exception using errcode = '42501', message = 'mkt: the lot and the institution of a producer entry are fixed';
    end if;
    select l.district_id, l.geo_unit_id, l.deleted_at into v_parent from mkt.lots l where l.id = new.lot_id;
    if not found or (tg_op = 'INSERT' and v_parent.deleted_at is not null) then
      raise exception using errcode = '23503', message = 'mkt: lot not found';
    end if;
    new.district_id := v_parent.district_id;
    new.geo_unit_id := v_parent.geo_unit_id;
  else
    if tg_op = 'UPDATE' and (new.enquiry_id is distinct from old.enquiry_id or new.institution_id is distinct from old.institution_id) then
      raise exception using errcode = '42501', message = 'mkt: the enquiry and the institution of a match are fixed';
    end if;
    select e.district_id, e.deleted_at into v_parent from mkt.enquiries e where e.id = new.enquiry_id;
    if not found or (tg_op = 'INSERT' and v_parent.deleted_at is not null) then
      raise exception using errcode = '23503', message = 'mkt: enquiry not found';
    end if;
    new.district_id := v_parent.district_id;
    new.geo_unit_id := null;
    if new.lot_id is not null and (tg_op = 'INSERT' or new.lot_id is distinct from old.lot_id)
       and not exists (select 1 from mkt.lots l where l.id = new.lot_id and l.district_id = new.district_id and l.deleted_at is null) then
      raise exception using errcode = '23514', message = 'mkt: the lot is not a live lot of this district';
    end if;
    if tg_op = 'INSERT' then
      new.matched_by := auth.uid();
      new.matched_at := now();
    else
      new.matched_by := old.matched_by;
      new.matched_at := old.matched_at;
    end if;
  end if;
  if tg_op = 'INSERT' and auth.uid() is not null then
    new.trust_level := 'reported';
  elsif tg_op = 'UPDATE' and auth.uid() is not null then
    new.trust_level := old.trust_level;
  end if;
  return new;
end;
$$;

comment on function mkt.tg_inherit_parent() is 'BEFORE INSERT/UPDATE on mkt.lot_producers and mkt.lot_matches: the parent (lot or enquiry) and the institution are fixed; district and geography are copied from the parent (matches are district level); a match''s lot must be a live lot of the same district; matched_by / matched_at come from the session.';
revoke execute on function mkt.tg_inherit_parent() from public;

create function mkt.tg_lot_cascade()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.geo_unit_id is distinct from old.geo_unit_id then
    update mkt.lot_producers set geo_unit_id = new.geo_unit_id where lot_id = new.id;
  end if;
  return null;
end;
$$;

comment on function mkt.tg_lot_cascade() is 'AFTER UPDATE on mkt.lots: when the lot''s internal place changes, its producer entries follow (RLS stays with the lot).';
revoke execute on function mkt.tg_lot_cascade() from public;

-- ---------------------------------------------------------------------------------------------
-- Triggers (names order the BEFORE triggers: inherit, institution rule, geography, guard, housekeeping; audit after).
-- ---------------------------------------------------------------------------------------------
create trigger commodities_20_housekeeping before insert or update on mkt.commodities for each row execute function core.tg_row_housekeeping();
create trigger commodities_90_audit after insert or update or delete on mkt.commodities for each row execute function audit.tg_row_change('id', '', '');

create trigger lots_05_geo_path before insert or update on mkt.lots for each row execute function geo.tg_set_geo_path();
create trigger lots_10_guard before insert or update on mkt.lots for each row execute function mkt.tg_lot_guard();
create trigger lots_20_housekeeping before insert or update on mkt.lots for each row execute function core.tg_row_housekeeping();
create trigger lots_80_cascade after update on mkt.lots for each row execute function mkt.tg_lot_cascade();
create trigger lots_90_audit after insert or update or delete on mkt.lots for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger lot_producers_03_inherit before insert or update on mkt.lot_producers for each row execute function mkt.tg_inherit_parent();
create trigger lot_producers_04_institution before insert or update of institution_id, district_id on mkt.lot_producers
  for each row execute function inst.tg_institution_ref('institution_id', 'mkt_producer');
create trigger lot_producers_05_geo_path before insert or update on mkt.lot_producers for each row execute function geo.tg_set_geo_path();
create trigger lot_producers_20_housekeeping before insert or update on mkt.lot_producers for each row execute function core.tg_row_housekeeping();
create trigger lot_producers_90_audit after insert or update or delete on mkt.lot_producers for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger buyers_05_geo_path before insert or update on mkt.buyers for each row execute function geo.tg_set_geo_path();
create trigger buyers_20_housekeeping before insert or update on mkt.buyers for each row execute function core.tg_row_housekeeping();
create trigger buyers_90_audit after insert or update or delete on mkt.buyers for each row
  execute function audit.tg_row_change('id', 'district_id', 'contact_phone,contact_email,contact_phone_masked,contact_email_masked');

create trigger enquiries_05_geo_path before insert or update on mkt.enquiries for each row execute function geo.tg_set_geo_path();
create trigger enquiries_10_guard before insert or update on mkt.enquiries for each row execute function mkt.tg_enquiry_guard();
create trigger enquiries_20_housekeeping before insert or update on mkt.enquiries for each row execute function core.tg_row_housekeeping();
create trigger enquiries_90_audit after insert or update or delete on mkt.enquiries for each row
  execute function audit.tg_row_change('id', 'district_id',
    'contact_name,contact_phone,contact_email,contact_name_masked,contact_phone_masked,contact_email_masked');

create trigger lot_matches_03_inherit before insert or update on mkt.lot_matches for each row execute function mkt.tg_inherit_parent();
create trigger lot_matches_04_institution before insert or update of institution_id, district_id on mkt.lot_matches
  for each row execute function inst.tg_institution_ref('institution_id', 'mkt_producer');
create trigger lot_matches_05_geo_path before insert or update on mkt.lot_matches for each row execute function geo.tg_set_geo_path();
create trigger lot_matches_20_housekeeping before insert or update on mkt.lot_matches for each row execute function core.tg_row_housekeeping();
create trigger lot_matches_90_audit after insert or update or delete on mkt.lot_matches for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Link role for producers (configuration, DATABASE_DESIGN §4.5.1): FPO, SHG, MS and VO (the CHC operators) may be the
-- producers of a lot. Added once to the seeded types; a Super Admin edit later is never reverted by a re-run.
-- ---------------------------------------------------------------------------------------------
update inst.institution_types
   set link_roles = array_append(link_roles, 'mkt_producer')
 where code in ('fpo', 'shg', 'ms', 'vo') and not ('mkt_producer' = any (link_roles));

-- ---------------------------------------------------------------------------------------------
-- Row level security. No delete policies (soft delete, SECURITY_DESIGN §2.3). No anon access at all.
-- ---------------------------------------------------------------------------------------------
alter table mkt.commodities enable row level security;
alter table mkt.lots enable row level security;
alter table mkt.lot_producers enable row level security;
alter table mkt.buyers enable row level security;
alter table mkt.enquiries enable row level security;
alter table mkt.lot_matches enable row level security;

create policy commodities_select on mkt.commodities for select to authenticated
  using (authz.can_anywhere('mkt.lot.read') or authz.can_anywhere('mkt.enquiry.read') or authz.can('mkt.commodity.manage', null, null));
create policy commodities_insert on mkt.commodities for insert to authenticated
  with check (authz.can('mkt.commodity.manage', null, null));
create policy commodities_update on mkt.commodities for update to authenticated
  using (authz.can('mkt.commodity.manage', null, null))
  with check (authz.can('mkt.commodity.manage', null, null));

create policy lots_select on mkt.lots for select to authenticated
  using (authz.can('mkt.lot.read', district_id, geo_path));
create policy lots_insert on mkt.lots for insert to authenticated
  with check (authz.can('mkt.lot.create', district_id, geo_path));
create policy lots_update on mkt.lots for update to authenticated
  using (authz.can('mkt.lot.update', district_id, geo_path) or authz.can('mkt.lot.check', district_id, geo_path)
         or authz.can('mkt.lot.publish', district_id, geo_path))
  with check (authz.can('mkt.lot.update', district_id, geo_path) or authz.can('mkt.lot.check', district_id, geo_path)
              or authz.can('mkt.lot.publish', district_id, geo_path));

create policy lot_producers_select on mkt.lot_producers for select to authenticated
  using (authz.can('mkt.lot.read', district_id, geo_path));
create policy lot_producers_insert on mkt.lot_producers for insert to authenticated
  with check (authz.can('mkt.lot.update', district_id, geo_path));
create policy lot_producers_update on mkt.lot_producers for update to authenticated
  using (authz.can('mkt.lot.update', district_id, geo_path))
  with check (authz.can('mkt.lot.update', district_id, geo_path));

create policy buyers_select on mkt.buyers for select to authenticated
  using (authz.can('mkt.buyer.read', district_id, geo_path));
create policy buyers_insert on mkt.buyers for insert to authenticated
  with check (authz.can('mkt.buyer.manage', district_id, geo_path));
create policy buyers_update on mkt.buyers for update to authenticated
  using (authz.can('mkt.buyer.manage', district_id, geo_path))
  with check (authz.can('mkt.buyer.manage', district_id, geo_path));

create policy enquiries_select on mkt.enquiries for select to authenticated
  using (authz.can('mkt.enquiry.read', district_id, geo_path));
create policy enquiries_insert on mkt.enquiries for insert to authenticated
  with check (authz.can('mkt.enquiry.create', district_id, geo_path));
create policy enquiries_update on mkt.enquiries for update to authenticated
  using (authz.can('mkt.enquiry.update', district_id, geo_path) or authz.can('mkt.enquiry.match', district_id, geo_path)
         or authz.can('mkt.enquiry.reveal', district_id, geo_path))
  with check (authz.can('mkt.enquiry.update', district_id, geo_path) or authz.can('mkt.enquiry.match', district_id, geo_path)
              or authz.can('mkt.enquiry.reveal', district_id, geo_path));

create policy lot_matches_select on mkt.lot_matches for select to authenticated
  using (authz.can('mkt.enquiry.read', district_id, geo_path));
create policy lot_matches_insert on mkt.lot_matches for insert to authenticated
  with check (authz.can('mkt.enquiry.match', district_id, geo_path));
create policy lot_matches_update on mkt.lot_matches for update to authenticated
  using (authz.can('mkt.enquiry.match', district_id, geo_path))
  with check (authz.can('mkt.enquiry.match', district_id, geo_path));

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in staff select/insert/update (no delete); the contact columns are NOT selectable (column grants);
-- anon nothing (no usage on the schema).
-- ---------------------------------------------------------------------------------------------
grant usage on schema mkt to authenticated, service_role;
grant select, insert, update on mkt.commodities, mkt.lots, mkt.lot_producers, mkt.lot_matches to authenticated;
grant insert, update on mkt.buyers, mkt.enquiries to authenticated;
grant select (id, district_id, geo_unit_id, geo_path, name, buyer_type, place, contact_phone_masked, contact_email_masked, website,
              notes, record_status, trust_level, data_class, source_system, source_record_id, import_batch_id, created_at,
              created_by, updated_at, updated_by, row_version, deleted_at)
  on mkt.buyers to authenticated;
grant select (id, district_id, geo_unit_id, geo_path, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name_masked,
              contact_phone_masked, contact_email_masked, channel, received_on, quantity_t, delivery_place, preferred_from,
              preferred_to, quality_requirements, consent_at, buyer_checked_by, buyer_checked_at, buyer_check_note, stage,
              introduced_by, introduced_at, closed_at, closed_reason, notes, record_status, trust_level, data_class,
              source_system, source_record_id, import_batch_id, created_at, created_by, updated_at, updated_by, row_version,
              deleted_at)
  on mkt.enquiries to authenticated;
grant all on mkt.commodities, mkt.lots, mkt.lot_producers, mkt.buyers, mkt.enquiries, mkt.lot_matches to service_role;

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard columns of every new district table (DATABASE_DESIGN §2).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['mkt.lots', 'mkt.lot_producers', 'mkt.buyers', 'mkt.enquiries', 'mkt.lot_matches'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id.'),
          ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
          ('geo_unit_id', 'Geography of the row (geo.geo_units.id) in the same district; producer entries copy it from their lot.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS.'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08): lots reported -> verified (checked) -> published; other rows stay reported.'),
          ('data_class', 'Data classification (internal; restricted where a buyer contact is held).'),
          ('source_system', 'Origin of the row: portal unless imported.'),
          ('source_record_id', 'Id in the source system, when imported.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the import template for this register).'),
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
