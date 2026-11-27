-- Module: market · Staff functions of the buyer hub, slice 1 (DATABASE_DESIGN §14.6.1; ADR-19). Production calls them with
-- supabase-js `.schema('portal').rpc(...)` under the user's session; the local stand-in calls the same functions in PGlite
-- with the same claims (ADR-22). The schema mkt stays unexposed.
-- Every portal function is SECURITY INVOKER: RLS and the guards (mkt.tg_lot_guard, mkt.tg_enquiry_guard) decide every row
-- and step. The only security-definer functions are mkt.reveal_contact (the contact columns have no user grant; it checks
-- the read permission over the row and writes an audit event) and mkt.record_history (reads audit.events for one record
-- the caller may read). Inputs are validated here as well as in the portal's Zod schemas; no SQL is built from input.
-- Dates are IST.

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------
create function mkt.district_id(p_district_code text)
returns uuid
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select d.id into v_id from core.districts d where d.code = p_district_code and d.deleted_at is null;
  if v_id is null then
    raise exception using errcode = '42501', message = 'mkt: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function mkt.district_id(text) is 'District id for a code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function mkt.reveal_level(p_district_id uuid)
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select case when core.setting('mkt.buyer.reveal_level', p_district_id) #>> '{}' = 'state' then 'state' else 'district' end;
$$;

comment on function mkt.reveal_level(uuid) is 'Effective reveal level of a district for "For buyers" (core.settings mkt.buyer.reveal_level): state when set to state, else district (the default; finer levels need a new ADR, ADR-19).';

