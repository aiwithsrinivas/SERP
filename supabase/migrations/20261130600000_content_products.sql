-- Module: content · SHG product catalogue, slice 1 (DATABASE_DESIGN §10.3; PUBLIC_WEBSITE_SITEMAP "Product pages";
-- OPEN_DECISIONS #320-#339). One district table with the content workflow of §10.1/§10.2 (draft -> in_review ->
-- approved by content.page.approve -> published by content.publish -> withdrawn), reusing content.tg_workflow_guard (v2).
-- Additive only: a new table, two new trigger functions, one configuration update (a link role) and the foreign key of
-- mkt.lots.product_id that OPEN_DECISIONS #145 deferred until this table existed. No existing function changes.
--   * Prices and minimum orders are optional and never pre-filled: a null price is shown as "Price on request from the DRDA".
--   * The producer is internal (ADR-19): producer_type is public, the institution link and the consent record are not
--     (no anon column grant).
--   * Categories are configuration: core.settings public_site.product_categories (seeded; district override possible).

create table content.products (
  id                           uuid primary key default gen_random_uuid(),
  district_id                  uuid not null references core.districts (id),
  geo_unit_id                  uuid references geo.geo_units (id),
  geo_path                     extensions.ltree,
  slug                         text not null check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(slug) <= 80),
  category                     text not null check (category ~ '^[a-z][a-z0-9_]{0,39}$'),
  name_en                      text not null check (length(name_en) between 1 and 200),
  name_te                      text check (name_te is null or length(name_te) between 1 and 200),
  te_working_translation       boolean not null default false,
  description_en               text check (description_en is null or length(description_en) <= 300),
  description_te               text check (description_te is null or length(description_te) <= 300),
  unit_en                      text check (unit_en is null or length(unit_en) <= 60),
  unit_te                      text check (unit_te is null or length(unit_te) <= 60),
  price_inr                    numeric(12, 2) check (price_inr is null or price_inr > 0),
  min_order_en                 text check (min_order_en is null or length(min_order_en) <= 120),
  min_order_te                 text check (min_order_te is null or length(min_order_te) <= 120),
  availability_en              text check (availability_en is null or length(availability_en) <= 200),
  availability_te              text check (availability_te is null or length(availability_te) <= 200),
  producer_type                text check (producer_type is null or producer_type in ('shg', 'fpo', 'vo')),
  producer_institution_id      uuid references inst.institutions (id),
  producer_consent_recorded_at timestamptz,
  note_en                      text check (note_en is null or length(note_en) <= 200),
  note_te                      text check (note_te is null or length(note_te) <= 200),
  image_media_id               uuid references content.media (id),
  sort_order                   integer not null default 100 check (sort_order between 0 and 9999),
  status                       text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by                  uuid references auth.users (id) on delete set null,
  approved_at                  timestamptz,
  published_by                 uuid references auth.users (id) on delete set null,
  published_at                 timestamptz,
  record_status                text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level                  core.trust_level not null default 'reported',
  data_class                   core.data_class not null default 'public',
  source_system                text not null default 'portal',
  source_record_id             text,
  import_batch_id              uuid,
  created_at                   timestamptz not null default now(),
  created_by                   uuid references auth.users (id) on delete set null,
  updated_at                   timestamptz not null default now(),
  updated_by                   uuid references auth.users (id) on delete set null,
  row_version                  integer not null default 1,
  deleted_at                   timestamptz,
  constraint products_published_stamped check (status <> 'published' or published_at is not null),
  constraint products_listing_ready check (
    status not in ('in_review', 'approved', 'published') or (producer_type is not null and producer_consent_recorded_at is not null)),
  constraint products_price_unit check (price_inr is null or unit_en is not null)
);

