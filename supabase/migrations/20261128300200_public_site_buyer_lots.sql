-- Module: market (public site) · Published buyer lots on the public "For buyers" pages (ADR-19, DATABASE_DESIGN §14.6.1,
-- OPEN_DECISIONS #140). anon has NO usage on schema mkt and no grant on any mkt table. The public site calls the
-- security-invoker public_site.buyer_lots / buyer_lot (anon only, like every public_site function), which read through ONE
-- narrow security-definer helper, authz.public_buyer_lots: published, live lots of a site-enabled district, with the fixed
-- public column list of mkt.public_lot_projection (no producer reference, mandal, village, geography, producer count,
-- internal note or staff name; location per the district's mkt.buyer.reveal_level). Read-only: there is no enquiry form
-- and no mkt.submit_enquiry in this slice (CLAUDE.md principle 10; OPEN_DECISIONS #141).

create function authz.public_buyer_lots(p_district_id uuid, p_lot_code text)
returns table (code text, kind text, commodity_code text, commodity_name_en text, commodity_name_te text, variety text, stage text,
               qty_low_t numeric, qty_high_t numeric, qty_t numeric, qty_per text, capacity_text text, months smallint[],
               season_year smallint, grade text, certifications text[], packing text, link_page text, location_level text,
               location_name_en text, location_name_te text, checked_on date, published_at timestamptz, updated_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select x.*
    from mkt.public_lot_projection(p_district_id, p_lot_code, true) x
   where authz.public_site_enabled(p_district_id);
$$;

comment on function authz.public_buyer_lots(uuid, text) is 'Published buyer lots of a site-enabled district for the public site (ADR-19): lot code null = all, else one. Security definer (anon has no access to schema mkt); returns ONLY the public columns of mkt.public_lot_projection: no producer, mandal, village, geography, count, note or staff name. No rows for other districts.';

revoke execute on function authz.public_buyer_lots(uuid, text) from public;
grant execute on function authz.public_buyer_lots(uuid, text) to anon, service_role;

create function public_site.buyer_lots(p_code text)
returns table (code text, kind text, commodity_code text, commodity_name_en text, commodity_name_te text, variety text, stage text,
               qty_low_t numeric, qty_high_t numeric, qty_t numeric, qty_per text, capacity_text text, months smallint[],
               season_year smallint, grade text, certifications text[], packing text, link_page text, location_level text,
               location_name_en text, location_name_te text, checked_on date, published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.*
    from core.districts d
    cross join lateral authz.public_buyer_lots(d.id, null) l
   where d.code = p_code and d.deleted_at is null;
$$;

comment on function public_site.buyer_lots(text) is 'Published buyer lots of a public site ("For buyers", ADR-19): code, item, stage, quantity (range when expected, exact tonnes when in stock), months, quality, certifications, packing and the location at the district''s reveal level. Never a producer reference, mandal, village or producer count.';

create function public_site.buyer_lot(p_code text, p_lot_code text)
returns table (code text, kind text, commodity_code text, commodity_name_en text, commodity_name_te text, variety text, stage text,
               qty_low_t numeric, qty_high_t numeric, qty_t numeric, qty_per text, capacity_text text, months smallint[],
               season_year smallint, grade text, certifications text[], packing text, link_page text, location_level text,
               location_name_en text, location_name_te text, checked_on date, published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.*
    from core.districts d
    cross join lateral authz.public_buyer_lots(d.id, p_lot_code) l
   where d.code = p_code and d.deleted_at is null and p_lot_code is not null;
$$;

comment on function public_site.buyer_lot(text, text) is 'One published buyer lot of a public site by its lot code (the lot page /for-buyers/{lot-code}); no row = not published (404). Same public columns as public_site.buyer_lots.';

revoke execute on function public_site.buyer_lots(text), public_site.buyer_lot(text, text) from public;
grant execute on function public_site.buyer_lots(text), public_site.buyer_lot(text, text) to anon, service_role;