-- The public column list of a lot (ADR-19): NO producer reference, mandal, village, geography, producer count, internal
-- note or staff name. Used by the public site (through authz.public_buyer_lots, published only) and by the portal preview.
create function mkt.public_lot_projection(p_district_id uuid, p_lot_code text, p_published_only boolean)
returns table (code text, kind text, commodity_code text, commodity_name_en text, commodity_name_te text, variety text, stage text,
               qty_low_t numeric, qty_high_t numeric, qty_t numeric, qty_per text, capacity_text text, months smallint[],
               season_year smallint, grade text, certifications text[], packing text, link_page text, location_level text,
               location_name_en text, location_name_te text, checked_on date, published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.code, l.kind, c.code, c.name_en, c.name_te, l.variety, l.stage, l.qty_low_t, l.qty_high_t, l.qty_t, l.qty_per,
         l.capacity_text, l.months, l.season_year, l.grade, l.certifications, l.packing, l.link_page,
         mkt.reveal_level(d.id),
         case when mkt.reveal_level(d.id) = 'district' then d.name_en end,
         case when mkt.reveal_level(d.id) = 'district' then d.name_te end,
         (l.verified_at at time zone 'Asia/Kolkata')::date, l.published_at, l.updated_at
    from mkt.lots l
    join mkt.commodities c on c.id = l.commodity_id
    join core.districts d on d.id = l.district_id
   where l.district_id = p_district_id and l.deleted_at is null and d.deleted_at is null
     and (p_lot_code is null or l.code = p_lot_code)
     and (not p_published_only or l.status = 'published')
   order by l.kind, (l.stage = 'stock') desc nulls last, c.sort_order, c.name_en, l.code;
$$;

comment on function mkt.public_lot_projection(uuid, text, boolean) is 'The public columns of the lots of a district (ADR-19, DATABASE_DESIGN §14.6.1): code, kind, commodity, variety, stage, quantities, months, season, grade, certifications, packing, link page, location by the district''s reveal level (district names, or null for state), checked date, published and updated times. Never a producer, mandal, village, geography, count, note or staff name. Security invoker: the public site calls it through the definer helper authz.public_buyer_lots (published only); the portal preview through RLS.';

-- Contact of a buyer or an enquiry: the only way to read the restricted contact columns (no user grant on them).
create function mkt.reveal_contact(p_kind text, p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_row record;
begin
  if p_kind = 'enquiry' then
    select e.district_id, e.geo_path, e.contact_name as name, e.contact_phone as phone, e.contact_email as email into v_row
      from mkt.enquiries e where e.id = p_id and e.deleted_at is null;
    if not found or not authz.can('mkt.enquiry.read', v_row.district_id, v_row.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: contact not found in your scope';
    end if;
    perform audit.log_event('mkt_contact_viewed', 'mkt.enquiries', p_id::text, v_row.district_id, jsonb_build_object('kind', 'enquiry'));
  elsif p_kind = 'buyer' then
    select b.district_id, b.geo_path, null::text as name, b.contact_phone as phone, b.contact_email as email into v_row
      from mkt.buyers b where b.id = p_id and b.deleted_at is null;
    if not found or not authz.can('mkt.buyer.read', v_row.district_id, v_row.geo_path) then
      raise exception using errcode = '42501', message = 'mkt: contact not found in your scope';
    end if;
    perform audit.log_event('mkt_contact_viewed', 'mkt.buyers', p_id::text, v_row.district_id, jsonb_build_object('kind', 'buyer'));
  else
    raise exception using errcode = '22023', message = 'mkt: unknown contact kind';
  end if;
  return jsonb_build_object('name', v_row.name, 'phone', v_row.phone, 'email', v_row.email);
end;
$$;

comment on function mkt.reveal_contact(text, uuid) is 'Security definer (the contact columns have no user grant, SECURITY_DESIGN §6): the full contact of one enquiry (mkt.enquiry.read over the row) or buyer (mkt.buyer.read), written to the audit log as mkt_contact_viewed. 42501 when the row is not in the caller''s scope.';

-- History of one lot or enquiry (and its producer entries or matches) from the audit log.
create function mkt.record_history(p_kind text, p_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with root as (
    select 'lot'::text as t, l.id from mkt.lots l
     where p_kind = 'lot' and l.id = p_id and authz.can('mkt.lot.read', l.district_id, l.geo_path)
    union all
    select 'enquiry', e.id from mkt.enquiries e
     where p_kind = 'enquiry' and e.id = p_id and authz.can('mkt.enquiry.read', e.district_id, e.geo_path)
  ),
  items as (
    select r.t, case r.t when 'lot' then 'mkt.lots' else 'mkt.enquiries' end as entity, r.id from root r
    union all select 'producer', 'mkt.lot_producers', p.id from mkt.lot_producers p join root r on r.t = 'lot' and p.lot_id = r.id
    union all select 'match', 'mkt.lot_matches', m.id from mkt.lot_matches m join root r on r.t = 'enquiry' and m.enquiry_id = r.id
  ),
  ev as (
    select i.t, i.id, e.at, e.action, e.after, e.actor_user_id, e.entity_type, e.entity_id,
           array(select k from jsonb_object_keys(coalesce(e.after, '{}'::jsonb)) k
                  where k not in ('status', 'trust_level', 'verified_by', 'verified_at', 'check_note', 'published_by', 'published_at',
                                  'withdrawn_by', 'withdrawn_at', 'withdrawn_reason', 'geo_path', 'deleted_at',
                                  'stage', 'introduced_by', 'introduced_at', 'closed_at', 'closed_reason', 'buyer_checked_by',
                                  'buyer_checked_at', 'buyer_check_note', 'contact_name_masked', 'contact_phone_masked',
                                  'contact_email_masked', 'commodity_id', 'matched_by', 'matched_at', 'district_id')
                    and not (k = 'geo_unit_id' and i.t in ('producer', 'match'))
                  order by k) as content
      from items i
      join audit.events e on e.entity_type = i.entity and e.entity_id = i.id::text
     where e.action in ('insert', 'update', 'mkt_contact_viewed')
  ),
  typed as (
    select ev.*,
           case
             when ev.action = 'mkt_contact_viewed' then 'contact_viewed'
             when ev.action = 'insert' then case ev.t when 'producer' then 'producer_added' when 'match' then 'match_added' else 'created' end
             when ev.after ->> 'deleted_at' is not null then case ev.t when 'producer' then 'producer_removed' when 'match' then 'match_removed' else 'removed' end
             when cardinality(ev.content) > 0 then 'edited'
             when ev.after ->> 'status' = 'published' then 'published'
             when ev.after ->> 'status' = 'withdrawn' then 'withdrawn'
             when ev.after ? 'verified_at' and ev.after ->> 'verified_at' is not null then 'checked'
             when ev.after ? 'verified_at' then 'unchecked'
             when ev.after ->> 'stage' = 'closed' then 'closed'
             when ev.after ? 'stage' then 'stage'
             when ev.after ->> 'buyer_checked_at' is not null then 'buyer_checked'
             else 'edited'
           end as kind
      from ev
  )
  select t.t, t.id, t.at, t.kind,
         case when t.kind = 'edited' then t.content else '{}'::text[] end,
         case t.kind
           when 'withdrawn' then t.after ->> 'withdrawn_reason'
           when 'checked' then t.after ->> 'check_note'
           when 'closed' then t.after ->> 'closed_reason'
           when 'stage' then t.after ->> 'stage'
           when 'buyer_checked' then t.after ->> 'buyer_check_note'
           when 'removed' then (select n.after ->> 'reason' from audit.events n
                                 where n.action = 'mkt_entry_removed' and n.entity_type = t.entity_type and n.entity_id = t.entity_id
                                 order by n.at desc limit 1)
           when 'producer_removed' then (select n.after ->> 'reason' from audit.events n
                                 where n.action = 'mkt_entry_removed' and n.entity_type = t.entity_type and n.entity_id = t.entity_id
                                 order by n.at desc limit 1)
           when 'match_removed' then (select n.after ->> 'reason' from audit.events n
                                 where n.action = 'mkt_entry_removed' and n.entity_type = t.entity_type and n.entity_id = t.entity_id
                                 order by n.at desc limit 1)
         end,
         case when t.actor_user_id = auth.uid() or authz.can_read_profile(t.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = t.actor_user_id) end
    from typed t
   where not (t.kind = 'edited' and cardinality(t.content) = 0) -- a place cascade from the lot is not an edit
   order by t.at desc, t.action desc
   limit 300;
$$;

comment on function mkt.record_history(text, uuid) is 'Security definer (audit.events has no user grants). Events of one lot (mkt.lot.read over it) with its producer entries, or of one enquiry (mkt.enquiry.read) with its matches: created, edited (changed column names only, never values), checked / unchecked / published / withdrawn, buyer checked, stage moves, closed, producers and matches added or removed (with the reason), contact viewed. Actor names only when the caller may read the profile or is the actor. Latest 300.';

revoke execute on function mkt.district_id(text), mkt.reveal_level(uuid), mkt.public_lot_projection(uuid, text, boolean),
  mkt.reveal_contact(text, uuid), mkt.record_history(text, uuid) from public;
grant execute on function mkt.district_id(text), mkt.reveal_level(uuid), mkt.public_lot_projection(uuid, text, boolean),
  mkt.reveal_contact(text, uuid), mkt.record_history(text, uuid) to authenticated, service_role;

-- =============================================================================================
-- Overview and commodities
-- =============================================================================================
create function portal.mkt_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id, x.code, x.name_en, x.name_te, x.status from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  lots as (
    select l.kind, l.status, l.verified_at from mkt.lots l join d on l.district_id = d.id where l.deleted_at is null
  ),
  enq as (
    select e.stage, e.buyer_checked_at from mkt.enquiries e join d on e.district_id = d.id where e.deleted_at is null
  )
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'reveal_level', mkt.reveal_level(d.id),
    'lots', (select jsonb_build_object(
        'total', count(*),
        'to_check', count(*) filter (where status = 'draft' and verified_at is null),
        'checked', count(*) filter (where status = 'draft' and verified_at is not null),
        'published', count(*) filter (where status = 'published'),
        'withdrawn', count(*) filter (where status = 'withdrawn'),
        'produce', count(*) filter (where kind = 'produce' and status = 'published'),
        'product', count(*) filter (where kind = 'product' and status = 'published'),
        'service', count(*) filter (where kind = 'service' and status = 'published')) from lots),
    'enquiries', (select jsonb_build_object(
        'total', count(*),
        'open', count(*) filter (where stage not in ('delivered', 'closed')),
        'unchecked', count(*) filter (where stage = 'enquiry' and buyer_checked_at is null),
        'enquiry', count(*) filter (where stage = 'enquiry'),
        'matched', count(*) filter (where stage = 'matched'),
        'introduced', count(*) filter (where stage = 'introduced'),
        'sample', count(*) filter (where stage = 'sample'),
        'order', count(*) filter (where stage = 'order'),
        'delivered', count(*) filter (where stage = 'delivered'),
        'closed', count(*) filter (where stage = 'closed')) from enq),
    'buyers', (select count(*) from mkt.buyers b where b.district_id = d.id and b.deleted_at is null and b.record_status = 'active'),
    'commodities', (select count(*) from mkt.commodities c where c.deleted_at is null and c.record_status = 'active')
  )
    from d;
$$;

comment on function portal.mkt_overview(text) is 'Buyer hub overview of a district (security invoker; rows the caller can see): lots by status (to check, checked drafts, published, withdrawn) and published by kind, enquiries by stage (and unchecked buyers), active buyers and commodities, the reveal level. null = district not visible.';

create function portal.mkt_commodities(p_include_inactive boolean)
returns table (id uuid, code text, kind text, name_en text, name_te text, source_note text, sort_order integer, record_status text,
               lots bigint, row_version integer, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.code, c.kind, c.name_en, c.name_te, c.source_note, c.sort_order, c.record_status,
         (select count(*) from mkt.lots l where l.commodity_id = c.id and l.deleted_at is null), c.row_version, c.updated_at
    from mkt.commodities c
   where c.deleted_at is null and (coalesce(p_include_inactive, false) or c.record_status = 'active')
   order by c.kind, c.sort_order, c.name_en;
$$;

comment on function portal.mkt_commodities(boolean) is 'The commodity register (platform vocabulary), active only unless asked, with the number of lots the caller can see per commodity. Security invoker.';

create function portal.mkt_save_commodity(p_id uuid, p_row_version integer, p_code text, p_kind text, p_name_en text, p_name_te text,
                                          p_source_note text, p_sort_order integer, p_active boolean)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_old record;
begin
  if not authz.can('mkt.commodity.manage', null, null) then
    raise exception using errcode = '42501', message = 'mkt: the commodity register needs mkt.commodity.manage';
  end if;
  if nullif(btrim(p_name_en), '') is null then
    raise exception using errcode = '22023', message = 'mkt: the English name is required';
  end if;
  if p_id is null then
    if p_code is null or p_code !~ '^[a-z][a-z0-9_]{1,39}$' then
      raise exception using errcode = '22023', message = 'mkt: the code must be 2-40 lower-case letters, digits or _';
    end if;
    if p_kind is null or p_kind not in ('produce', 'product', 'service') then
      raise exception using errcode = '22023', message = 'mkt: unknown commodity kind';
    end if;
    if exists (select 1 from mkt.commodities c where c.code = p_code and c.deleted_at is null) then
      raise exception using errcode = '23505', message = 'mkt: a commodity with this code exists';
    end if;
    return query
      insert into mkt.commodities as c (code, kind, name_en, name_te, source_note, sort_order, record_status)
      values (p_code, p_kind, btrim(p_name_en), nullif(btrim(p_name_te), ''), nullif(btrim(p_source_note), ''), coalesce(p_sort_order, 100),
              case when coalesce(p_active, true) then 'active' else 'inactive' end)
      returning c.id;
    return;
  end if;
  select c.row_version, c.code, c.kind into v_old from mkt.commodities c where c.id = p_id and c.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'mkt: commodity not found';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'mkt: someone else changed this entry; reload it';
  end if;
  if (p_code is not null and p_code <> v_old.code) or (p_kind is not null and p_kind <> v_old.kind) then
    raise exception using errcode = '22023', message = 'mkt: the code and kind of a commodity are fixed';
  end if;
  return query
    update mkt.commodities as c
       set name_en = btrim(p_name_en), name_te = nullif(btrim(p_name_te), ''), source_note = nullif(btrim(p_source_note), ''),
           sort_order = coalesce(p_sort_order, c.sort_order),
           record_status = case when coalesce(p_active, true) then 'active' else 'inactive' end
     where c.id = p_id
    returning c.id;
end;
$$;

comment on function portal.mkt_save_commodity(uuid, integer, text, text, text, text, text, integer, boolean) is 'Adds (id null) or changes a commodity of the platform register (mkt.commodity.manage, state level). Code and kind are fixed; inactive = not offered for new lots. Security invoker.';

-- =============================================================================================
-- Lots
-- =============================================================================================
create function portal.mkt_lots(p_district_code text, p_id uuid)
returns table (id uuid, code text, kind text, commodity_id uuid, commodity_code text, commodity_name_en text, commodity_name_te text,
               variety text, stage text, qty_low_t numeric, qty_high_t numeric, qty_t numeric, qty_per text, capacity_text text,
               months smallint[], season_year smallint, grade text, certifications text[], packing text, link_page text, notes text,
               status text, geo_unit_id uuid, place_level text, place_name_en text, place_name_te text, mandal_id uuid,
               mandal_name_en text, mandal_name_te text, producers bigint, enquiries bigint, trust_level text, verified_at timestamptz,
               verified_by_name text, check_note text, checked_by_me boolean, published_at timestamptz, published_by_name text,
               withdrawn_at timestamptz, withdrawn_by_name text, withdrawn_reason text, last_changed_by_me boolean,
               row_version integer, created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select l.id, l.code, l.kind, l.commodity_id, c.code, c.name_en, c.name_te, l.variety, l.stage, l.qty_low_t, l.qty_high_t, l.qty_t,
         l.qty_per, l.capacity_text, l.months, l.season_year, l.grade, l.certifications, l.packing, l.link_page, l.notes, l.status,
         l.geo_unit_id, g.level, g.name_en, g.name_te, m.id, m.name_en, m.name_te,
         (select count(*) from mkt.lot_producers p where p.lot_id = l.id and p.deleted_at is null),
         (select count(*) from mkt.enquiries e where e.lot_id = l.id and e.deleted_at is null),
         l.trust_level::text, l.verified_at, vb.full_name, l.check_note, l.verified_by = auth.uid(), l.published_at, pb.full_name,
         l.withdrawn_at, wb.full_name, l.withdrawn_reason, coalesce(l.updated_by, l.created_by) = auth.uid(), l.row_version,
         l.created_at, l.updated_at, ub.full_name
    from mkt.lots l
    join core.districts d on d.id = l.district_id
    left join mkt.commodities c on c.id = l.commodity_id
    left join geo.geo_units g on g.id = l.geo_unit_id
    left join geo.geo_units m on m.district_id = l.district_id and m.level = 'mandal' and l.geo_path operator(extensions.<@) m.path
    left join iam.profiles vb on vb.id = l.verified_by
    left join iam.profiles pb on pb.id = l.published_by
    left join iam.profiles wb on wb.id = l.withdrawn_by
    left join iam.profiles ub on ub.id = l.updated_by
   where d.code = p_district_code and d.deleted_at is null and l.deleted_at is null
     and (p_id is null or l.id = p_id)
   order by case l.status when 'draft' then 0 when 'published' then 1 else 2 end, l.updated_at desc, l.code;
$$;

comment on function portal.mkt_lots(text, uuid) is 'Lots of a district the caller can see (id null = all, else one) with the commodity, the INTERNAL place and mandal, producer and enquiry counts, the check / publish / withdraw stamps with names and whether the caller checked it or changed it last. Security invoker.';

create function portal.mkt_save_lot(
  p_district_code text, p_id uuid, p_row_version integer, p_kind text, p_commodity_id uuid, p_geo_unit_id uuid, p_variety text,
  p_stage text, p_qty_low_t numeric, p_qty_high_t numeric, p_qty_t numeric, p_qty_per text, p_capacity_text text, p_months jsonb,
  p_season_year integer, p_grade text, p_certifications jsonb, p_packing text, p_link_page text, p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_stage    text := case when p_kind = 'service' then null else p_stage end;
  v_low      numeric := case when p_kind <> 'service' and p_stage = 'expected' then p_qty_low_t end;
  v_high     numeric := case when p_kind <> 'service' and p_stage = 'expected' then p_qty_high_t end;
  v_qty      numeric := case when p_kind <> 'service' and p_stage = 'stock' then p_qty_t end;
  v_capacity text := case when p_kind = 'service' then nullif(btrim(p_capacity_text), '') end;
  v_months   smallint[];
  v_certs    text[];
  v_old      record;
begin
  if p_kind is null or p_kind not in ('produce', 'product', 'service') then
    raise exception using errcode = '22023', message = 'mkt: unknown lot kind';
  end if;
  if not exists (select 1 from mkt.commodities c where c.id = p_commodity_id and c.deleted_at is null and c.kind = p_kind) then
    raise exception using errcode = '22023', message = 'mkt: choose a commodity of this kind from the register';
  end if;
  if p_geo_unit_id is null or not exists (
       select 1 from geo.geo_units g
        where g.id = p_geo_unit_id and g.district_id = v_district and g.level in ('mandal', 'village')
          and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'mkt: the place must be a current mandal or village of this district in your scope';
  end if;
  if p_kind <> 'service' then
    if v_stage is null or v_stage not in ('expected', 'stock') then
      raise exception using errcode = '22023', message = 'mkt: say whether the lot is expected or in stock';
    end if;
    if v_stage = 'expected' and (v_low is null or v_high is null or v_low <= 0 or v_low > v_high) then
      raise exception using errcode = '22023', message = 'mkt: an expected lot needs a range in tonnes (low <= high)';
    end if;
    if v_stage = 'stock' and (v_qty is null or v_qty <= 0) then
      raise exception using errcode = '22023', message = 'mkt: a lot in stock needs the exact tonnes in hand';
    end if;
  elsif v_capacity is null then
    raise exception using errcode = '22023', message = 'mkt: a service needs its capacity in words';
  end if;
  if p_qty_per is not null and p_qty_per not in ('week', 'month') then
    raise exception using errcode = '22023', message = 'mkt: unknown supply period';
  end if;
  -- A JSON text sent as a jsonb string (PostgREST) is read as the JSON it holds.
  if jsonb_typeof(p_months) = 'string' then p_months := (p_months #>> '{}')::jsonb; end if;
  if jsonb_typeof(p_certifications) = 'string' then p_certifications := (p_certifications #>> '{}')::jsonb; end if;
  if p_months is null or jsonb_typeof(p_months) <> 'array' then
    raise exception using errcode = '22023', message = 'mkt: choose the months of availability';
  end if;
  select array_agg(distinct x.v::smallint order by x.v::smallint) into v_months
    from jsonb_array_elements_text(p_months) as x(v) where x.v ~ '^(1[0-2]|[1-9])$';
  if v_months is null or cardinality(v_months) <> jsonb_array_length(p_months) then
    raise exception using errcode = '22023', message = 'mkt: months are 1 to 12, each once';
  end if;
  if p_season_year is null or p_season_year not between 2020 and 2100 then
    raise exception using errcode = '22023', message = 'mkt: the season year is not valid';
  end if;
  if p_certifications is not null and jsonb_typeof(p_certifications) <> 'array' then
    raise exception using errcode = '22023', message = 'mkt: certifications are a list';
  end if;
  v_certs := coalesce(array(select btrim(x.v) from jsonb_array_elements_text(coalesce(p_certifications, '[]'::jsonb)) as x(v)
                             where btrim(x.v) <> ''), '{}'::text[]);
  if cardinality(v_certs) > 10 or not mkt.labels_ok(v_certs, 80) then
    raise exception using errcode = '22023', message = 'mkt: up to 10 certifications of up to 80 characters';
  end if;
  if p_link_page is not null and p_link_page !~ '^[a-z0-9-]{1,40}$' then
    raise exception using errcode = '22023', message = 'mkt: the page link is not a page key';
  end if;

  if p_id is null then
    return query
      insert into mkt.lots as l (district_id, geo_unit_id, kind, commodity_id, variety, stage, qty_low_t, qty_high_t, qty_t, qty_per,
                                 capacity_text, months, season_year, grade, certifications, packing, link_page, notes, code)
      values (v_district, p_geo_unit_id, p_kind, p_commodity_id, nullif(btrim(p_variety), ''), v_stage, v_low, v_high, v_qty, p_qty_per,
              v_capacity, v_months, p_season_year::smallint, nullif(btrim(p_grade), ''), v_certs, nullif(btrim(p_packing), ''),
              nullif(btrim(p_link_page), ''), nullif(btrim(p_notes), ''), 'pending')
      returning l.id;
    return;
  end if;

  select l.row_version, l.district_id, l.kind, l.commodity_id into v_old from mkt.lots l where l.id = p_id and l.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'mkt: lot not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'mkt: someone else changed this entry; reload it';
  end if;
  if v_old.kind <> p_kind or v_old.commodity_id <> p_commodity_id then
    raise exception using errcode = '22023', message = 'mkt: the kind and commodity of a lot are fixed (enter a new lot instead)';
  end if;
  return query
    update mkt.lots as l
       set geo_unit_id = p_geo_unit_id, variety = nullif(btrim(p_variety), ''), stage = v_stage, qty_low_t = v_low, qty_high_t = v_high,
           qty_t = v_qty, qty_per = p_qty_per, capacity_text = v_capacity, months = v_months, season_year = p_season_year::smallint,
           grade = nullif(btrim(p_grade), ''), certifications = v_certs, packing = nullif(btrim(p_packing), ''),
           link_page = nullif(btrim(p_link_page), ''), notes = nullif(btrim(p_notes), '')
     where l.id = p_id
    returning l.id;
  if not found then
    raise exception using errcode = '42501', message = 'mkt: you cannot change this lot';
  end if;
end;
$$;

comment on function portal.mkt_save_lot(text, uuid, integer, text, uuid, uuid, text, text, numeric, numeric, numeric, text, text, jsonb, integer, text, jsonb, text, text, text) is 'Enters (id null) or changes a lot: kind, commodity of that kind (fixed after insert), internal place (a current mandal or village of the district the caller reaches), the quantity rule (expected = range, stock = exact tonnes, service = capacity), months (JSON array 1-12), season year, grade, certifications (JSON array), packing, page link and notes. Any change makes it an unchecked draft (mkt.tg_lot_guard; refused while published). row_version mismatch = 40001. Security invoker.';

create function portal.mkt_lot_step(p_district_code text, p_id uuid, p_step text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_status   text;
begin
  if p_step is null or p_step not in ('check', 'uncheck', 'publish', 'withdraw') then
    raise exception using errcode = '22023', message = 'mkt: unknown lot step';
  end if;
  if p_note is not null and length(p_note) > 500 then
    raise exception using errcode = '22023', message = 'mkt: the note is too long (500 characters)';
  end if;
  if not exists (select 1 from mkt.lots l where l.id = p_id and l.district_id = v_district and l.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: lot not found in your scope';
  end if;
  if p_step = 'withdraw' and nullif(btrim(p_note), '') is null then
    raise exception using errcode = '22023', message = 'mkt: a reason is required to withdraw a lot';
  end if;
  if p_step = 'check' and exists (select 1 from mkt.lots l where l.id = p_id and l.verified_at is not null) then
    raise exception using errcode = '22023', message = 'mkt: this lot is already checked';
  end if;
  if p_step = 'uncheck' and exists (select 1 from mkt.lots l where l.id = p_id and l.verified_at is null) then
    raise exception using errcode = '22023', message = 'mkt: this lot is not checked';
  end if;
  case p_step
    when 'check' then
      update mkt.lots set verified_at = now(), check_note = p_note where id = p_id returning status into v_status;
    when 'uncheck' then
      update mkt.lots set verified_at = null where id = p_id returning status into v_status;
    when 'publish' then
      update mkt.lots set status = 'published' where id = p_id returning status into v_status;
    else
      update mkt.lots set status = 'withdrawn', withdrawn_reason = p_note where id = p_id returning status into v_status;
  end case;
  if v_status is null then
    raise exception using errcode = '42501', message = 'mkt: you cannot take this step on this lot';
  end if;
  return v_status;
end;
$$;

comment on function portal.mkt_lot_step(text, uuid, text, text) is 'One workflow step of a lot: check (mkt.lot.check, not your own last change; note = what was confirmed), uncheck, publish (mkt.lot.publish, checked, not by the checker) or withdraw (mkt.lot.publish, reason required). mkt.tg_lot_guard decides; returns the new status. Security invoker.';

create function portal.mkt_remove_lot(p_district_code text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
begin
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'mkt: a reason (up to 500 characters) is required';
  end if;
  if not exists (select 1 from mkt.lots l where l.id = p_id and l.district_id = v_district and l.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: lot not found in your scope';
  end if;
  update mkt.lots set deleted_at = now() where id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'mkt: you cannot remove this lot';
  end if;
  perform audit.log_event('mkt_entry_removed', 'mkt.lots', p_id::text, v_district, jsonb_build_object('reason', v_reason));
  return true;
end;
$$;

comment on function portal.mkt_remove_lot(text, uuid, text) is 'Soft-deletes a draft or withdrawn lot entered by mistake (mkt.lot.update; refused while published) with a reason written to the audit log (mkt_entry_removed). Security invoker.';

create function portal.mkt_lot_producers(p_district_code text, p_lot_id uuid)
returns table (id uuid, lot_id uuid, institution_id uuid, type_code text, name_en text, name_te text, official_code text, status text,
               mandal_name_en text, mandal_name_te text, share_t numeric, note text, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.lot_id, p.institution_id, i.type_code, i.name_en, i.name_te, i.official_code, i.status, m.name_en, m.name_te,
         p.share_t, p.note, p.updated_at, ub.full_name
    from mkt.lot_producers p
    join core.districts d on d.id = p.district_id
    left join inst.institutions i on i.id = p.institution_id and i.deleted_at is null
    left join geo.geo_units m on m.district_id = i.district_id and m.level = 'mandal' and i.geo_path operator(extensions.<@) m.path
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and p.lot_id = p_lot_id and p.deleted_at is null
   order by i.name_en nulls last, p.created_at;
$$;

comment on function portal.mkt_lot_producers(text, uuid) is 'INTERNAL producers of one lot (mkt.lot.read) with the institution''s name, type, code, status and mandal when the caller can read the institution (RLS; else only its id). Security invoker.';

create function portal.mkt_add_producer(p_district_code text, p_lot_id uuid, p_institution_id uuid, p_share_t numeric, p_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
begin
  if not exists (select 1 from mkt.lots l where l.id = p_lot_id and l.district_id = v_district and l.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: lot not found in your scope';
  end if;
  if p_institution_id is null then
    raise exception using errcode = '22023', message = 'mkt: choose a producer from the Institution Registry';
  end if;
  if p_share_t is not null and p_share_t <= 0 then
    raise exception using errcode = '22023', message = 'mkt: the share must be more than zero tonnes';
  end if;
  if exists (select 1 from mkt.lot_producers p where p.lot_id = p_lot_id and p.institution_id = p_institution_id and p.deleted_at is null) then
    raise exception using errcode = '23505', message = 'mkt: this producer is already on the lot';
  end if;
  return query
    insert into mkt.lot_producers as p (lot_id, institution_id, district_id, share_t, note)
    values (p_lot_id, p_institution_id, v_district, p_share_t, nullif(btrim(p_note), ''))
    returning p.id;
end;
$$;

comment on function portal.mkt_add_producer(text, uuid, uuid, numeric, text) is 'Adds a producer (an institution whose type has the link role mkt_producer, of this district, readable by the caller: inst.tg_institution_ref) to a lot (mkt.lot.update). Internal only. Security invoker.';

create function portal.mkt_remove_producer(p_district_code text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
begin
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'mkt: a reason (up to 500 characters) is required';
  end if;
  if not exists (select 1 from mkt.lot_producers p where p.id = p_id and p.district_id = v_district and p.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: entry not found in your scope';
  end if;
  update mkt.lot_producers set deleted_at = now() where id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'mkt: you cannot change the producers of this lot';
  end if;
  perform audit.log_event('mkt_entry_removed', 'mkt.lot_producers', p_id::text, v_district, jsonb_build_object('reason', v_reason));
  return true;
end;
$$;

comment on function portal.mkt_remove_producer(text, uuid, text) is 'Removes a producer from a lot (mkt.lot.update) with a reason written to the audit log (mkt_entry_removed). Security invoker.';

create function portal.mkt_lot_preview(p_district_code text, p_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select to_jsonb(x)
    from mkt.lots l
    join core.districts d on d.id = l.district_id
    cross join lateral mkt.public_lot_projection(l.district_id, l.code, false) x
   where d.code = p_district_code and l.id = p_id and l.deleted_at is null;
$$;

comment on function portal.mkt_lot_preview(text, uuid) is 'One lot exactly as the public "For buyers" pages show it once published: the same projection (mkt.public_lot_projection) and reveal level, whatever its status. null = not visible. Security invoker.';

-- =============================================================================================
-- Buyers
-- =============================================================================================
create function portal.mkt_buyers(p_district_code text, p_id uuid)
returns table (id uuid, name text, buyer_type text, place text, contact_phone_masked text, contact_email_masked text, website text,
               notes text, record_status text, enquiries bigint, row_version integer, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select b.id, b.name, b.buyer_type, b.place, b.contact_phone_masked, b.contact_email_masked, b.website, b.notes, b.record_status,
         (select count(*) from mkt.enquiries e where e.buyer_id = b.id and e.deleted_at is null), b.row_version, b.updated_at, ub.full_name
    from mkt.buyers b
    join core.districts d on d.id = b.district_id
    left join iam.profiles ub on ub.id = b.updated_by
   where d.code = p_district_code and d.deleted_at is null and b.deleted_at is null
     and (p_id is null or b.id = p_id)
   order by b.record_status, b.name;
$$;

comment on function portal.mkt_buyers(text, uuid) is 'Buyer registry of a district (mkt.buyer.read): organisation, type, place, MASKED contact, website and the number of enquiries linked. Full contact only through portal.mkt_reveal_contact (audited). Security invoker.';

create function portal.mkt_save_buyer(p_district_code text, p_id uuid, p_row_version integer, p_name text, p_buyer_type text, p_place text,
                                      p_contact_phone text, p_contact_email text, p_website text, p_notes text, p_active boolean)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_phone    text := nullif(btrim(p_contact_phone), '');
  v_email    text := lower(nullif(btrim(p_contact_email), ''));
  v_old      record;
  v_id       uuid;
begin
  if nullif(btrim(p_name), '') is null then
    raise exception using errcode = '22023', message = 'mkt: the organisation name is required';
  end if;
  if p_buyer_type is null or p_buyer_type not in ('trader', 'processor', 'retailer', 'exporter', 'institution', 'other') then
    raise exception using errcode = '22023', message = 'mkt: unknown buyer type';
  end if;
  if v_phone is not null and v_phone !~ '^\+?[0-9][0-9 -]{5,19}$' then
    raise exception using errcode = '22023', message = 'mkt: the phone number is not valid';
  end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception using errcode = '22023', message = 'mkt: the e-mail address is not valid';
  end if;
  if nullif(btrim(p_website), '') is not null and btrim(p_website) !~ '^https://' then
    raise exception using errcode = '22023', message = 'mkt: the website must start with https://';
  end if;
  if exists (select 1 from mkt.buyers b where b.district_id = v_district and lower(btrim(b.name)) = lower(btrim(p_name))
              and b.deleted_at is null and (p_id is null or b.id <> p_id)) then
    raise exception using errcode = '23505', message = 'mkt: a buyer with this name is in the registry';
  end if;

  if p_id is null then
    return query
      insert into mkt.buyers as b (district_id, name, buyer_type, place, contact_phone, contact_email, website, notes, record_status)
      values (v_district, btrim(p_name), p_buyer_type, nullif(btrim(p_place), ''), v_phone, v_email, nullif(btrim(p_website), ''),
              nullif(btrim(p_notes), ''), case when coalesce(p_active, true) then 'active' else 'inactive' end)
      returning b.id;
    return;
  end if;

  select b.row_version, b.district_id into v_old from mkt.buyers b where b.id = p_id and b.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'mkt: buyer not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'mkt: someone else changed this entry; reload it';
  end if;
  update mkt.buyers as b
     set name = btrim(p_name), buyer_type = p_buyer_type, place = nullif(btrim(p_place), ''), website = nullif(btrim(p_website), ''),
         notes = nullif(btrim(p_notes), ''), record_status = case when coalesce(p_active, true) then 'active' else 'inactive' end
   where b.id = p_id
  returning b.id into v_id;
  if v_id is null then
    raise exception using errcode = '42501', message = 'mkt: you cannot change this buyer';
  end if;
  -- An empty contact field keeps the stored value (the form never holds the full contact).
  if v_phone is not null then update mkt.buyers set contact_phone = v_phone where id = p_id; end if;
  if v_email is not null then update mkt.buyers set contact_email = v_email where id = p_id; end if;
  return query select v_id;
end;
$$;

comment on function portal.mkt_save_buyer(text, uuid, integer, text, text, text, text, text, text, text, boolean) is 'Adds (id null) or changes a buyer organisation (mkt.buyer.manage): name unique per district, type, place, organisation phone / e-mail (validated; empty on change = keep the stored value), https website, notes, active. Security invoker.';

-- =============================================================================================
-- Enquiries and matches
-- =============================================================================================
create function portal.mkt_enquiries(p_district_code text, p_id uuid)
returns table (id uuid, lot_id uuid, lot_code text, lot_status text, commodity_id uuid, commodity_name_en text, commodity_name_te text,
               buyer_id uuid, buyer_name text, organisation text, buyer_type text, contact_name_masked text, contact_phone_masked text,
               contact_email_masked text, channel text, received_on date, quantity_t numeric, delivery_place text,
               preferred_from date, preferred_to date, quality_requirements text, consent_at timestamptz, buyer_checked_at timestamptz,
               buyer_checked_by_name text, buyer_check_note text, stage text, introduced_at timestamptz, introduced_by_name text,
               closed_at timestamptz, closed_reason text, notes text, matches bigint, matched_t numeric, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.id, e.lot_id, l.code, l.status, e.commodity_id, c.name_en, c.name_te, e.buyer_id, b.name, e.organisation, e.buyer_type,
         e.contact_name_masked, e.contact_phone_masked, e.contact_email_masked, e.channel, e.received_on, e.quantity_t, e.delivery_place,
         e.preferred_from, e.preferred_to, e.quality_requirements, e.consent_at, e.buyer_checked_at, cb.full_name, e.buyer_check_note,
         e.stage, e.introduced_at, ib.full_name, e.closed_at, e.closed_reason, e.notes,
         (select count(*) from mkt.lot_matches m where m.enquiry_id = e.id and m.deleted_at is null),
         (select sum(m.qty_t) from mkt.lot_matches m where m.enquiry_id = e.id and m.deleted_at is null),
         e.row_version, e.created_at, e.updated_at, ub.full_name
    from mkt.enquiries e
    join core.districts d on d.id = e.district_id
    left join mkt.lots l on l.id = e.lot_id
    left join mkt.commodities c on c.id = e.commodity_id
    left join mkt.buyers b on b.id = e.buyer_id
    left join iam.profiles cb on cb.id = e.buyer_checked_by
    left join iam.profiles ib on ib.id = e.introduced_by
    left join iam.profiles ub on ub.id = e.updated_by
   where d.code = p_district_code and d.deleted_at is null and e.deleted_at is null
     and (p_id is null or e.id = p_id)
   order by case when e.stage in ('delivered', 'closed') then 1 else 0 end, e.received_on desc, e.created_at desc;
$$;

comment on function portal.mkt_enquiries(text, uuid) is 'Enquiries of a district (mkt.enquiry.read; district-wide holders only) with the lot code, commodity, linked buyer, MASKED contact, the call-back check, stage, introduction and the number and tonnes of matches. Full contact only through portal.mkt_reveal_contact (audited). Security invoker.';

create function portal.mkt_save_enquiry(
  p_district_code text, p_id uuid, p_row_version integer, p_lot_id uuid, p_commodity_id uuid, p_buyer_id uuid, p_organisation text,
  p_buyer_type text, p_contact_name text, p_contact_phone text, p_contact_email text, p_channel text, p_received_on date,
  p_quantity_t numeric, p_delivery_place text, p_preferred_from date, p_preferred_to date, p_quality_requirements text,
  p_consent boolean, p_notes text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district  uuid := mkt.district_id(p_district_code);
  v_name      text := nullif(btrim(p_contact_name), '');
  v_phone     text := nullif(btrim(p_contact_phone), '');
  v_email     text := lower(nullif(btrim(p_contact_email), ''));
  v_commodity uuid := p_commodity_id;
  v_old       record;
  v_id        uuid;
begin
  if nullif(btrim(p_organisation), '') is null then
    raise exception using errcode = '22023', message = 'mkt: the buyer organisation is required';
  end if;
  if p_buyer_type is null or p_buyer_type not in ('trader', 'processor', 'retailer', 'exporter', 'institution', 'other') then
    raise exception using errcode = '22023', message = 'mkt: unknown buyer type';
  end if;
  if p_channel is null or p_channel not in ('phone', 'email', 'letter', 'visit', 'other') then
    raise exception using errcode = '22023', message = 'mkt: say how the enquiry reached the DRDA';
  end if;
  if p_received_on is null or p_received_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'mkt: the date received is required and not in the future';
  end if;
  if v_phone is not null and v_phone !~ '^\+?[0-9][0-9 -]{5,19}$' then
    raise exception using errcode = '22023', message = 'mkt: the phone number is not valid';
  end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception using errcode = '22023', message = 'mkt: the e-mail address is not valid';
  end if;
  if p_quantity_t is not null and p_quantity_t <= 0 then
    raise exception using errcode = '22023', message = 'mkt: the quantity must be more than zero tonnes';
  end if;
  if p_preferred_from is not null and p_preferred_to is not null and p_preferred_to < p_preferred_from then
    raise exception using errcode = '22023', message = 'mkt: the delivery window ends before it starts';
  end if;
  if p_lot_id is not null then
    select l.commodity_id into v_commodity from mkt.lots l where l.id = p_lot_id and l.district_id = v_district and l.deleted_at is null;
    if v_commodity is null then
      raise exception using errcode = '22023', message = 'mkt: the lot is not a lot of this district';
    end if;
  elsif v_commodity is null or not exists (select 1 from mkt.commodities c where c.id = v_commodity and c.deleted_at is null) then
    raise exception using errcode = '22023', message = 'mkt: choose the lot or the commodity asked about';
  end if;

  if p_id is null then
    if v_phone is null and v_email is null then
      raise exception using errcode = '22023', message = 'mkt: a phone number or an e-mail address is required';
    end if;
    if not coalesce(p_consent, false) then
      raise exception using errcode = '22023', message = 'mkt: record that the buyer agreed the DRDA keeps the contact';
    end if;
    return query
      insert into mkt.enquiries as e (district_id, lot_id, commodity_id, buyer_id, organisation, buyer_type, contact_name, contact_phone,
                                      contact_email, channel, received_on, quantity_t, delivery_place, preferred_from, preferred_to,
                                      quality_requirements, consent_at, notes)
      values (v_district, p_lot_id, v_commodity, p_buyer_id, btrim(p_organisation), p_buyer_type, v_name, v_phone, v_email, p_channel,
              p_received_on, p_quantity_t, nullif(btrim(p_delivery_place), ''), p_preferred_from, p_preferred_to,
              nullif(btrim(p_quality_requirements), ''), now(), nullif(btrim(p_notes), ''))
      returning e.id;
    return;
  end if;

  select e.row_version, e.district_id into v_old from mkt.enquiries e where e.id = p_id and e.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'mkt: someone else changed this entry; reload it';
  end if;
  update mkt.enquiries as e
     set lot_id = p_lot_id, commodity_id = v_commodity, buyer_id = p_buyer_id, organisation = btrim(p_organisation),
         buyer_type = p_buyer_type, channel = p_channel, received_on = p_received_on, quantity_t = p_quantity_t,
         delivery_place = nullif(btrim(p_delivery_place), ''), preferred_from = p_preferred_from, preferred_to = p_preferred_to,
         quality_requirements = nullif(btrim(p_quality_requirements), ''), notes = nullif(btrim(p_notes), '')
   where e.id = p_id
  returning e.id into v_id;
  if v_id is null then
    raise exception using errcode = '42501', message = 'mkt: you cannot change this enquiry';
  end if;
  -- An empty contact field keeps the stored value (the form never holds the full contact).
  if v_name is not null then update mkt.enquiries set contact_name = v_name where id = p_id; end if;
  if v_phone is not null then update mkt.enquiries set contact_phone = v_phone where id = p_id; end if;
  if v_email is not null then update mkt.enquiries set contact_email = v_email where id = p_id; end if;
  return query select v_id;
end;
$$;

comment on function portal.mkt_save_enquiry(text, uuid, integer, uuid, uuid, uuid, text, text, text, text, text, text, date, numeric, text, date, date, text, boolean, text) is 'Enters (id null) or changes a purchase enquiry received by the DRDA (mkt.enquiry.create / .update): lot or commodity, optional registry buyer, organisation, type, contact (phone or e-mail required on entry; empty on change = keep), channel, date received (not in the future, IST), quantity, delivery place and window, quality, consent (required on entry), notes. A contact change clears the buyer check. Security invoker.';

create function portal.mkt_check_buyer(p_district_code text, p_id uuid, p_note text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_id       uuid;
begin
  if p_note is not null and length(p_note) > 500 then
    raise exception using errcode = '22023', message = 'mkt: the note is too long (500 characters)';
  end if;
  if not exists (select 1 from mkt.enquiries e where e.id = p_id and e.district_id = v_district and e.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
  end if;
  update mkt.enquiries set buyer_checked_at = now(), buyer_check_note = p_note where id = p_id returning id into v_id;
  if v_id is null then
    raise exception using errcode = '42501', message = 'mkt: you cannot record the buyer check';
  end if;
  return true;
end;
$$;

comment on function portal.mkt_check_buyer(text, uuid, text) is 'Records that the DRDA called the buyer back and checked the business (OPEN_DECISIONS #33; mkt.enquiry.update), once; stamped from the session. Needed before matching and the introduction. Security invoker.';

create function portal.mkt_matches(p_district_code text, p_enquiry_id uuid)
returns table (id uuid, enquiry_id uuid, lot_id uuid, lot_code text, institution_id uuid, type_code text, name_en text, name_te text,
               official_code text, mandal_name_en text, mandal_name_te text, qty_t numeric, note text, matched_at timestamptz,
               matched_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.id, m.enquiry_id, m.lot_id, l.code, m.institution_id, i.type_code, i.name_en, i.name_te, i.official_code, g.name_en, g.name_te,
         m.qty_t, m.note, m.matched_at, mb.full_name
    from mkt.lot_matches m
    join core.districts d on d.id = m.district_id
    left join mkt.lots l on l.id = m.lot_id
    left join inst.institutions i on i.id = m.institution_id and i.deleted_at is null
    left join geo.geo_units g on g.district_id = i.district_id and g.level = 'mandal' and i.geo_path operator(extensions.<@) g.path
    left join iam.profiles mb on mb.id = m.matched_by
   where d.code = p_district_code and m.enquiry_id = p_enquiry_id and m.deleted_at is null
   order by m.matched_at;
$$;

comment on function portal.mkt_matches(text, uuid) is 'Producers matched to one enquiry (mkt.enquiry.read) with the institution (when readable), its mandal, the lot it supplies from and the quantity. Security invoker.';

create function portal.mkt_add_match(p_district_code text, p_enquiry_id uuid, p_institution_id uuid, p_lot_id uuid, p_qty_t numeric,
                                     p_note text)
returns table (saved_id uuid)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_enq      record;
  v_id       uuid;
begin
  select e.stage, e.buyer_checked_at, e.lot_id into v_enq
    from mkt.enquiries e where e.id = p_enquiry_id and e.district_id = v_district and e.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
  end if;
  if not authz.can('mkt.enquiry.match', v_district, null) then
    raise exception using errcode = '42501', message = 'mkt: matching needs mkt.enquiry.match';
  end if;
  if v_enq.stage not in ('enquiry', 'matched') then
    raise exception using errcode = '22023', message = 'mkt: producers are matched only before the introduction';
  end if;
  if v_enq.buyer_checked_at is null then
    raise exception using errcode = '22023', message = 'mkt: call the buyer back and record the check before matching';
  end if;
  if p_institution_id is null then
    raise exception using errcode = '22023', message = 'mkt: choose a producer from the Institution Registry';
  end if;
  if p_qty_t is not null and p_qty_t <= 0 then
    raise exception using errcode = '22023', message = 'mkt: the quantity must be more than zero tonnes';
  end if;
  if exists (select 1 from mkt.lot_matches m where m.enquiry_id = p_enquiry_id and m.institution_id = p_institution_id and m.deleted_at is null) then
    raise exception using errcode = '23505', message = 'mkt: this producer is already matched';
  end if;
  insert into mkt.lot_matches as m (enquiry_id, lot_id, institution_id, district_id, qty_t, note)
  values (p_enquiry_id, coalesce(p_lot_id, v_enq.lot_id), p_institution_id, v_district, p_qty_t, nullif(btrim(p_note), ''))
  returning m.id into v_id;
  if v_enq.stage = 'enquiry' then
    update mkt.enquiries set stage = 'matched' where id = p_enquiry_id;
  end if;
  return query select v_id;
end;
$$;

comment on function portal.mkt_add_match(text, uuid, uuid, uuid, numeric, text) is 'Matches a producer (link role mkt_producer, same district, readable) to an enquiry (mkt.enquiry.match) before the introduction, once the buyer is checked; the first match moves the enquiry to matched. Several matches = a combined order. The lot defaults to the enquiry''s lot. Security invoker.';

create function portal.mkt_remove_match(p_district_code text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_reason   text := nullif(btrim(p_reason), '');
  v_row      record;
begin
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'mkt: a reason (up to 500 characters) is required';
  end if;
  select m.enquiry_id, e.stage into v_row
    from mkt.lot_matches m join mkt.enquiries e on e.id = m.enquiry_id
   where m.id = p_id and m.district_id = v_district and m.deleted_at is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'mkt: entry not found in your scope';
  end if;
  if v_row.stage not in ('enquiry', 'matched') then
    raise exception using errcode = '22023', message = 'mkt: a match cannot be removed after the introduction';
  end if;
  update mkt.lot_matches set deleted_at = now() where id = p_id;
  if not found then
    raise exception using errcode = '42501', message = 'mkt: removing a match needs mkt.enquiry.match';
  end if;
  perform audit.log_event('mkt_entry_removed', 'mkt.lot_matches', p_id::text, v_district, jsonb_build_object('reason', v_reason));
  if v_row.stage = 'matched'
     and not exists (select 1 from mkt.lot_matches m where m.enquiry_id = v_row.enquiry_id and m.deleted_at is null) then
    update mkt.enquiries set stage = 'enquiry' where id = v_row.enquiry_id;
  end if;
  return true;
end;
$$;

comment on function portal.mkt_remove_match(text, uuid, text) is 'Removes a match before the introduction (mkt.enquiry.match) with a reason (mkt_entry_removed); removing the last one moves the enquiry back to enquiry. Security invoker.';

create function portal.mkt_introduce(p_district_code text, p_enquiry_id uuid, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_stage    text;
begin
  if p_note is not null and length(p_note) > 500 then
    raise exception using errcode = '22023', message = 'mkt: the note is too long (500 characters)';
  end if;
  if not exists (select 1 from mkt.enquiries e where e.id = p_enquiry_id and e.district_id = v_district and e.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
  end if;
  update mkt.enquiries set stage = 'introduced' where id = p_enquiry_id returning stage into v_stage;
  if v_stage is null then
    raise exception using errcode = '42501', message = 'mkt: introducing the buyer needs mkt.enquiry.reveal';
  end if;
  perform audit.log_event('mkt_enquiry_introduced', 'mkt.enquiries', p_enquiry_id::text, v_district, jsonb_build_object(
    'institutions', (select coalesce(jsonb_agg(m.institution_id order by m.matched_at), '[]'::jsonb) from mkt.lot_matches m
                      where m.enquiry_id = p_enquiry_id and m.deleted_at is null),
    'note', nullif(btrim(p_note), '')));
  return v_stage;
end;
$$;

comment on function portal.mkt_introduce(text, uuid, text) is 'Moves a matched enquiry to introduced (ADR-19): the guard requires mkt.enquiry.reveal, the buyer check and at least one live match; stamps from the session; writes audit.log_event(mkt_enquiry_introduced) with the matched institutions. Contacts are then exchanged off-site. Security invoker.';

create function portal.mkt_set_stage(p_district_code text, p_enquiry_id uuid, p_stage text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
  v_stage    text;
begin
  if p_stage is null or p_stage not in ('sample', 'order', 'delivered', 'closed') then
    raise exception using errcode = '22023', message = 'mkt: unknown stage';
  end if;
  if p_note is not null and length(p_note) > 500 then
    raise exception using errcode = '22023', message = 'mkt: the note is too long (500 characters)';
  end if;
  if not exists (select 1 from mkt.enquiries e where e.id = p_enquiry_id and e.district_id = v_district and e.deleted_at is null) then
    raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
  end if;
  if exists (select 1 from mkt.enquiries e where e.id = p_enquiry_id and e.stage = p_stage) then
    raise exception using errcode = '22023', message = 'mkt: the enquiry is already at this stage';
  end if;
  if p_stage = 'closed' then
    update mkt.enquiries set stage = 'closed', closed_reason = p_note where id = p_enquiry_id returning stage into v_stage;
  else
    update mkt.enquiries set stage = p_stage where id = p_enquiry_id returning stage into v_stage;
  end if;
  if v_stage is null then
    raise exception using errcode = '42501', message = 'mkt: you cannot move this enquiry';
  end if;
  return v_stage;
end;
$$;

comment on function portal.mkt_set_stage(text, uuid, text, text) is 'Moves an introduced enquiry on (sample, order, delivered: mkt.enquiry.match, forward only) or closes an open one (mkt.enquiry.update, note = the reason, required). The guard decides. Security invoker.';

create function portal.mkt_reveal_contact(p_district_code text, p_kind text, p_id uuid)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := mkt.district_id(p_district_code);
begin
  if p_kind = 'enquiry' then
    if not exists (select 1 from mkt.enquiries e where e.id = p_id and e.district_id = v_district and e.deleted_at is null) then
      raise exception using errcode = 'P0002', message = 'mkt: enquiry not found in your scope';
    end if;
  elsif p_kind = 'buyer' then
    if not exists (select 1 from mkt.buyers b where b.id = p_id and b.district_id = v_district and b.deleted_at is null) then
      raise exception using errcode = 'P0002', message = 'mkt: buyer not found in your scope';
    end if;
  else
    raise exception using errcode = '22023', message = 'mkt: unknown contact kind';
  end if;
  return mkt.reveal_contact(p_kind, p_id);
end;
$$;

comment on function portal.mkt_reveal_contact(text, text, uuid) is 'Full contact of one enquiry or buyer of the district (wrapper over mkt.reveal_contact: read permission over the row, audit event mkt_contact_viewed). Security invoker.';

create function portal.mkt_history(p_district_code text, p_kind text, p_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, fields text[], note text, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.* from mkt.record_history(p_kind, p_id) h
   where exists (select 1 from core.districts d where d.code = p_district_code and d.deleted_at is null
                  and (exists (select 1 from mkt.lots l where l.id = p_id and l.district_id = d.id and p_kind = 'lot')
                       or exists (select 1 from mkt.enquiries e where e.id = p_id and e.district_id = d.id and p_kind = 'enquiry')));
$$;

comment on function portal.mkt_history(text, text, uuid) is 'History of one lot or enquiry of the district from the audit log (wrapper over mkt.record_history; the record must be visible). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.mkt_overview(text), portal.mkt_commodities(boolean),
  portal.mkt_save_commodity(uuid, integer, text, text, text, text, text, integer, boolean),
  portal.mkt_lots(text, uuid),
  portal.mkt_save_lot(text, uuid, integer, text, uuid, uuid, text, text, numeric, numeric, numeric, text, text, jsonb, integer, text, jsonb, text, text, text),
  portal.mkt_lot_step(text, uuid, text, text), portal.mkt_remove_lot(text, uuid, text),
  portal.mkt_lot_producers(text, uuid), portal.mkt_add_producer(text, uuid, uuid, numeric, text), portal.mkt_remove_producer(text, uuid, text),
  portal.mkt_lot_preview(text, uuid),
  portal.mkt_buyers(text, uuid), portal.mkt_save_buyer(text, uuid, integer, text, text, text, text, text, text, text, boolean),
  portal.mkt_enquiries(text, uuid),
  portal.mkt_save_enquiry(text, uuid, integer, uuid, uuid, uuid, text, text, text, text, text, text, date, numeric, text, date, date, text, boolean, text),
  portal.mkt_check_buyer(text, uuid, text), portal.mkt_matches(text, uuid),
  portal.mkt_add_match(text, uuid, uuid, uuid, numeric, text), portal.mkt_remove_match(text, uuid, text),
  portal.mkt_introduce(text, uuid, text), portal.mkt_set_stage(text, uuid, text, text),
  portal.mkt_reveal_contact(text, text, uuid), portal.mkt_history(text, text, uuid)
  from public;
grant execute on function
  portal.mkt_overview(text), portal.mkt_commodities(boolean),
  portal.mkt_save_commodity(uuid, integer, text, text, text, text, text, integer, boolean),
  portal.mkt_lots(text, uuid),
  portal.mkt_save_lot(text, uuid, integer, text, uuid, uuid, text, text, numeric, numeric, numeric, text, text, jsonb, integer, text, jsonb, text, text, text),
  portal.mkt_lot_step(text, uuid, text, text), portal.mkt_remove_lot(text, uuid, text),
  portal.mkt_lot_producers(text, uuid), portal.mkt_add_producer(text, uuid, uuid, numeric, text), portal.mkt_remove_producer(text, uuid, text),
  portal.mkt_lot_preview(text, uuid),
  portal.mkt_buyers(text, uuid), portal.mkt_save_buyer(text, uuid, integer, text, text, text, text, text, text, text, boolean),
  portal.mkt_enquiries(text, uuid),
  portal.mkt_save_enquiry(text, uuid, integer, uuid, uuid, uuid, text, text, text, text, text, text, date, numeric, text, date, date, text, boolean, text),
  portal.mkt_check_buyer(text, uuid, text), portal.mkt_matches(text, uuid),
  portal.mkt_add_match(text, uuid, uuid, uuid, numeric, text), portal.mkt_remove_match(text, uuid, text),
  portal.mkt_introduce(text, uuid, text), portal.mkt_set_stage(text, uuid, text, text),
  portal.mkt_reveal_contact(text, text, uuid), portal.mkt_history(text, text, uuid)
  to authenticated, service_role;