comment on table content.products is 'SHG / FPO / VO products of a district for the public "Buy from SHGs" pages (DATABASE_DESIGN §10.3). Content workflow of §10.1 (PD approves, District Admin publishes). Producer identity is internal (ADR-19): the public site shows the producer type and the district only. Shown publicly only when published.';
comment on column content.products.slug is 'URL-safe identifier of the product page (/products/{slug}), unique per district among live rows.';
comment on column content.products.category is 'Category key from the configuration list core.settings public_site.product_categories (checked by content.tg_product_rules when set or changed).';
comment on column content.products.name_en is 'Product name in English (as the DRDA gives it).';
comment on column content.products.name_te is 'Product name in Telugu; null = not supplied yet.';
comment on column content.products.te_working_translation is 'true = the Telugu text is a working translation pending native-speaker review (OPEN_DECISIONS #53).';
comment on column content.products.description_en is 'One-line description in English.';
comment on column content.products.description_te is 'One-line description in Telugu.';
comment on column content.products.unit_en is 'Sales unit in English, e.g. "500 g pack" or "kg". Required when a price is given.';
comment on column content.products.unit_te is 'Sales unit in Telugu.';
comment on column content.products.price_inr is 'Price per unit in rupees as the producer group lists it; null = "Price on request from the DRDA". Never pre-filled.';
comment on column content.products.min_order_en is 'Minimum order in English, e.g. "10 packs"; null = not stated.';
comment on column content.products.min_order_te is 'Minimum order in Telugu.';
comment on column content.products.availability_en is 'When the product is available, in English, e.g. "All year".';
comment on column content.products.availability_te is 'Availability in Telugu.';
comment on column content.products.producer_type is 'shg | fpo | vo: the kind of producer group, shown publicly ("SHG · district"). Required to send for review and to publish (products_listing_ready).';
comment on column content.products.producer_institution_id is 'INTERNAL link to the producer group in the Institution Registry (type with the link role product_producer, same district). Never exposed to the public site (ADR-19).';
comment on column content.products.producer_consent_recorded_at is 'INTERNAL: when the producer group''s consent to be listed was recorded. Required to send for review and to publish (PUBLIC_WEBSITE_SITEMAP §3).';
comment on column content.products.note_en is 'Optional note in English entered by staff (e.g. natural farming); never generated.';
comment on column content.products.note_te is 'Optional note in Telugu.';
comment on column content.products.image_media_id is 'Optional approved photo (content.media, kind image, same district). Shown publicly only once that media row is published (rights confirmed). No stock or generated images.';
comment on column content.products.sort_order is 'Display order within the category (lower first).';

