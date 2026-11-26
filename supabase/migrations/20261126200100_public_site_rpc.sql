-- Module: content (public site) · The public district sites' only data surface (DATABASE_DESIGN §10.1; ADR-24).
-- Production: supabase-js with the PUBLISHABLE key only, `.schema('public_site').rpc(...)` (role anon, no session).
-- Local development and tests: the same functions in PGlite with role anon (packages/local-stack, ADR-22).
-- Every function is SECURITY INVOKER, so the anon policies decide every row: published content of a district whose
-- public site is switched on. Geography and settings come from narrow authz.public_* helpers (anon has no access to
-- schemas geo or the settings table). The schema must be exposed: supabase/config.toml [api].schemas includes it.

create schema if not exists public_site;
comment on schema public_site is 'Public district websites'' read surface (ADR-24): functions only, no tables, security invoker, executable by anon only. Exposed through the API; content and analytics themselves are not.';

revoke all on schema public_site from public;
grant usage on schema public_site to anon, service_role;

-- ---------------------------------------------------------------------------------------------
-- Districts and hostnames
-- ---------------------------------------------------------------------------------------------
create function public_site.sites()
returns table (code text, name_en text, name_te text, default_locale text, primary_hostname text)
language sql
stable
security invoker
set search_path = ''
as $$
  select d.code, d.name_en, d.name_te, d.default_locale,
         (select dd.hostname from core.district_domains dd
           where dd.district_id = d.id and dd.is_primary and dd.status = 'active' and dd.deleted_at is null
           limit 1)
    from core.districts d
   where d.deleted_at is null and authz.public_site_enabled(d.id)
   order by d.name_en, d.code;
$$;

comment on function public_site.sites() is 'Districts whose public site is switched on (core.settings public_site.enabled; status pilot or live): code, names, default locale and primary hostname. Lists the sites on hosts that have no district mapping (ADR-24).';

create function public_site.resolve_host(p_hostname text)
returns table (code text)
language sql
stable
security invoker
set search_path = ''
as $$
  select d.code
    from core.district_domains dd
    join core.districts d on d.id = dd.district_id
   where dd.hostname = lower(p_hostname)
     and dd.status = 'active' and dd.deleted_at is null and d.deleted_at is null
     and authz.public_site_enabled(d.id);
$$;

comment on function public_site.resolve_host(text) is 'District code served at an active hostname of a site-enabled district (core.district_domains). No row = the host has no mapping: it lists the sites and serves path-based URLs (ADR-24).';

create function public_site.site(p_code text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'code', d.code,
    'name_en', d.name_en,
    'name_te', d.name_te,
    'lgd_code', d.lgd_code,
    'status', d.status,
    'default_locale', d.default_locale,
    'primary_hostname', (select dd.hostname from core.district_domains dd
                          where dd.district_id = d.id and dd.is_primary and dd.status = 'active' and dd.deleted_at is null
                          limit 1),
    'helpline', authz.public_setting('public_site.helpline', d.id),
    'grievance_url', authz.public_setting('public_site.grievance_url', d.id),
    'lgd', jsonb_build_object('snapshot', authz.public_setting('geo.lgd.snapshot', null),
                              'mandals', g.mandals, 'villages', g.villages),
    'last_updated', greatest(
      d.updated_at,
      (select max(x.updated_at) from content.pages x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.updated_at) from content.posts x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.updated_at) from content.documents x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.updated_at) from content.media x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.updated_at) from content.offices x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.updated_at) from content.people x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null),
      (select max(x.published_at) from analytics.published_figures x where x.district_id = d.id and x.status = 'published' and x.deleted_at is null)
    )
  )
    from core.districts d
    cross join lateral authz.public_geo_counts(d.id) g
   where d.code = p_code and d.deleted_at is null and authz.public_site_enabled(d.id);
$$;

comment on function public_site.site(text) is 'The public site of a district: names, LGD code, status (pilot | live), default locale, primary hostname, helpline and grievance link (core.settings), LGD source with mandal and village counts, and when its published content last changed. null = no such public site (404).';

