-- Module: content (public site) · Published SHG products on the public "Buy from SHGs" pages (/products, /products/{slug};
-- DATABASE_DESIGN §10.3, PUBLIC_WEBSITE_SITEMAP "Product pages"). Security invoker and anon only, like every public_site
-- function: the anon policy of content.products (published rows of a site-enabled district) and its column grants decide
-- every row and column. The producer group is never returned: no institution link, no consent record, no staff column
-- (ADR-19); the producer type and the district are public. Read-only: there is no enquiry form (CLAUDE.md principle 10,
-- OPEN_DECISIONS #141): buyers contact the DRDA.

create function public_site.product_categories(p_code text)
returns table (key text, name_en text, name_te text, icon text, tone text, seq integer, n bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.value ->> 'key', coalesce(e.value ->> 'name_en', e.value ->> 'key'), e.value ->> 'name_te', e.value ->> 'icon',
         e.value ->> 'tone', e.ordinality::integer,
         (select count(*) from content.products p
           where p.district_id = d.id and p.category = e.value ->> 'key' and p.status = 'published' and p.deleted_at is null)
    from core.districts d
    cross join lateral jsonb_array_elements(
           case when jsonb_typeof(authz.public_setting('public_site.product_categories', d.id)) = 'array'
                then authz.public_setting('public_site.product_categories', d.id) else '[]'::jsonb end) with ordinality e
   where d.code = p_code and d.deleted_at is null
     and jsonb_typeof(e.value) = 'object' and (e.value ->> 'key') ~ '^[a-z][a-z0-9_]{0,39}$'
   order by e.ordinality;
$$;

comment on function public_site.product_categories(text) is 'Product categories of a public site in display order (core.settings public_site.product_categories through authz.public_setting: only for a site-enabled district) with the number of published products in each.';

create function public_site.products(p_code text)
returns table (id uuid, slug text, category text, name_en text, name_te text, description_en text, description_te text,
               unit_en text, unit_te text, price_inr numeric, min_order_en text, min_order_te text, availability_en text,
               availability_te text, producer_type text, note_en text, note_te text, image_bucket text, image_path text,
               image_width integer, image_height integer, image_alt_en text, image_alt_te text, sort_order integer,
               published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.slug, p.category, p.name_en, p.name_te, p.description_en, p.description_te, p.unit_en, p.unit_te, p.price_inr,
         p.min_order_en, p.min_order_te, p.availability_en, p.availability_te, p.producer_type, p.note_en, p.note_te,
         m.storage_bucket, m.storage_path, m.width, m.height, m.alt_en, m.alt_te, p.sort_order, p.published_at, p.updated_at
    from content.products p
    join core.districts d on d.id = p.district_id
    left join content.media m on m.id = p.image_media_id and m.kind = 'image' and m.status = 'published' and m.deleted_at is null
   where d.code = p_code and d.deleted_at is null and p.status = 'published' and p.deleted_at is null
   order by p.category, p.sort_order, p.name_en, p.id;
$$;

comment on function public_site.products(text) is 'Published products of a public site: name, category, one-line description, unit, price (null = price on request from the DRDA), minimum order, availability, producer type (SHG | FPO | VO), note and the published photo. Never the producer group, its place, the consent record or a staff column.';

create function public_site.product(p_code text, p_slug text)
returns table (id uuid, slug text, category text, name_en text, name_te text, description_en text, description_te text,
               unit_en text, unit_te text, price_inr numeric, min_order_en text, min_order_te text, availability_en text,
               availability_te text, producer_type text, note_en text, note_te text, image_bucket text, image_path text,
               image_width integer, image_height integer, image_alt_en text, image_alt_te text, sort_order integer,
               published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select x.*
    from public_site.products(p_code) x
   where p_slug is not null and x.slug = p_slug;
$$;

comment on function public_site.product(text, text) is 'One published product of a public site by its slug (the product page /products/{slug}); no row = not published (404). Same columns as public_site.products.';

revoke execute on function public_site.product_categories(text), public_site.products(text), public_site.product(text, text) from public;
grant execute on function public_site.product_categories(text), public_site.products(text), public_site.product(text, text)
  to anon, service_role;