create index products_district_idx on content.products (district_id);
create index products_geo_path_gist on content.products using gist (geo_path);
create index products_category_idx on content.products (district_id, category, sort_order);
create index products_producer_idx on content.products (producer_institution_id) where producer_institution_id is not null;
create unique index products_slug_idx on content.products (district_id, slug) where deleted_at is null;
create unique index products_source_idx on content.products (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Rules: category from configuration, producer type matches the linked institution, image of the same district.
-- ---------------------------------------------------------------------------------------------
create function content.product_category_keys(p_district_id uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(e ->> 'key'), '{}'::text[])
    from jsonb_array_elements(
           case when jsonb_typeof(core.setting('public_site.product_categories', p_district_id)) = 'array'
                then core.setting('public_site.product_categories', p_district_id) else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and (e ->> 'key') ~ '^[a-z][a-z0-9_]{0,39}$';
$$;

comment on function content.product_category_keys(uuid) is 'Category keys of the effective core.settings public_site.product_categories list of a district (district override, else the platform default); malformed entries are ignored.';
revoke execute on function content.product_category_keys(uuid) from public;
grant execute on function content.product_category_keys(uuid) to authenticated, service_role;

create function content.tg_product_rules()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type  text;
  v_media record;
begin
  if tg_op = 'INSERT' or new.category is distinct from old.category or new.district_id is distinct from old.district_id then
    if not (new.category = any (content.product_category_keys(new.district_id))) then
      raise exception using errcode = '23514', message = 'product: the category is not in the configured product categories';
    end if;
  end if;
  if new.producer_institution_id is not null then
    select i.type_code into v_type from inst.institutions i where i.id = new.producer_institution_id;
    if v_type is distinct from new.producer_type then
      raise exception using errcode = '23514', message = 'product: the producer type must match the linked producer group';
    end if;
  end if;
  if new.image_media_id is not null
     and (tg_op = 'INSERT' or new.image_media_id is distinct from old.image_media_id or new.district_id is distinct from old.district_id) then
    select m.district_id, m.kind, m.deleted_at into v_media from content.media m where m.id = new.image_media_id;
    if not found or v_media.deleted_at is not null or v_media.district_id <> new.district_id or v_media.kind <> 'image' then
      raise exception using errcode = '23514', message = 'product: the photo must be an image of the same district';
    end if;
  end if;
  if new.name_te is null then
    new.te_working_translation := false;
  end if;
  return new;
end;
$$;

comment on function content.tg_product_rules() is 'BEFORE INSERT/UPDATE on content.products (DATABASE_DESIGN §10.3): the category must be a key of the district''s public_site.product_categories list when it is set or changed; a linked producer''s type must equal producer_type; the photo must be a live image of the same district; te_working_translation is false without a Telugu name. 23514 otherwise. Security definer (the rules do not depend on what the caller sees).';
revoke execute on function content.tg_product_rules() from public;

create trigger products_05_geo_path before insert or update on content.products for each row execute function geo.tg_set_geo_path();
create trigger products_07_producer before insert or update on content.products
  for each row execute function inst.tg_institution_ref('producer_institution_id', 'product_producer');
create trigger products_08_rules before insert or update on content.products for each row execute function content.tg_product_rules();
create trigger products_10_workflow before insert or update on content.products for each row execute function content.tg_workflow_guard();
create trigger products_20_housekeeping before insert or update on content.products for each row execute function core.tg_row_housekeeping();
create trigger products_90_audit after insert or update or delete on content.products for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security: the content.* pattern of §10.1 (staff through authz.can; anon published rows of a site-enabled
-- district only, column grants below). No delete policy (soft delete).
-- ---------------------------------------------------------------------------------------------
alter table content.products enable row level security;

create policy products_select on content.products for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy products_insert on content.products for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy products_update on content.products for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy products_public_select on content.products for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

grant select, insert, update on content.products to authenticated;
grant all on content.products to service_role;
-- anon: public columns only. Never producer_institution_id, producer_consent_recorded_at, te_working_translation, the
-- *_by stamps or the source columns.
grant select (id, district_id, slug, category, name_en, name_te, description_en, description_te, unit_en, unit_te, price_inr,
              min_order_en, min_order_te, availability_en, availability_te, producer_type, note_en, note_te, image_media_id,
              sort_order, status, published_at, updated_at, deleted_at, trust_level) on content.products to anon;

-- Standard and workflow column comments (DATABASE_DESIGN §2, §10.1), as for the other content tables.
do $$
declare
  v_col record;
begin
  for v_col in
    select c.column_name, v.txt
      from information_schema.columns c
      join (values
        ('id', 'Row id.'),
        ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
        ('geo_unit_id', 'Lowest applicable geography (geo.geo_units.id) in the same district; null = district level (always null in slice 1).'),
        ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS. Null = district level.'),
        ('status', 'Publication workflow: draft | in_review | approved | published | withdrawn. Only published rows reach the public site.'),
        ('approved_by', 'auth.users id that approved the item (set by trigger from the session).'),
        ('approved_at', 'When the item was approved (set by trigger).'),
        ('published_by', 'auth.users id that published the item (set by trigger from the session).'),
        ('published_at', 'When the item was published (set by trigger).'),
        ('record_status', 'active | inactive | merged | deleted.'),
        ('trust_level', 'Trust ladder (ADR-08); follows the workflow: approved -> approved, published -> published.'),
        ('data_class', 'Data classification; public content (shown only once published).'),
        ('source_system', 'Origin of the row: portal unless loaded (e.g. drda_submission for the DRDA product list).'),
        ('source_record_id', 'Id in the source system, when loaded (stable, e.g. <batch id>:product:<serial>).'),
        ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
        ('created_at', 'When the row was created.'),
        ('created_by', 'auth.users id that created the row; null for system processes.'),
        ('updated_at', 'When the row was last changed.'),
        ('updated_by', 'auth.users id that last changed the row; null for system processes.'),
        ('row_version', 'Optimistic-locking counter, incremented on every update.'),
        ('deleted_at', 'Soft-delete time; hard delete only via an approved purge.')
      ) as v(col, txt) on v.col = c.column_name
     where c.table_schema = 'content' and c.table_name = 'products'
       and col_description('content.products'::regclass, c.ordinal_position::int) is null
  loop
    execute format('comment on column content.products.%I is %L', v_col.column_name, v_col.txt);
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------
-- Configuration: SHG, FPO and VO records may be linked as a product's producer (DATABASE_DESIGN §4.5.1).
-- ---------------------------------------------------------------------------------------------
update inst.institution_types
   set link_roles = array_append(link_roles, 'product_producer')
 where code in ('shg', 'fpo', 'vo') and not ('product_producer' = any (link_roles));

-- ---------------------------------------------------------------------------------------------
-- mkt.lots.product_id: the foreign key deferred by OPEN_DECISIONS #145 (the column is null everywhere).
-- ---------------------------------------------------------------------------------------------
alter table mkt.lots add constraint lots_product_fk foreign key (product_id) references content.products (id) not valid;
alter table mkt.lots validate constraint lots_product_fk;
comment on column mkt.lots.product_id is 'content.products id of an SHG product lot (foreign key since the product catalogue, 30-Nov-2026; OPEN_DECISIONS #145). Still null in this slice: product lots use a commodity of kind product.';
