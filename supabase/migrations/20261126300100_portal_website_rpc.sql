-- Module: content (Website Manager slice 1) · Staff functions for the district public websites (DATABASE_DESIGN §10.2).
-- Production calls them through supabase-js `.schema('portal').rpc(...)` with the user's session; the local stand-in calls
-- the same functions in PGlite with the same request.jwt.claims (ADR-22). content and analytics stay unexposed.
-- Every portal function here is SECURITY INVOKER: the §10.1 RLS policies and the workflow guard decide every row.
-- The only security-definer function is content.workflow_history (schema content, not exposed): it reads audit.events,
-- which has no user grants, and returns only workflow events of rows the caller may read.
-- Inputs are validated here as well as in the portal's Zod schemas; no SQL is built from input.

-- ---------------------------------------------------------------------------------------------
-- Helpers (schema content; not exposed through the API)
-- ---------------------------------------------------------------------------------------------
create function content.clean(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$ select nullif(btrim(p_text), '') $$;

comment on function content.clean(text) is 'Trimmed text; an empty string becomes null.';

create function content.website_district(p_district_code text)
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
    raise exception using errcode = '42501', message = 'website: district not found in your scope';
  end if;
  return v_id;
end;
$$;

comment on function content.website_district(text) is 'District id for a district code the caller can see (security invoker: core.districts RLS); 42501 otherwise.';

create function content.status_after_edit(p_old_status text, p_submit boolean)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
           when p_old_status = 'published' then 'published'
           when coalesce(p_submit, false) then 'in_review'
           else 'draft'
         end;
$$;

comment on function content.status_after_edit(text, boolean) is 'Status a saved edit gets: a published item stays published (only content.publish may edit it in place, enforced by the guard); otherwise in_review when sent for review, else draft (an approved or withdrawn item goes back through review).';

create function content.put_translation(p_page_id uuid, p_locale text, p_title text, p_summary text, p_body text)
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_title text := content.clean(p_title);
begin
  if p_locale not in ('te', 'en') then
    raise exception using errcode = '22023', message = 'website: locale must be te or en';
  end if;
  if v_title is null then
    update content.page_translations t set deleted_at = now()
     where t.page_id = p_page_id and t.locale = p_locale and t.deleted_at is null;
    return;
  end if;
  update content.page_translations t
     set title = v_title, summary = content.clean(p_summary), body_text = content.clean(p_body)
   where t.page_id = p_page_id and t.locale = p_locale and t.deleted_at is null;
  if not found then
    insert into content.page_translations (page_id, district_id, locale, title, summary, body_text)
    select p.id, p.district_id, p_locale, v_title, content.clean(p_summary), content.clean(p_body)
      from content.pages p where p.id = p_page_id;
  end if;
end;
$$;

comment on function content.put_translation(uuid, text, text, text, text) is 'Security invoker. Upserts the live te or en translation of a page (plain text, OPEN_DECISIONS #50); an empty title soft-deletes it.';

create function content.workflow_history(p_district_id uuid, p_item_type text, p_item_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, from_status text, to_status text,
               note text, actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with items as (
    select 'page'::text as t, 'content.pages'::text as entity, x.id, x.district_id, x.geo_path
      from content.pages x where x.district_id = p_district_id and (p_item_type is null or p_item_type = 'page')
       and (p_item_id is null or x.id = p_item_id)
    union all
    select 'post', 'content.posts', x.id, x.district_id, x.geo_path
      from content.posts x where x.district_id = p_district_id and (p_item_type is null or p_item_type = 'post')
       and (p_item_id is null or x.id = p_item_id)
    union all
    select 'office', 'content.offices', x.id, x.district_id, x.geo_path
      from content.offices x where x.district_id = p_district_id and (p_item_type is null or p_item_type = 'office')
       and (p_item_id is null or x.id = p_item_id)
    union all
    select 'person', 'content.people', x.id, x.district_id, x.geo_path
      from content.people x where x.district_id = p_district_id and (p_item_type is null or p_item_type = 'person')
       and (p_item_id is null or x.id = p_item_id)
  ),
  visible as (
    select i.* from items i where authz.can('content.page.read', i.district_id, i.geo_path)
  ),
  ev as (
    select v.t, v.id, e.at, e.action, e.before, e.after, e.actor_user_id, e.entity_type, e.entity_id
      from visible v
      join audit.events e on e.entity_type = v.entity and e.entity_id = v.id::text
     where e.action in ('insert', 'update')
  )
  select ev.t, ev.id, ev.at,
         case when ev.action = 'insert' then 'created'
              when ev.after ? 'status' then 'status'
              else 'edited' end,
         case when ev.action = 'update' and ev.after ? 'status' then ev.before ->> 'status' end,
         case when ev.action = 'insert' or ev.after ? 'status' then ev.after ->> 'status' end,
         -- The note written by portal.website_transition in the same transaction (same now()) for this status change.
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

comment on function content.workflow_history(uuid, text, uuid) is 'Security definer (audit.events has no user grants). Workflow events (created, edited, status changes with the send-back or withdrawal note) of the page/post/office/person rows of a district the caller holds content.page.read for (authz.can over each row). Actor names only when the caller may read the profile (authz.can_read_profile) or is the actor. item_type/item_id null = all; latest 300 events.';

revoke execute on function content.clean(text), content.website_district(text), content.status_after_edit(text, boolean),
  content.put_translation(uuid, text, text, text, text), content.workflow_history(uuid, text, uuid) from public;
grant execute on function content.clean(text), content.website_district(text), content.status_after_edit(text, boolean),
  content.put_translation(uuid, text, text, text, text), content.workflow_history(uuid, text, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Overview
-- ---------------------------------------------------------------------------------------------
create function portal.website_overview(p_district_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'district', jsonb_build_object('id', d.id, 'code', d.code, 'name_en', d.name_en, 'name_te', d.name_te, 'status', d.status),
    'site', jsonb_build_object(
      'enabled', authz.public_site_enabled(d.id),
      'helpline', core.setting('public_site.helpline', d.id),
      'helpline_overridden', exists (select 1 from core.settings s where s.key = 'public_site.helpline' and s.district_id = d.id and s.deleted_at is null),
      'grievance_url', core.setting('public_site.grievance_url', d.id),
      'grievance_url_overridden', exists (select 1 from core.settings s where s.key = 'public_site.grievance_url' and s.district_id = d.id and s.deleted_at is null)
    ),
    'counts', coalesce((
      select jsonb_agg(jsonb_build_object('item_type', c.item_type, 'kind', c.kind, 'status', c.status, 'n', c.n)
                       order by c.item_type, c.kind, c.status)
        from (
          select 'page'::text as item_type, x.kind, x.status, count(*) as n
            from content.pages x where x.district_id = d.id and x.deleted_at is null group by x.kind, x.status
          union all
          select 'post', x.kind, x.status, count(*) from content.posts x where x.district_id = d.id and x.deleted_at is null group by x.kind, x.status
          union all
          select 'office', x.kind, x.status, count(*) from content.offices x where x.district_id = d.id and x.deleted_at is null group by x.kind, x.status
          union all
          select 'person', x.kind, x.status, count(*) from content.people x where x.district_id = d.id and x.deleted_at is null group by x.kind, x.status
        ) c), '[]'::jsonb),
    'figures', jsonb_build_object(
      'published', (select count(*) from analytics.published_figures f where f.district_id = d.id and f.status = 'published' and f.deleted_at is null),
      'withdrawn', (select count(*) from analytics.published_figures f where f.district_id = d.id and f.status = 'withdrawn' and f.deleted_at is null),
      'indicators', coalesce((select jsonb_agg(distinct f.indicator_code) from analytics.published_figures f
                               where f.district_id = d.id and f.status = 'published' and f.deleted_at is null and f.geo_unit_id is null), '[]'::jsonb)
    ),
    'can', jsonb_build_object(
      'create_district', authz.can('content.page.create', d.id, null),
      'update', authz.can('content.page.update', d.id, null),
      'approve', authz.can('content.page.approve', d.id, null),
      'publish', authz.can('content.publish', d.id, null),
      'figure_read', authz.can('analytics.figure.read', d.id, null) or authz.can('analytics.figure.publish', d.id, null),
      'figure_publish', authz.can('analytics.figure.publish', d.id, null),
      'site_name', authz.can('core.district.update', d.id, null),
      'site_settings', authz.can_write_setting('public_site.helpline', d.id)
    )
  )
    from core.districts d
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.website_overview(text) is 'Website Manager overview of a district (security invoker): district, site switch, helpline and grievance URL (effective value; overridden or platform default), counts per item type x kind x status of the rows the caller can see, figure counts and published indicators, and what the caller may do district-wide (can.*). null = district not visible.';

-- ---------------------------------------------------------------------------------------------
-- Lists (id null) and single items (id given), drafts included; RLS decides the rows.
-- ---------------------------------------------------------------------------------------------
create function portal.website_offices(p_district_code text, p_id uuid)
returns table (id uuid, kind text, geo_unit_id uuid, geo_name_en text, geo_name_te text, name_en text, name_te text,
               address_en text, address_te text, phone text, email text, hours_en text, hours_te text,
               services_en text, services_te text, sort_order integer, status text, row_version integer,
               created_at timestamptz, updated_at timestamptz, updated_by_name text, approved_at timestamptz,
               published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select o.id, o.kind, o.geo_unit_id, g.name_en, g.name_te, o.name_en, o.name_te, o.address_en, o.address_te, o.phone,
         o.email, o.hours_en, o.hours_te, o.services_en, o.services_te, o.sort_order, o.status, o.row_version,
         o.created_at, o.updated_at, ub.full_name, o.approved_at, o.published_at
    from content.offices o
    join core.districts d on d.id = o.district_id
    left join geo.geo_units g on g.id = o.geo_unit_id
    left join iam.profiles ub on ub.id = o.updated_by
   where d.code = p_district_code and d.deleted_at is null and o.deleted_at is null
     and (p_id is null or o.id = p_id)
   order by (o.kind = 'drda') desc, o.sort_order, g.name_en nulls first, o.name_en;
$$;

comment on function portal.website_offices(text, uuid) is 'DRDA, mandal and other offices of a district the caller can see, drafts included (id null = all, else one). Security invoker.';

create function portal.website_people(p_district_code text, p_id uuid)
returns table (id uuid, kind text, designation_en text, designation_te text, name_en text, name_te text,
               organisation_en text, organisation_te text, office_phone text, sort_order integer, status text,
               row_version integer, created_at timestamptz, updated_at timestamptz, updated_by_name text,
               approved_at timestamptz, published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.designation_en, p.designation_te, p.name_en, p.name_te, p.organisation_en, p.organisation_te,
         p.office_phone, p.sort_order, p.status, p.row_version, p.created_at, p.updated_at, ub.full_name,
         p.approved_at, p.published_at
    from content.people p
    join core.districts d on d.id = p.district_id
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
     and (p_id is null or p.id = p_id)
   order by p.kind, p.sort_order, p.designation_en;
$$;

comment on function portal.website_people(text, uuid) is 'Who''s who (leader) and team entries of a district the caller can see, drafts included (id null = all). Security invoker.';

create function portal.website_posts(p_district_code text, p_id uuid)
returns table (id uuid, kind text, geo_unit_id uuid, geo_name_en text, geo_name_te text, title_en text, title_te text,
               summary_en text, summary_te text, body_en text, body_te text, issued_on date, last_date date,
               event_starts_at timestamptz, event_ends_at timestamptz, place_en text, place_te text, reference_no text,
               consent_recorded_at timestamptz, status text, row_version integer, created_at timestamptz,
               updated_at timestamptz, updated_by_name text, approved_at timestamptz, published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.geo_unit_id, g.name_en, g.name_te, p.title_en, p.title_te, p.summary_en, p.summary_te,
         p.body_en, p.body_te, p.issued_on, p.last_date, p.event_starts_at, p.event_ends_at, p.place_en, p.place_te,
         p.reference_no, p.consent_recorded_at, p.status, p.row_version, p.created_at, p.updated_at, ub.full_name,
         p.approved_at, p.published_at
    from content.posts p
    join core.districts d on d.id = p.district_id
    left join geo.geo_units g on g.id = p.geo_unit_id
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
     and (p_id is null or p.id = p_id)
   order by coalesce(p.issued_on, p.created_at::date) desc, p.created_at desc;
$$;

comment on function portal.website_posts(text, uuid) is 'Announcements, tenders, news, events and stories of a district the caller can see, drafts included (id null = all). Security invoker.';

create function portal.website_pages(p_district_code text, p_id uuid)
returns table (id uuid, kind text, slug text, category text, sort_order integer,
               title_en text, summary_en text, body_en text, title_te text, summary_te text, body_te text,
               status text, row_version integer, created_at timestamptz, updated_at timestamptz, updated_by_name text,
               approved_at timestamptz, published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.slug, p.category, p.sort_order,
         en.title, en.summary, en.body_text, te.title, te.summary, te.body_text,
         p.status, p.row_version, p.created_at, greatest(p.updated_at, en.updated_at, te.updated_at), ub.full_name,
         p.approved_at, p.published_at
    from content.pages p
    join core.districts d on d.id = p.district_id
    left join content.page_translations en on en.page_id = p.id and en.locale = 'en' and en.deleted_at is null
    left join content.page_translations te on te.page_id = p.id and te.locale = 'te' and te.deleted_at is null
    left join iam.profiles ub on ub.id = p.updated_by
   where d.code = p_district_code and d.deleted_at is null and p.deleted_at is null
     and (p_id is null or p.id = p_id)
   order by p.kind, p.sort_order, p.slug;
$$;

comment on function portal.website_pages(text, uuid) is 'About, policy and scheme pages of a district the caller can see, drafts included, with both translations (id null = all). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Save (insert when id is null, else update). submit true = in_review, false = draft; published stays published.
-- ---------------------------------------------------------------------------------------------
create function portal.website_save_office(
  p_district_code text, p_id uuid, p_row_version integer, p_kind text, p_geo_unit_id uuid,
  p_name_en text, p_name_te text, p_address_en text, p_address_te text, p_phone text, p_email text,
  p_hours_en text, p_hours_te text, p_services_en text, p_services_te text, p_sort_order integer, p_submit boolean)
returns table (saved_id uuid, saved_status text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_unit     uuid := case when p_kind = 'drda' then null else p_geo_unit_id end;
  v_status   text;
  v_old      record;
begin
  if p_kind is null or p_kind not in ('drda', 'mandal', 'other') then
    raise exception using errcode = '22023', message = 'website: office kind must be drda, mandal or other';
  end if;
  if content.clean(p_name_en) is null then
    raise exception using errcode = '22023', message = 'website: the English office name is required';
  end if;
  if p_kind = 'mandal' and v_unit is null then
    raise exception using errcode = '22023', message = 'website: a mandal office needs its mandal';
  end if;
  if v_unit is not null and not exists (
       select 1 from geo.geo_units g
        where g.id = v_unit and g.district_id = v_district and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'website: the mandal is not a current mandal of this district in your scope';
  end if;

  if p_id is null then
    v_status := content.status_after_edit(null, p_submit);
    return query
      insert into content.offices as o (district_id, geo_unit_id, kind, name_en, name_te, address_en, address_te, phone, email,
                                        hours_en, hours_te, services_en, services_te, sort_order, status)
      values (v_district, v_unit, p_kind, content.clean(p_name_en), content.clean(p_name_te), content.clean(p_address_en),
              content.clean(p_address_te), content.clean(p_phone), lower(content.clean(p_email)), content.clean(p_hours_en),
              content.clean(p_hours_te), content.clean(p_services_en), content.clean(p_services_te), coalesce(p_sort_order, 100), v_status)
      returning o.id, o.status;
    return;
  end if;

  select o.status, o.row_version, o.district_id into v_old from content.offices o where o.id = p_id and o.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'website: someone else changed this item; reload it';
  end if;
  v_status := content.status_after_edit(v_old.status, p_submit);
  return query
    update content.offices as o
       set geo_unit_id = v_unit, kind = p_kind, name_en = content.clean(p_name_en), name_te = content.clean(p_name_te),
           address_en = content.clean(p_address_en), address_te = content.clean(p_address_te), phone = content.clean(p_phone),
           email = lower(content.clean(p_email)), hours_en = content.clean(p_hours_en), hours_te = content.clean(p_hours_te),
           services_en = content.clean(p_services_en), services_te = content.clean(p_services_te),
           sort_order = coalesce(p_sort_order, o.sort_order), status = v_status
     where o.id = p_id
    returning o.id, o.status;
  if not found then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
end;
$$;

comment on function portal.website_save_office(text, uuid, integer, text, uuid, text, text, text, text, text, text, text, text, text, text, integer, boolean) is 'Creates (id null) or edits an office. A mandal office needs a current mandal of the district that the caller reaches; a DRDA office has no geography. submit true = in_review, else draft; a published office stays published (content.publish only). row_version mismatch = 40001. Security invoker.';

create function portal.website_save_person(
  p_district_code text, p_id uuid, p_row_version integer, p_kind text, p_designation_en text, p_designation_te text,
  p_name_en text, p_name_te text, p_organisation_en text, p_organisation_te text, p_office_phone text,
  p_sort_order integer, p_submit boolean)
returns table (saved_id uuid, saved_status text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_status   text;
  v_old      record;
begin
  if p_kind is null or p_kind not in ('leader', 'team') then
    raise exception using errcode = '22023', message = 'website: person kind must be leader or team';
  end if;
  if content.clean(p_designation_en) is null then
    raise exception using errcode = '22023', message = 'website: the English designation is required';
  end if;

  if p_id is null then
    v_status := content.status_after_edit(null, p_submit);
    return query
      insert into content.people as p (district_id, kind, designation_en, designation_te, name_en, name_te,
                                       organisation_en, organisation_te, office_phone, sort_order, status)
      values (v_district, p_kind, content.clean(p_designation_en), content.clean(p_designation_te), content.clean(p_name_en),
              content.clean(p_name_te), content.clean(p_organisation_en), content.clean(p_organisation_te),
              content.clean(p_office_phone), coalesce(p_sort_order, 100), v_status)
      returning p.id, p.status;
    return;
  end if;

  select p.status, p.row_version, p.district_id into v_old from content.people p where p.id = p_id and p.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'website: someone else changed this item; reload it';
  end if;
  v_status := content.status_after_edit(v_old.status, p_submit);
  return query
    update content.people as p
       set kind = p_kind, designation_en = content.clean(p_designation_en), designation_te = content.clean(p_designation_te),
           name_en = content.clean(p_name_en), name_te = content.clean(p_name_te),
           organisation_en = content.clean(p_organisation_en), organisation_te = content.clean(p_organisation_te),
           office_phone = content.clean(p_office_phone), sort_order = coalesce(p_sort_order, p.sort_order), status = v_status
     where p.id = p_id
    returning p.id, p.status;
  if not found then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
end;
$$;

comment on function portal.website_save_person(text, uuid, integer, text, text, text, text, text, text, text, text, integer, boolean) is 'Creates (id null) or edits a who''s-who / team entry (district level; no photo in this slice). Same status rules as website_save_office. Security invoker.';

create function portal.website_save_post(
  p_district_code text, p_id uuid, p_row_version integer, p_kind text, p_geo_unit_id uuid,
  p_title_en text, p_title_te text, p_summary_en text, p_summary_te text, p_body_en text, p_body_te text,
  p_issued_on date, p_last_date date, p_event_starts_at timestamptz, p_event_ends_at timestamptz,
  p_place_en text, p_place_te text, p_reference_no text, p_consent_recorded_on date, p_submit boolean)
returns table (saved_id uuid, saved_status text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_event    boolean := p_kind = 'event';
  v_closing  boolean := p_kind in ('announcement', 'tender');
  v_consent  timestamptz;
  v_status   text;
  v_old      record;
begin
  if p_kind is null or p_kind not in ('announcement', 'tender', 'news', 'event', 'story') then
    raise exception using errcode = '22023', message = 'website: post kind must be announcement, tender, news, event or story';
  end if;
  if content.clean(p_title_en) is null then
    raise exception using errcode = '22023', message = 'website: the English title is required';
  end if;
  if p_geo_unit_id is not null and not exists (
       select 1 from geo.geo_units g
        where g.id = p_geo_unit_id and g.district_id = v_district and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null) then
    raise exception using errcode = '22023', message = 'website: the mandal is not a current mandal of this district in your scope';
  end if;
  if p_kind = 'story' and p_consent_recorded_on is not null and p_consent_recorded_on > v_today then
    raise exception using errcode = '22023', message = 'website: the consent date cannot be in the future';
  end if;
  if p_kind = 'story' and coalesce(p_submit, false) and p_consent_recorded_on is null then
    raise exception using errcode = '22023', message = 'website: record the written consent before sending a story for review';
  end if;
  v_consent := case when p_kind = 'story' and p_consent_recorded_on is not null
                    then (p_consent_recorded_on::timestamp at time zone 'Asia/Kolkata') end;

  if p_id is null then
    v_status := content.status_after_edit(null, p_submit);
    return query
      insert into content.posts as p (district_id, geo_unit_id, kind, title_en, title_te, summary_en, summary_te, body_en, body_te,
                                      issued_on, last_date, event_starts_at, event_ends_at, place_en, place_te, reference_no,
                                      consent_recorded_at, status)
      values (v_district, p_geo_unit_id, p_kind, content.clean(p_title_en), content.clean(p_title_te), content.clean(p_summary_en),
              content.clean(p_summary_te), content.clean(p_body_en), content.clean(p_body_te), p_issued_on,
              case when v_closing then p_last_date end, case when v_event then p_event_starts_at end,
              case when v_event then p_event_ends_at end, case when v_event then content.clean(p_place_en) end,
              case when v_event then content.clean(p_place_te) end, content.clean(p_reference_no), v_consent, v_status)
      returning p.id, p.status;
    return;
  end if;

  select p.status, p.row_version, p.district_id into v_old from content.posts p where p.id = p_id and p.deleted_at is null;
  if not found or v_old.district_id <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;
  if p_row_version is not null and v_old.row_version <> p_row_version then
    raise exception using errcode = '40001', message = 'website: someone else changed this item; reload it';
  end if;
  v_status := content.status_after_edit(v_old.status, p_submit);
  return query
    update content.posts as p
       set geo_unit_id = p_geo_unit_id, kind = p_kind, title_en = content.clean(p_title_en), title_te = content.clean(p_title_te),
           summary_en = content.clean(p_summary_en), summary_te = content.clean(p_summary_te),
           body_en = content.clean(p_body_en), body_te = content.clean(p_body_te), issued_on = p_issued_on,
           last_date = case when v_closing then p_last_date end,
           event_starts_at = case when v_event then p_event_starts_at end,
           event_ends_at = case when v_event then p_event_ends_at end,
           place_en = case when v_event then content.clean(p_place_en) end,
           place_te = case when v_event then content.clean(p_place_te) end,
           reference_no = content.clean(p_reference_no), consent_recorded_at = v_consent, status = v_status
     where p.id = p_id
    returning p.id, p.status;
  if not found then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;
end;
$$;

comment on function portal.website_save_post(text, uuid, integer, text, uuid, text, text, text, text, text, text, date, date, timestamptz, timestamptz, text, text, text, date, boolean) is 'Creates (id null) or edits a post. Event fields kept only for events, the closing date only for announcements and tenders, consent only for stories; a story needs the date its written consent was recorded (not in the future) before it can be sent for review. Same status rules as website_save_office. Security invoker.';

create function portal.website_save_page(
  p_district_code text, p_id uuid, p_row_version integer, p_kind text, p_slug text, p_category text, p_sort_order integer,
  p_title_en text, p_summary_en text, p_body_en text, p_title_te text, p_summary_te text, p_body_te text, p_submit boolean)
returns table (saved_id uuid, saved_status text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_slug     text := lower(content.clean(p_slug));
  v_category text := case when p_kind = 'scheme' then lower(content.clean(p_category)) end;
  v_id       uuid;
  v_status   text;
  v_old      record;
begin
  if p_kind is null or p_kind not in ('page', 'scheme', 'policy') then
    raise exception using errcode = '22023', message = 'website: page kind must be page, scheme or policy';
  end if;
  if v_slug is null or v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or length(v_slug) > 80 then
    raise exception using errcode = '22023', message = 'website: the page address must be lower-case letters, digits and hyphens';
  end if;
  if v_category is not null and v_category !~ '^[a-z][a-z0-9_]*$' then
    raise exception using errcode = '22023', message = 'website: the scheme category is not a valid key';
  end if;
  if content.clean(p_title_en) is null and content.clean(p_title_te) is null then
    raise exception using errcode = '22023', message = 'website: a page needs a title in at least one language';
  end if;

  if p_id is null then
    v_status := content.status_after_edit(null, p_submit);
    insert into content.pages as p (district_id, kind, slug, category, sort_order, status)
    values (v_district, p_kind, v_slug, v_category, coalesce(p_sort_order, 100), v_status)
    returning p.id into v_id;
  else
    select p.status, p.row_version, p.district_id into v_old from content.pages p where p.id = p_id and p.deleted_at is null;
    if not found or v_old.district_id <> v_district then
      raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
    end if;
    if p_row_version is not null and v_old.row_version <> p_row_version then
      raise exception using errcode = '40001', message = 'website: someone else changed this item; reload it';
    end if;
    v_status := content.status_after_edit(v_old.status, p_submit);
    update content.pages as p
       set kind = p_kind, slug = v_slug, category = v_category, sort_order = coalesce(p_sort_order, p.sort_order), status = v_status
     where p.id = p_id
    returning p.id into v_id;
    if v_id is null then
      raise exception using errcode = '42501', message = 'website: you cannot change this item';
    end if;
  end if;

  perform content.put_translation(v_id, 'en', p_title_en, p_summary_en, p_body_en);
  perform content.put_translation(v_id, 'te', p_title_te, p_summary_te, p_body_te);
  return query select v_id, v_status;
end;
$$;

comment on function portal.website_save_page(text, uuid, integer, text, text, text, integer, text, text, text, text, text, text, boolean) is 'Creates (id null) or edits an About, policy or scheme page and both translations in one transaction (plain text, OPEN_DECISIONS #50); at least one title; category only for scheme pages. Same status rules as website_save_office. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Workflow transitions
-- ---------------------------------------------------------------------------------------------
create function portal.website_transition(p_district_code text, p_item_type text, p_id uuid, p_action text, p_note text)
returns text
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_note     text := content.clean(p_note);
  v_status   text;
  v_item_d   uuid;
  v_path     extensions.ltree;
  v_kind     text;
  v_consent  timestamptz;
  v_target   text;
  v_entity   text;
  v_done     integer;
begin
  if p_item_type is null or p_item_type not in ('page', 'post', 'office', 'person') then
    raise exception using errcode = '22023', message = 'website: item type must be page, post, office or person';
  end if;
  if p_action is null or p_action not in ('submit', 'approve', 'send_back', 'publish', 'withdraw') then
    raise exception using errcode = '22023', message = 'website: unknown action';
  end if;
  if p_action in ('send_back', 'withdraw') and v_note is null then
    raise exception using errcode = '22023', message = 'website: give a reason';
  end if;
  if v_note is not null and length(v_note) > 500 then
    raise exception using errcode = '22023', message = 'website: the reason is longer than 500 characters';
  end if;

  if p_item_type = 'page' then
    select x.status, x.district_id, x.geo_path, x.kind into v_status, v_item_d, v_path, v_kind
      from content.pages x where x.id = p_id and x.deleted_at is null;
    v_entity := 'content.pages';
  elsif p_item_type = 'post' then
    select x.status, x.district_id, x.geo_path, x.kind, x.consent_recorded_at into v_status, v_item_d, v_path, v_kind, v_consent
      from content.posts x where x.id = p_id and x.deleted_at is null;
    v_entity := 'content.posts';
  elsif p_item_type = 'office' then
    select x.status, x.district_id, x.geo_path, x.kind into v_status, v_item_d, v_path, v_kind
      from content.offices x where x.id = p_id and x.deleted_at is null;
    v_entity := 'content.offices';
  else
    select x.status, x.district_id, x.geo_path, x.kind into v_status, v_item_d, v_path, v_kind
      from content.people x where x.id = p_id and x.deleted_at is null;
    v_entity := 'content.people';
  end if;
  if v_status is null or v_item_d <> v_district then
    raise exception using errcode = 'P0002', message = 'website: item not found in your scope';
  end if;

  -- Permission first (42501), then the current status (22023). The guard trigger enforces both again.
  if (p_action = 'submit' and not authz.can('content.page.update', v_item_d, v_path))
     or (p_action = 'approve' and not authz.can('content.page.approve', v_item_d, v_path))
     or (p_action = 'send_back' and not (authz.can('content.page.approve', v_item_d, v_path) or authz.can('content.publish', v_item_d, v_path)))
     or (p_action in ('publish', 'withdraw') and not authz.can('content.publish', v_item_d, v_path)) then
    raise exception using errcode = '42501', message = 'website: you are not allowed to ' || replace(p_action, '_', ' ') || ' this item';
  end if;
  v_target := case p_action when 'submit' then 'in_review' when 'approve' then 'approved' when 'send_back' then 'draft'
                            when 'publish' then 'published' else 'withdrawn' end;
  if not ((p_action = 'submit' and v_status = 'draft')
          or (p_action = 'approve' and v_status = 'in_review')
          or (p_action = 'send_back' and v_status in ('in_review', 'approved'))
          or (p_action = 'publish' and v_status = 'approved')
          or (p_action = 'withdraw' and v_status = 'published')) then
    raise exception using errcode = '22023', message = 'website: the item is ' || v_status || ', so it cannot be moved to ' || v_target;
  end if;
  if p_action in ('submit', 'publish') and p_item_type = 'post' and v_kind = 'story' and v_consent is null then
    raise exception using errcode = '22023', message = 'website: a story needs its recorded consent first';
  end if;

  if p_item_type = 'page' then
    update content.pages x set status = v_target where x.id = p_id and x.status = v_status;
  elsif p_item_type = 'post' then
    update content.posts x set status = v_target where x.id = p_id and x.status = v_status;
  elsif p_item_type = 'office' then
    update content.offices x set status = v_target where x.id = p_id and x.status = v_status;
  else
    update content.people x set status = v_target where x.id = p_id and x.status = v_status;
  end if;
  get diagnostics v_done = row_count;
  if v_done = 0 then
    raise exception using errcode = '42501', message = 'website: you cannot change this item';
  end if;

  if p_action in ('send_back', 'withdraw') then
    perform audit.log_event(case p_action when 'send_back' then 'content_sent_back' else 'content_withdrawn' end,
                            v_entity, p_id::text, v_item_d, jsonb_build_object('note', v_note, 'from', v_status));
  end if;
  return v_target;
end;
$$;

comment on function portal.website_transition(text, text, uuid, text, text) is 'Moves a page/post/office/person through the workflow: submit (draft -> in_review, content.page.update), approve (in_review -> approved, content.page.approve), send_back (in_review/approved -> draft, approve or publish, note required), publish (approved -> published, content.publish), withdraw (published -> withdrawn, content.publish, reason required). 42501 = not permitted, 22023 = wrong status or missing reason, P0002 = not visible. The note goes to audit.log_event. Security invoker; the guard trigger enforces the same rules again. Returns the new status.';

-- ---------------------------------------------------------------------------------------------
-- Approval queue and history
-- ---------------------------------------------------------------------------------------------
create function portal.website_queue(p_district_code text)
returns table (item_type text, id uuid, kind text, title_en text, title_te text, status text, geo_name_en text,
               geo_name_te text, created_at timestamptz, created_by_name text, updated_at timestamptz,
               updated_by_name text, approved_at timestamptz, approved_by_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  with d as (
    select x.id from core.districts x where x.code = p_district_code and x.deleted_at is null
  ),
  items as (
    select 'page'::text as item_type, p.id, p.kind, en.title as title_en, te.title as title_te, p.status, p.geo_unit_id,
           p.created_at, p.created_by, p.updated_at, p.updated_by, p.approved_at, p.approved_by
      from content.pages p
      join d on p.district_id = d.id
      left join content.page_translations en on en.page_id = p.id and en.locale = 'en' and en.deleted_at is null
      left join content.page_translations te on te.page_id = p.id and te.locale = 'te' and te.deleted_at is null
     where p.deleted_at is null and p.status in ('in_review', 'approved')
    union all
    select 'post', x.id, x.kind, x.title_en, x.title_te, x.status, x.geo_unit_id,
           x.created_at, x.created_by, x.updated_at, x.updated_by, x.approved_at, x.approved_by
      from content.posts x join d on x.district_id = d.id
     where x.deleted_at is null and x.status in ('in_review', 'approved')
    union all
    select 'office', x.id, x.kind, x.name_en, x.name_te, x.status, x.geo_unit_id,
           x.created_at, x.created_by, x.updated_at, x.updated_by, x.approved_at, x.approved_by
      from content.offices x join d on x.district_id = d.id
     where x.deleted_at is null and x.status in ('in_review', 'approved')
    union all
    select 'person', x.id, x.kind, x.designation_en || coalesce(' · ' || x.name_en, ''),
           x.designation_te || coalesce(' · ' || x.name_te, ''), x.status, x.geo_unit_id,
           x.created_at, x.created_by, x.updated_at, x.updated_by, x.approved_at, x.approved_by
      from content.people x join d on x.district_id = d.id
     where x.deleted_at is null and x.status in ('in_review', 'approved')
  )
  select i.item_type, i.id, i.kind, i.title_en, i.title_te, i.status, g.name_en, g.name_te,
         i.created_at, cb.full_name, i.updated_at, ub.full_name, i.approved_at, ab.full_name
    from items i
    left join geo.geo_units g on g.id = i.geo_unit_id
    left join iam.profiles cb on cb.id = i.created_by
    left join iam.profiles ub on ub.id = i.updated_by
    left join iam.profiles ab on ab.id = i.approved_by
   order by (i.status = 'approved'), i.updated_at, i.id;
$$;

comment on function portal.website_queue(text) is 'Approval queue: every in_review and approved page, post, office and person of a district the caller can see, oldest first within each status, with who created, last changed and approved it (names only where the caller may see the profile). Security invoker.';

create function portal.website_history(p_district_code text, p_item_type text, p_id uuid)
returns table (item_type text, item_id uuid, at timestamptz, event text, from_status text, to_status text,
               note text, actor_name text)
language sql
stable
security invoker
set search_path = ''
as $$
  select h.item_type, h.item_id, h.at, h.event, h.from_status, h.to_status, h.note, h.actor_name
    from core.districts d
    cross join lateral content.workflow_history(d.id, p_item_type, p_id) h
   where d.code = p_district_code and d.deleted_at is null;
$$;

comment on function portal.website_history(text, text, uuid) is 'Who did what and when: workflow events of one item (or the latest 300 of the district when type and id are null), from the audit log via content.workflow_history (only rows the caller may read). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Published figures (immutable snapshots)
-- ---------------------------------------------------------------------------------------------
create function portal.website_figures(p_district_code text)
returns table (id uuid, indicator_code text, value numeric, unit text, as_of date, period_label text,
               source_note_en text, source_note_te text, status text, published_at timestamptz,
               published_by_name text, withdrawn_at timestamptz, withdrawn_by_name text, withdrawn_reason text)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.id, f.indicator_code, f.value, f.unit, f.as_of, f.period_label, f.source_note_en, f.source_note_te, f.status,
         f.published_at, pb.full_name, f.withdrawn_at, wb.full_name, f.withdrawn_reason
    from analytics.published_figures f
    join core.districts d on d.id = f.district_id
    left join iam.profiles pb on pb.id = f.published_by
    left join iam.profiles wb on wb.id = f.withdrawn_by
   where d.code = p_district_code and d.deleted_at is null and f.deleted_at is null and f.geo_unit_id is null
   order by (f.status = 'published') desc, f.indicator_code, f.as_of desc, f.published_at desc;
$$;

comment on function portal.website_figures(text) is 'District-level published and withdrawn figures (analytics.figure.read or .publish), newest snapshot first per indicator, with who published or withdrew them. Security invoker.';

create function portal.website_publish_figure(p_district_code text, p_indicator_code text, p_value numeric, p_unit text,
                                              p_as_of date, p_period_label text, p_source_note_en text, p_source_note_te text)
returns uuid
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_id       uuid;
begin
  if p_indicator_code is null or p_indicator_code !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' then
    raise exception using errcode = '22023', message = 'website: not a valid indicator code';
  end if;
  if p_unit is null or p_unit not in ('count', 'percent', 'inr') then
    raise exception using errcode = '22023', message = 'website: unit must be count, percent or inr';
  end if;
  if p_value is null or p_value < 0 then
    raise exception using errcode = '22023', message = 'website: the value must be zero or more';
  end if;
  if p_unit = 'count' and p_value <> trunc(p_value) then
    raise exception using errcode = '22023', message = 'website: a count is a whole number';
  end if;
  if p_unit = 'percent' and p_value > 100 then
    raise exception using errcode = '22023', message = 'website: a percentage is at most 100';
  end if;
  if p_as_of is null or p_as_of > (now() at time zone 'Asia/Kolkata')::date then
    raise exception using errcode = '22023', message = 'website: the as-of date is required and cannot be in the future';
  end if;
  if content.clean(p_source_note_en) is null then
    raise exception using errcode = '22023', message = 'website: every figure needs its source (English)';
  end if;
  insert into analytics.published_figures (district_id, indicator_code, value, unit, as_of, period_label, source_note_en, source_note_te)
  values (v_district, p_indicator_code, p_value, p_unit, p_as_of, content.clean(p_period_label), content.clean(p_source_note_en),
          content.clean(p_source_note_te))
  returning id into v_id;
  return v_id;
end;
$$;

comment on function portal.website_publish_figure(text, text, numeric, text, date, text, text, text) is 'Publishes a district-level figure as an immutable snapshot (RLS: analytics.figure.publish). Value >= 0, whole for count, <= 100 for percent; as-of date not in the future; English source note required. Security invoker.';

create function portal.website_withdraw_figure(p_district_code text, p_id uuid, p_reason text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_reason   text := content.clean(p_reason);
  v_status   text;
begin
  if v_reason is null or length(v_reason) > 500 then
    raise exception using errcode = '22023', message = 'website: give a reason (up to 500 characters)';
  end if;
  select f.status into v_status from analytics.published_figures f
   where f.id = p_id and f.district_id = v_district and f.deleted_at is null;
  if v_status is null then
    raise exception using errcode = 'P0002', message = 'website: figure not found in your scope';
  end if;
  if v_status <> 'published' then
    raise exception using errcode = '22023', message = 'website: the figure is already withdrawn';
  end if;
  update analytics.published_figures f set status = 'withdrawn', withdrawn_reason = v_reason
   where f.id = p_id and f.status = 'published';
  if not found then
    raise exception using errcode = '42501', message = 'website: you are not allowed to withdraw figures';
  end if;
  return true;
end;
$$;

comment on function portal.website_withdraw_figure(text, uuid, text) is 'Withdraws a published figure with a reason (RLS: analytics.figure.publish); a correction is a new snapshot. Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Site details
-- ---------------------------------------------------------------------------------------------
create function portal.website_save_site_name(p_district_code text, p_name_te text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_name text := content.clean(p_name_te);
begin
  if v_name is not null and (length(v_name) > 120 or v_name !~ '[ఀ-౿]') then
    raise exception using errcode = '22023', message = 'website: the Telugu name must be written in Telugu script (up to 120 characters)';
  end if;
  update core.districts d set name_te = v_name where d.code = p_district_code and d.deleted_at is null;
  if not found then
    raise exception using errcode = '42501', message = 'website: you are not allowed to change the district name';
  end if;
  return true;
end;
$$;

comment on function portal.website_save_site_name(text, text) is 'Sets the district''s Telugu name core.districts.name_te (LGD has none; the DRDA supplies it). RLS: core.district.update. Telugu script required; empty clears it. Security invoker.';

create function portal.website_save_setting(p_district_code text, p_key text, p_value text)
returns boolean
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_district uuid := content.website_district(p_district_code);
  v_value    text := content.clean(p_value);
begin
  if p_key is null or p_key not in ('public_site.helpline', 'public_site.grievance_url') then
    raise exception using errcode = '22023', message = 'website: this setting cannot be changed here';
  end if;
  if not authz.can_write_setting(p_key, v_district) then
    raise exception using errcode = '42501', message = 'website: you are not allowed to change this setting';
  end if;
  if p_key = 'public_site.helpline' and v_value is not null and v_value !~ '^[0-9 +()-]{3,20}$' then
    raise exception using errcode = '22023', message = 'website: the helpline is digits, spaces, +, ( ) and - only';
  end if;
  if p_key = 'public_site.grievance_url' and v_value is not null
     and (length(v_value) > 300 or v_value !~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]]*)?$') then
    raise exception using errcode = '22023', message = 'website: the grievance link must be an https address';
  end if;
  if v_value is null then
    update core.settings s set deleted_at = now() where s.key = p_key and s.district_id = v_district and s.deleted_at is null;
  else
    insert into core.settings as s (key, district_id, value, description)
    values (p_key, v_district, to_jsonb(v_value), 'District override set in the Website Manager.')
    on conflict on constraint settings_key_district_uniq
    do update set value = excluded.value, deleted_at = null;
  end if;
  return true;
end;
$$;

comment on function portal.website_save_setting(text, text, text) is 'District override of public_site.helpline or public_site.grievance_url (https only); empty = back to the platform default. RLS on core.settings (authz.can_write_setting: Super Admin until the settings registry delegates these keys). Security invoker.';

-- ---------------------------------------------------------------------------------------------
-- Grants: signed-in users and service jobs only (functions are created with PUBLIC execute by default).
-- ---------------------------------------------------------------------------------------------
revoke execute on function
  portal.website_overview(text), portal.website_offices(text, uuid), portal.website_people(text, uuid),
  portal.website_posts(text, uuid), portal.website_pages(text, uuid),
  portal.website_save_office(text, uuid, integer, text, uuid, text, text, text, text, text, text, text, text, text, text, integer, boolean),
  portal.website_save_person(text, uuid, integer, text, text, text, text, text, text, text, text, integer, boolean),
  portal.website_save_post(text, uuid, integer, text, uuid, text, text, text, text, text, text, date, date, timestamptz, timestamptz, text, text, text, date, boolean),
  portal.website_save_page(text, uuid, integer, text, text, text, integer, text, text, text, text, text, text, boolean),
  portal.website_transition(text, text, uuid, text, text), portal.website_queue(text), portal.website_history(text, text, uuid),
  portal.website_figures(text), portal.website_publish_figure(text, text, numeric, text, date, text, text, text),
  portal.website_withdraw_figure(text, uuid, text), portal.website_save_site_name(text, text),
  portal.website_save_setting(text, text, text)
  from public;
grant execute on function
  portal.website_overview(text), portal.website_offices(text, uuid), portal.website_people(text, uuid),
  portal.website_posts(text, uuid), portal.website_pages(text, uuid),
  portal.website_save_office(text, uuid, integer, text, uuid, text, text, text, text, text, text, text, text, text, text, integer, boolean),
  portal.website_save_person(text, uuid, integer, text, text, text, text, text, text, text, text, integer, boolean),
  portal.website_save_post(text, uuid, integer, text, uuid, text, text, text, text, text, text, date, date, timestamptz, timestamptz, text, text, text, date, boolean),
  portal.website_save_page(text, uuid, integer, text, text, text, integer, text, text, text, text, text, text, boolean),
  portal.website_transition(text, text, uuid, text, text), portal.website_queue(text), portal.website_history(text, text, uuid),
  portal.website_figures(text), portal.website_publish_figure(text, text, numeric, text, date, text, text, text),
  portal.website_withdraw_figure(text, uuid, text), portal.website_save_site_name(text, text),
  portal.website_save_setting(text, text, text)
  to authenticated, service_role;
