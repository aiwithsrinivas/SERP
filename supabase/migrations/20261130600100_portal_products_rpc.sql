-- Module: content (product catalogue slice 1) · Staff functions of the Website Manager "Products" section
-- (DATABASE_DESIGN §10.3). Same pattern as 20261126300100_portal_website_rpc.sql: every portal function is SECURITY
-- INVOKER, so the RLS policies of content.products and the workflow guard decide every row and step; the one security-
-- definer helper is content.product_history (it reads audit.events, which has no user grants). Named portal.product_* so
-- the §10.2 set of portal.website_* functions is unchanged. Inputs are validated here as well as in the portal's Zod schemas.

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema content; not exposed through the API)
-- ---------------------------------------------------------------------------------------------
create function content.slugify(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(btrim(left(btrim(regexp_replace(lower(coalesce(p_text, '')), '[^a-z0-9]+', '-', 'g'), '-'), 80), '-'), '')
$$;

comment on function content.slugify(text) is 'URL-safe slug from a text: lower case, runs of other characters become one hyphen, at most 80 characters; null when nothing is left (e.g. a Telugu-only name).';

create function content.product_history(p_district_id uuid, p_item_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, from_status text, to_status text,
               note text, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with visible as (
    select x.id from content.products x
     where x.district_id = p_district_id and x.id = p_item_id
       and authz.can('content.page.read', x.district_id, x.geo_path)
  ),
  ev as (
    select v.id, e.at, e.action, e.before, e.after, e.actor_user_id, e.entity_type, e.entity_id
      from visible v
      join audit.events e on e.entity_type = 'content.products' and e.entity_id = v.id::text
     where e.action in ('insert', 'update')
  )
  select 'product'::text, ev.id, ev.at,
         case when ev.action = 'insert' then 'created'
              when ev.after ? 'status' then 'status'
              else 'edited' end,
         case when ev.action = 'update' and ev.after ? 'status' then ev.before ->> 'status' end,
         case when ev.action = 'insert' or ev.after ? 'status' then ev.after ->> 'status' end,
         (select n.after ->> 'note' from audit.events n
           where ev.action = 'update' and ev.after ? 'status'
             and n.entity_type = ev.entity_type and n.entity_id = ev.entity_id
             and ((n.action = 'content_sent_back' and ev.after ->> 'status' = 'draft')
                  or (n.action = 'content_withdrawn' and ev.after ->> 'status' = 'withdrawn'))
             and n.after ->> 'from' = ev.before ->> 'status'
             and n.at = ev.at and n.actor_user_id is not distinct from ev.actor_user_id
           order by n.id
           limit 1),
         case when ev.actor_user_id = auth.uid() or authz.can_read_profile(ev.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = ev.actor_user_id) end
    from ev
   order by ev.at desc, ev.action desc
   limit 300;
$$;

comment on function content.product_history(uuid, uuid) is 'Security definer (audit.events has no user grants). Workflow events (created, edited, status changes with the send-back or withdrawal note) of one content.products row the caller holds content.page.read for, like content.workflow_history. Actor names only when the caller may read the profile or is the actor. Latest 300.';

revoke execute on function content.slugify(text), content.product_history(uuid, uuid) from public;
grant execute on function content.slugify(text), content.product_history(uuid, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Configuration, counts, list
-- ---------------------------------------------------------------------------------------------
create function portal.product_categories(p_district_code text)
returns table (key text, name_en text, name_te text, icon text, tone text, seq integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select e.value ->> 'key', coalesce(e.value ->> 'name_en', e.value ->> 'key'), e.value ->> 'name_te', e.value ->> 'icon',
         e.value ->> 'tone', e.ordinality::integer
    from core.districts d
    cross join lateral jsonb_array_elements(
           case when jsonb_typeof(core.setting('public_site.product_categories', d.id)) = 'array'
                then core.setting('public_site.product_categories', d.id) else '[]'::jsonb end) with ordinality e
   where d.code = p_district_code and d.deleted_at is null
     and jsonb_typeof(e.value) = 'object' and (e.value ->> 'key') ~ '^[a-z][a-z0-9_]{0,39}$'
   order by e.ordinality;
$$;

comment on function portal.product_categories(text) is 'The district''s effective product category list (core.settings public_site.product_categories: district override, else the platform default) in display order. Security invoker (core.districts RLS: no rows for a district the caller cannot see).';

create function portal.product_counts(p_district_code text)
returns table (item_type text, kind text, status text, n bigint)
language sql
stable
security invoker
set search_path = ''
as $$
  select 'product'::text, 'product'::text, p.status, count(*)
    from content.products p
    join core.districts d on d.id = p.district_id
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
   group by p.status
   order by p.status;
$$;

comment on function portal.product_counts(text) is 'Products per status the caller can see (RLS), in the shape of the portal.website_overview counts (item_type and kind ''product''), merged into the Website Manager overview by the portal.';

create function portal.products(p_district_code text, p_id uuid)
returns table (id uuid, slug text, category text, name_en text, name_te text, te_working_translation boolean,
               description_en text, description_te text, unit_en text, unit_te text, price_inr numeric,
               min_order_en text, min_order_te text, availability_en text, availability_te text, producer_type text,
               producer_institution_id uuid, producer_name_en text, producer_name_te text, producer_official_code text,
               producer_consent_recorded_at timestamptz, note_en text, note_te text, image_media_id uuid, sort_order integer,
               source_system text, source_record_id text, status text, row_version integer, created_at timestamptz,
               updated_at timestamptz, updated_by_name text, approved_at timestamptz, published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.slug, p.category, p.name_en, p.name_te, p.te_working_translation, p.description_en, p.description_te,
         p.unit_en, p.unit_te, p.price_inr, p.min_order_en, p.min_order_te, p.availability_en, p.availability_te,
         p.producer_type, p.producer_institution_id, i.name_en, i.name_te, i.official_code, p.producer_consent_recorded_at,
         p.note_en, p.note_te, p.image_media_id, p.sort_order, p.source_system, p.source_record_id, p.status, p.row_version,
         p.created_at, p.updated_at, ub.full_name, p.approved_at, p.published_at
    from content.products p
    join core.districts d on d.id = p.district_id
    left join inst.institutions i on i.id = p.producer_institution_id
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
     and (p_id is null or p.id = p_id)
   order by p.category, p.sort_order, p.name_en, p.id;
$$;

comment on function portal.products(text, uuid) is 'Products of a district the caller can see, drafts included (id null = all, else one), with the linked producer''s name and code when the caller can read the institution (RLS), the last editor''s name and the source of the row. Internal: the public site uses public_site.products. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Save (insert when id is null, else update). submit true = in_review, false = draft; published stays published.
-- ---------------------------------------------------------------------------------------------
create function portal.product_save(
  p_district_code text, p_id uuid, p_row_version integer, p_slug text, p_category text, p_name_en text, p_name_te text,
  p_te_working boolean, p_description_en text, p_description_te text, p_unit_en text, p_unit_te text, p_price_inr numeric,
  p_min_order_en text, p_min_order_te text, p_availability_en text, p_availability_te text, p_producer_type text,
  p_producer_institution_id uuid, p_consent_recorded_on date, p_note_en text, p_note_te text, p_sort_order integer,
  p_submit boolean)
returns table (saved_id uuid, saved_status text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_slug     text := coalesce(lower(content.clean(p_slug)), content.slugify(p_name_en));
  v_category text := lower(content.clean(p_category));
  v_type     text := lower(content.clean(p_producer_type));
  v_name_te  text := content.clean(p_name_te);
  v_consent  timestamptz;
  v_status   text;
  v_old      record;
begin
  if content.clean(p_name_en) is null then
    raise exception using errcode = '22023', message = 'website: the English product name is required';
  end if;
  if v_slug is null or v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or length(v_slug) > 80 then
    raise exception using errcode = '22023', message = 'website: the page address must be lower-case letters, digits and hyphens';
  end if;
  if v_category is null or not (v_category = any (content.product_category_keys(v_district))) then
    raise exception using errcode = '22023', message = 'website: choose one of the configured product categories';
  end if;
  if p_producer_institution_id is not null then
    -- The linked group decides the producer type (security invoker: only a group the caller can read is found).
    select i.type_code into v_type from inst.institutions i
     where i.id = p_producer_institution_id and i.district_id = v_district and i.deleted_at is null;
    if v_type is null then
      raise exception using errcode = '22023', message = 'website: the producer group is not a record of this district you can see';
    end if;
  end if;
  if v_type is not null and v_type not in ('shg', 'fpo', 'vo') then
    raise exception using errcode = '22023', message = 'website: the producer type must be SHG, FPO or VO';
  end if;
  if p_price_inr is not null and (p_price_inr <= 0 or p_price_inr >= 10000000000) then
    raise exception using errcode = '22023', message = 'website: the price must be more than zero';
  end if;
  if p_price_inr is not null and content.clean(p_unit_en) is null then
    raise exception using errcode = '22023', message = 'website: a price needs its unit (English)';
  end if;
  if p_consent_recorded_on is not null and p_consent_recorded_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'website: the consent date cannot be in the future';
  end if;
  if coalesce(p_submit, false) and (v_type is null or p_consent_recorded_on is null) then
    raise exception using errcode = '22023', message = 'website: record the producer type and the producer group''s consent before sending a product for review';
  end if;
  v_consent := case when p_consent_recorded_on is not null then (p_consent_recorded_on::timestamp at time zone 'Asia/Kolkata') end;

  if p_id is null then
    v_status := content.status_after_edit(null, p_submit);
    return query
      insert into content.products as p (district_id, slug, category, name_en, name_te, te_working_translation, description_en,
                                         description_te, unit_en, unit_te, price_inr, min_order_en, min_order_te, availability_en,
                                         availability_te, producer_type, producer_institution_id, producer_consent_recorded_at,
                                         note_en, note_te, sort_order, status)
      values (v_district, v_slug, v_category, content.clean(p_name_en), v_name_te, coalesce(p_te_working, false) and v_name_te is not null,
              content.clean(p_description_en), content.clean(p_description_te), content.clean(p_unit_en), content.clean(p_unit_te),
              p_price_inr, content.clean(p_min_order_en), content.clean(p_min_order_te), content.clean(p_availability_en),
              content.clean(p_availability_te), v_type, p_producer_institution_id, v_consent, content.clean(p_note_en),
              content.clean(p_note_te), coalesce(p_sort_order, 100), v_status)
      returning p.id, p.status;
    return;
  end if;

  select p.status, p.row_version, p.district_id, p.producer_consent_recorded_at into v_old
    from content.products p where p.id = p_id and p.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'website: someone else changed this item; reload it';
  end if;
  -- An unchanged consent date keeps the recorded time (the form shows the IST date only).
  if v_old.producer_consent_recorded_at is not null and p_consent_recorded_on is not null
     and (v_old.producer_consent_recorded_at at time zone 'Asia/Kolkata')::date = p_consent_recorded_on then
    v_consent := v_old.producer_consent_recorded_at;
  end if;
  if v_old.status = 'published' and (v_type is null or v_consent is null) then
    raise exception using errcode = '22023', message = 'website: a published product keeps its producer type and the recorded consent';
  end if;
  v_status := content.status_after_edit(v_old.status, p_submit);
  return query
    update content.products as p
       set slug = v_slug, category = v_category, name_en = content.clean(p_name_en), name_te = v_name_te,
           te_working_translation = coalesce(p_te_working, false) and v_name_te is not null,
           description_en = content.clean(p_description_en), description_te = content.clean(p_description_te),
           unit_en = content.clean(p_unit_en), unit_te = content.clean(p_unit_te), price_inr = p_price_inr,
           min_order_en = content.clean(p_min_order_en), min_order_te = content.clean(p_min_order_te),
           availability_en = content.clean(p_availability_en), availability_te = content.clean(p_availability_te),
           producer_type = v_type, producer_institution_id = p_producer_institution_id, producer_consent_recorded_at = v_consent,
           note_en = content.clean(p_note_en), note_te = content.clean(p_note_te),
           sort_order = coalesce(p_sort_order, p.sort_order), status = v_status
     where p.id = p_id
    returning p.id, p.status;
  if not found then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
end;
$$;

comment on function portal.product_save(text, uuid, integer, text, text, text, text, boolean, text, text, text, text, numeric, text, text, text, text, text, uuid, date, text, text, integer, boolean) is 'Creates (id null) or edits a product (district level). English name required; an empty slug is made from it; the category must be configured; a linked producer group (readable, same district) sets the producer type; price > 0 with a unit, never pre-filled; the consent date (IST, not in the future) is required, with the producer type, to send for review. submit true = in_review, else draft; a published product stays published (content.publish only). row_version mismatch = 40001; duplicate slug = 23505. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Workflow transitions (the §10.2 steps)
-- ---------------------------------------------------------------------------------------------
create function portal.product_transition(p_district_code text, p_id uuid, p_action text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_note     text := content.clean(p_note);
  v_row      record;
  v_target   text;
  v_done     integer;
begin
  if p_action is null or p_action not in ('submit', 'approve', 'send_back', 'publish', 'withdraw') then
    raise exception using errcode = '22023', message = 'website: unknown action';
  end if;
  if p_action in ('send_back', 'withdraw') and v_note is null then
    raise exception using errcode = '22023', message = 'website: give a reason';
  end if;
  if v_note is not null and length(v_note) > 500 then
    raise exception using errcode = '22023', message = 'website: the reason is longer than 500 characters';
  end if;
  select x.status, x.district_id, x.geo_path, x.producer_type, x.producer_consent_recorded_at into v_row
    from content.products x where x.id = p_id and x.deleted_at is null;
  if not found or v_row.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;

  -- Permission first (42501), then the current status (22023). The guard trigger enforces both again.
  if (p_action = 'submit' and not authz.can('content.page.update', v_row.district_id, v_row.geo_path))
     or (p_action = 'approve' and not authz.can('content.page.approve', v_row.district_id, v_row.geo_path))
     or (p_action = 'send_back' and not (authz.can('content.page.approve', v_row.district_id, v_row.geo_path)
                                         or authz.can('content.publish', v_row.district_id, v_row.geo_path)))
     or (p_action in ('publish', 'withdraw') and not authz.can('content.publish', v_row.district_id, v_row.geo_path)) then
    raise exception using errcode = '42501', message = 'website: you are not allowed to ' || replace(p_action, '_', ' ') || ' this item';
  end if;
  v_target := case p_action when 'submit' then 'in_review' when 'approve' then 'approved' when 'send_back' then 'draft'
                            when 'publish' then 'published' else 'withdrawn' end;
  if not ((p_action = 'submit' and v_row.status = 'draft')
          or (p_action = 'approve' and v_row.status = 'in_review')
          or (p_action = 'send_back' and v_row.status in ('in_review', 'approved'))
          or (p_action = 'publish' and v_row.status = 'approved')
          or (p_action = 'withdraw' and v_row.status = 'published')) then
    raise exception using errcode = '22023', message = 'website: the item is ' || v_row.status || ', so it cannot be moved to ' || v_target;
  end if;
  if p_action in ('submit', 'publish') and (v_row.producer_type is null or v_row.producer_consent_recorded_at is null) then
    raise exception using errcode = '22023', message = 'website: a product needs its producer type and the producer group''s recorded consent first';
  end if;

  update content.products x set status = v_target where x.id = p_id and x.status = v_row.status;
  get diagnostics v_done = row_count;
  if v_done = 0 then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
  if p_action in ('send_back', 'withdraw') then
    perform audit.log_event(case p_action when 'send_back' then 'content_sent_back' else 'content_withdrawn' end,
                            'content.products', p_id::text, v_row.district_id, jsonb_build_object('note', v_note, 'from', v_row.status));
  end if;
  return v_target;
end;
$$;

comment on function portal.product_transition(text, uuid, text, text) is 'Moves a product through the workflow (the steps and permissions of portal.website_transition): submit (content.page.update), approve (content.page.approve), send_back (approve or publish, note required), publish (content.publish), withdraw (content.publish, reason required). submit and publish also need the producer type and the recorded consent (22023). 42501 = not permitted, 22023 = wrong status or missing data, P0002 = not visible. Security invoker; the guard trigger enforces the same rules again. Returns the new status.';

-- ---------------------------------------------------------------------------------------------
-- Approval queue rows and history
-- ---------------------------------------------------------------------------------------------
create function portal.product_queue(p_district_code text)
returns table (item_type text, id uuid, kind text, title_en text, title_te text, status text, geo_name_en text,
               geo_name_te text, created_at timestamptz, created_by_name text, updated_at timestamptz,
               updated_by_name text, approved_at timestamptz, approved_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select 'product'::text, p.id, p.category, p.name_en, p.name_te, p.status, null::text, null::text,
         p.created_at, cb.full_name, p.updated_at, ub.full_name, p.approved_at, ab.full_name
    from content.products p
    join core.districts d on d.id = p.district_id
    left join iam.profiles cb on cb.id = p.created_by
    left join iam.profiles ub on ub.id = p.updated_by
    left join iam.profiles ab on ab.id = p.approved_by
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null and p.status in ('in_review', 'approved')
   order by (p.status = 'approved'), p.updated_at, p.id;
$$;

comment on function portal.product_queue(text) is 'In-review and approved products of a district the caller can see, in the row shape of portal.website_queue (merged into the Approval queue by the portal). Security invoker.';

create function portal.product_history(p_district_code text, p_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, from_status text, to_status text,
               note text, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.item_type, h.item_id, h.at, h.event, h.from_status, h.to_status, h.note, h.actor_name
    from core.districts d
    cross join lateral content.product_history(d.id, p_id) h
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.product_history(text, uuid) is 'Who did what and when to one product, from the audit log via content.product_history (only a row the caller may read). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only.
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.product_categories(text), portal.product_counts(text), portal.products(text, uuid),
  portal.product_save(text, uuid, integer, text, text, text, text, boolean, text, text, text, text, numeric, text, text, text, text, text, uuid, date, text, text, integer, boolean),
  portal.product_transition(text, uuid, text, text), portal.product_queue(text), portal.product_history(text, uuid)
  from public;
grant execute on function
  portal.product_categories(text), portal.product_counts(text), portal.products(text, uuid),
  portal.product_save(text, uuid, integer, text, text, text, text, boolean, text, text, text, text, numeric, text, text, text, text, text, uuid, date, text, text, integer, boolean),
  portal.product_transition(text, uuid, text, text), portal.product_queue(text), portal.product_history(text, uuid)
  to authenticated, service_role;