-- ---------------------------------------------------------------------------------------------
-- Geography, offices and people
-- ---------------------------------------------------------------------------------------------
create function public_site.mandals(p_code text)
returns table (id uuid, code text, lgd_code text, name_en text, name_te text,
               office_name_en text, office_name_te text, office_address_en text, office_address_te text,
               office_phone text, office_email text, office_hours_en text, office_hours_te text,
               office_services_en text, office_services_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.id, m.code, m.lgd_code, m.name_en, m.name_te,
         o.name_en, o.name_te, o.address_en, o.address_te, o.phone, o.email, o.hours_en, o.hours_te,
         o.services_en, o.services_te
    from core.districts d
    cross join lateral authz.public_mandals(d.id) m
    left join lateral (
      select x.name_en, x.name_te, x.address_en, x.address_te, x.phone, x.email, x.hours_en, x.hours_te,
             x.services_en, x.services_te
        from content.offices x
       where x.district_id = d.id and x.geo_unit_id = m.id and x.kind = 'mandal'
         and x.status = 'published' and x.deleted_at is null
       order by x.sort_order, x.published_at desc
       limit 1
    ) o on true
   where d.code = p_code and d.deleted_at is null
   order by m.name_en, m.code;
$$;

comment on function public_site.mandals(text) is 'LGD mandals of a public site with the published mandal office of each, if any (Contact page "Find your mandal office").';

create function public_site.offices(p_code text)
returns table (id uuid, kind text, name_en text, name_te text, address_en text, address_te text, phone text, email text,
               hours_en text, hours_te text, services_en text, services_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select o.id, o.kind, o.name_en, o.name_te, o.address_en, o.address_te, o.phone, o.email,
         o.hours_en, o.hours_te, o.services_en, o.services_te
    from content.offices o
    join core.districts d on d.id = o.district_id
   where d.code = p_code and d.deleted_at is null
     and o.kind <> 'mandal' and o.status = 'published' and o.deleted_at is null
   order by (o.kind = 'drda') desc, o.sort_order, o.name_en;
$$;

comment on function public_site.offices(text) is 'Published DRDA and other (non-mandal) offices of a public site.';

create function public_site.people(p_code text)
returns table (id uuid, kind text, designation_en text, designation_te text, name_en text, name_te text,
               organisation_en text, organisation_te text, office_phone text,
               photo_bucket text, photo_path text, photo_width integer, photo_height integer, photo_alt_en text, photo_alt_te text)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.designation_en, p.designation_te, p.name_en, p.name_te, p.organisation_en, p.organisation_te,
         p.office_phone, m.storage_bucket, m.storage_path, m.width, m.height, m.alt_en, m.alt_te
    from content.people p
    join core.districts d on d.id = p.district_id
    left join content.media m on m.id = p.photo_media_id and m.status = 'published' and m.deleted_at is null
   where d.code = p_code and d.deleted_at is null and p.status = 'published' and p.deleted_at is null
   order by p.kind, p.sort_order, p.designation_en;
$$;

comment on function public_site.people(text) is 'Published leadership and team entries of a public site, with the approved photo when there is one.';

-- ---------------------------------------------------------------------------------------------
-- Pages, posts, documents, media
-- ---------------------------------------------------------------------------------------------
create function public_site.pages(p_code text, p_kind text)
returns table (id uuid, kind text, slug text, category text, audiences text[], sort_order integer,
               title_en text, title_te text, summary_en text, summary_te text, published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.slug, p.category, p.audiences, p.sort_order,
         en.title, te.title, en.summary, te.summary, p.published_at, p.updated_at
    from content.pages p
    join core.districts d on d.id = p.district_id
    left join content.page_translations en on en.page_id = p.id and en.locale = 'en' and en.deleted_at is null
    left join content.page_translations te on te.page_id = p.id and te.locale = 'te' and te.deleted_at is null
   where d.code = p_code and d.deleted_at is null
     and (p_kind is null or p.kind = p_kind)
     and p.status = 'published' and p.deleted_at is null
     and (en.id is not null or te.id is not null)
   order by p.kind, p.sort_order, coalesce(en.title, te.title);
$$;

comment on function public_site.pages(text, text) is 'Published pages of a public site (kind null = all kinds) with their English and Telugu titles and summaries.';

create function public_site.page(p_code text, p_kind text, p_slug text)
returns table (id uuid, kind text, slug text, category text, audiences text[],
               title_en text, title_te text, summary_en text, summary_te text, body_en text, body_te text,
               published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.slug, p.category, p.audiences,
         en.title, te.title, en.summary, te.summary, en.body_text, te.body_text,
         p.published_at, greatest(p.updated_at, en.updated_at, te.updated_at)
    from content.pages p
    join core.districts d on d.id = p.district_id
    left join content.page_translations en on en.page_id = p.id and en.locale = 'en' and en.deleted_at is null
    left join content.page_translations te on te.page_id = p.id and te.locale = 'te' and te.deleted_at is null
   where d.code = p_code and d.deleted_at is null
     and p.kind = p_kind and p.slug = p_slug
     and p.status = 'published' and p.deleted_at is null
     and (en.id is not null or te.id is not null);
$$;

comment on function public_site.page(text, text, text) is 'One published page of a public site with both translations; no row = not published (the site shows its template text or a 404).';

create function public_site.posts(p_code text, p_kind text)
returns table (id uuid, kind text, title_en text, title_te text, summary_en text, summary_te text, body_en text, body_te text,
               issued_on date, last_date date, event_starts_at timestamptz, event_ends_at timestamptz,
               place_en text, place_te text, reference_no text, is_open boolean,
               document_title_en text, document_bucket text, document_path text, document_bytes bigint,
               published_at timestamptz, updated_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id, p.kind, p.title_en, p.title_te, p.summary_en, p.summary_te, p.body_en, p.body_te,
         p.issued_on, p.last_date, p.event_starts_at, p.event_ends_at, p.place_en, p.place_te, p.reference_no,
         (p.last_date is null or p.last_date >= (now() at time zone 'Asia/Kolkata')::date),
         doc.title_en, f.storage_bucket, f.storage_path, f.bytes,
         p.published_at, p.updated_at
    from content.posts p
    join core.districts d on d.id = p.district_id
    left join content.documents doc on doc.id = p.document_id and doc.status = 'published' and doc.deleted_at is null
    left join content.media f on f.id = doc.media_id and f.status = 'published' and f.deleted_at is null
   where d.code = p_code and d.deleted_at is null
     and (p_kind is null or p.kind = p_kind)
     and p.status = 'published' and p.deleted_at is null
   order by coalesce(p.issued_on, p.published_at::date) desc, p.published_at desc;
$$;

comment on function public_site.posts(text, text) is 'Published announcements, tenders, news, events and stories of a public site (kind null = all), newest first, with is_open (last date not passed, IST) and the attached published document.';

create function public_site.documents(p_code text)
returns table (id uuid, kind text, title_en text, title_te text, description_en text, description_te text,
               issued_on date, language text, file_bucket text, file_path text, file_bytes bigint, file_mime text,
               published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select doc.id, doc.kind, doc.title_en, doc.title_te, doc.description_en, doc.description_te, doc.issued_on, doc.language,
         f.storage_bucket, f.storage_path, f.bytes, f.mime_type, doc.published_at
    from content.documents doc
    join core.districts d on d.id = doc.district_id
    left join content.media f on f.id = doc.media_id and f.status = 'published' and f.deleted_at is null
   where d.code = p_code and d.deleted_at is null and doc.status = 'published' and doc.deleted_at is null
   order by doc.issued_on desc nulls last, doc.published_at desc;
$$;

comment on function public_site.documents(text) is 'Published reports and documents of a public site with their file.';

create function public_site.media(p_code text, p_usage text)
returns table (id uuid, kind text, usage text, storage_bucket text, storage_path text, mime_type text, width integer, height integer,
               alt_en text, alt_te text, caption_en text, caption_te text, credit text, sort_order integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.id, m.kind, m.usage, m.storage_bucket, m.storage_path, m.mime_type, m.width, m.height,
         m.alt_en, m.alt_te, m.caption_en, m.caption_te, m.credit, m.sort_order
    from content.media m
    join core.districts d on d.id = m.district_id
   where d.code = p_code and d.deleted_at is null
     and (p_usage is null or m.usage = p_usage)
     and m.status = 'published' and m.deleted_at is null
   order by m.sort_order, m.published_at desc;
$$;

comment on function public_site.media(text, text) is 'Published media of a public site for one usage (hero_slide, gallery, ...; null = all). Only media with rights confirmed can be published.';

create function public_site.figures(p_code text)
returns table (indicator_code text, value numeric, unit text, as_of date, period_label text,
               source_note_en text, source_note_te text, published_at timestamptz)
language sql
stable
security invoker
set search_path = ''
as $$
  select distinct on (f.indicator_code)
         f.indicator_code, f.value, f.unit, f.as_of, f.period_label, f.source_note_en, f.source_note_te, f.published_at
    from analytics.published_figures f
    join core.districts d on d.id = f.district_id
   where d.code = p_code and d.deleted_at is null
     and f.geo_unit_id is null
     and f.status = 'published' and f.deleted_at is null
   order by f.indicator_code, f.as_of desc, f.published_at desc;
$$;

comment on function public_site.figures(text) is 'Latest published district-level figure per indicator of a public site, with its source note and as-of date. No row for an indicator = the site shows "—" and "DRDA to confirm".';

-- ---------------------------------------------------------------------------------------------
-- Grants: anon (the publishable key) and service jobs only. Signed-in staff use the portal functions.
-- ---------------------------------------------------------------------------------------------
revoke execute on all functions in schema public_site from public;
grant execute on function public_site.sites(), public_site.resolve_host(text), public_site.site(text),
  public_site.mandals(text), public_site.offices(text), public_site.people(text), public_site.pages(text, text),
  public_site.page(text, text, text), public_site.posts(text, text), public_site.documents(text),
  public_site.media(text, text), public_site.figures(text)
  to anon, service_role;
