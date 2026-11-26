-- Module: content · Public-site content tables and published figures (DATABASE_DESIGN §10.1; PUBLIC_WEBSITE_SITEMAP §3).
-- Every table is district-owned (standard columns, DATABASE_DESIGN §2) with a publication workflow:
--   draft -> in_review -> approved (content.page.approve) -> published (content.publish) -> withdrawn (content.publish).
-- Staff reach these tables through authz.* RLS policies; the public site (anon) reads ONLY published rows of districts
-- whose public site is switched on (core.settings public_site.enabled), and only through the security-invoker functions
-- of schema public_site (next migration). The schemas content and analytics are NOT exposed through the API.

create schema if not exists content;
create schema if not exists analytics;

comment on schema content is 'Public-site content of each district: pages and translations, posts (notices, news, events, stories), documents, media metadata, offices and people (DATABASE_DESIGN §10.1). Not exposed through the API: anon reads published rows through public_site.* functions only.';
comment on schema analytics is 'Published figures (immutable dated snapshots) shown on public sites (DATABASE_DESIGN §10.1). Not exposed through the API.';

-- ---------------------------------------------------------------------------------------------
-- authz helpers for the public site (security definer; executable by anon). anon keeps no access to geo or settings.
-- ---------------------------------------------------------------------------------------------
create function authz.public_site_enabled(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from core.districts d
     where d.id = p_district_id
       and d.deleted_at is null
       and d.status in ('pilot', 'live')
       and coalesce(core.setting('public_site.enabled', d.id) = 'true'::jsonb, false)
  );
$$;

comment on function authz.public_site_enabled(uuid) is 'True when the district''s public site is switched on: district pilot or live, not deleted, and core.settings public_site.enabled is true (district override or platform default). Used by every anon policy (DATABASE_DESIGN §10.1).';

create function authz.public_setting(p_key text, p_district_id uuid default null)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when not (starts_with(p_key, 'public_site.') or p_key = 'geo.lgd.snapshot') then null
           when p_district_id is not null and not authz.public_site_enabled(p_district_id) then null
           else core.setting(p_key, p_district_id)
         end;
$$;

comment on function authz.public_setting(text, uuid) is 'Effective value of a public setting for the public site: only public_site.* keys and geo.lgd.snapshot, and only for a site-enabled district. Every other key returns null.';

create function authz.public_geo_counts(p_district_id uuid)
returns table (mandals bigint, villages bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select count(*) filter (where g.level = 'mandal'), count(*) filter (where g.level = 'village')
    from geo.geo_units g
   where authz.public_site_enabled(p_district_id)
     and g.district_id = p_district_id
     and g.source_system = 'lgd'
     and g.valid_to is null
     and g.deleted_at is null;
$$;

comment on function authz.public_geo_counts(uuid) is 'Number of current LGD mandals and villages of a site-enabled district (public reference data, labelled with its LGD source on the site). Zero rows counted for other districts.';

create function authz.public_mandals(p_district_id uuid)
returns table (id uuid, code text, lgd_code text, name_en text, name_te text)
language sql
stable
security definer
set search_path = ''
as $$
  select g.id, g.code, g.lgd_code, g.name_en, g.name_te
    from geo.geo_units g
   where authz.public_site_enabled(p_district_id)
     and g.district_id = p_district_id
     and g.level = 'mandal'
     and g.source_system = 'lgd'
     and g.valid_to is null
     and g.deleted_at is null
   order by g.name_en, g.code;
$$;

comment on function authz.public_mandals(uuid) is 'Current LGD mandals of a site-enabled district (id, code, LGD code, names) for the public Contact page mandal office finder. No rows for other districts.';

revoke execute on function authz.public_site_enabled(uuid), authz.public_setting(text, uuid),
  authz.public_geo_counts(uuid), authz.public_mandals(uuid) from public;
grant execute on function authz.public_site_enabled(uuid), authz.public_setting(text, uuid),
  authz.public_geo_counts(uuid), authz.public_mandals(uuid) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Workflow guard shared by every content table.
-- ---------------------------------------------------------------------------------------------
create function content.tg_workflow_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_ignore  text[] := array['status', 'approved_by', 'approved_at', 'published_by', 'published_at', 'trust_level',
                            'created_at', 'created_by', 'updated_at', 'updated_by', 'row_version'];
  v_changed boolean;
begin
  if tg_op = 'INSERT' then
    if v_uid is not null and new.status not in ('draft', 'in_review') then
      raise exception using errcode = '42501', message = 'content: a new item starts as draft or in_review';
    end if;
    if v_uid is not null then
      new.approved_by := null; new.approved_at := null; new.published_by := null; new.published_at := null;
    end if;
  else
    v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
    if v_uid is not null then
      if v_changed then
        if old.status = 'published' then
          if not authz.can('content.publish', new.district_id, new.geo_path) then
            raise exception using errcode = '42501', message = 'content: changing a published item needs content.publish';
          end if;
        elsif not authz.can('content.page.update', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: changing an item needs content.page.update';
        end if;
      end if;
      if new.status is distinct from old.status then
        if new.status = 'approved' and not authz.can('content.page.approve', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: approving needs content.page.approve';
        elsif new.status = 'published' then
          if not authz.can('content.publish', new.district_id, new.geo_path) then
            raise exception using errcode = '42501', message = 'content: publishing needs content.publish';
          elsif old.status <> 'approved' then
            raise exception using errcode = '42501', message = 'content: only an approved item can be published';
          end if;
        elsif new.status = 'withdrawn' and not authz.can('content.publish', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: withdrawing needs content.publish';
        elsif new.status in ('draft', 'in_review') and old.status in ('published', 'withdrawn')
              and not authz.can('content.publish', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: reopening a published or withdrawn item needs content.publish';
        end if;
      end if;
    end if;
    -- Approval and publication stamps are written here only, never by the client.
    if new.status is not distinct from old.status then
      new.approved_by := old.approved_by; new.approved_at := old.approved_at;
      new.published_by := old.published_by; new.published_at := old.published_at;
    end if;
  end if;

  if tg_op = 'INSERT' or new.status is distinct from old.status then
    if new.status = 'approved' then
      new.approved_by := v_uid; new.approved_at := now();
    elsif new.status = 'published' then
      new.published_by := v_uid; new.published_at := now();
    end if;
  end if;

  new.trust_level := case
    when new.status = 'published' then 'published'::core.trust_level
    when new.status = 'approved' then 'approved'::core.trust_level
    when new.trust_level in ('approved', 'published') then 'reported'::core.trust_level
    else new.trust_level
  end;
  return new;
end;
$$;

comment on function content.tg_workflow_guard() is 'BEFORE INSERT/UPDATE on content tables: users insert draft/in_review only; approved needs content.page.approve; published needs content.publish and an approved row; withdrawn and reopening need content.publish; edits need content.page.update (content.publish on published rows). Stamps approved_*/published_* from the session; trust_level follows the status.';
revoke execute on function content.tg_workflow_guard() from public;

-- Standard and workflow column comments are applied to every content table by the block at the end.

-- ---------------------------------------------------------------------------------------------
-- content.pages
-- ---------------------------------------------------------------------------------------------
create table content.pages (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('page', 'scheme', 'policy')),
  slug             text not null check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(slug) <= 80),
  category         text check (category is null or category ~ '^[a-z][a-z0-9_]*$'),
  audiences        text[] not null default '{}'::text[],
  programme_code   text check (programme_code is null or length(programme_code) <= 120),
  sort_order       integer not null default 100,
  status           text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by      uuid references auth.users (id) on delete set null,
  approved_at      timestamptz,
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'public',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint pages_published_stamped check (status <> 'published' or published_at is not null)
);

comment on table content.pages is 'District public-site pages (DATABASE_DESIGN §10.1): About sections (kind page), scheme pages (kind scheme) and overrides of the GIGW policy pages (kind policy). Text lives in content.page_translations (te + en). Shown publicly only when published.';
comment on column content.pages.kind is 'page | scheme | policy. Policy slugs override the platform template of a GIGW page (accessibility, privacy, terms, hyperlink-policy, copyright, help, screen-reader-access).';
comment on column content.pages.slug is 'URL-safe identifier, unique per district and kind among live rows (e.g. district-profile, drda-profile, a scheme slug).';
comment on column content.pages.category is 'Scheme category key (configuration, e.g. loan, skill, farm) used by the schemes page filters; null for other kinds.';
comment on column content.pages.audiences is 'Audience keys a scheme is for (e.g. women, farmers, youth, entrepreneurs; empty = everyone).';
comment on column content.pages.programme_code is 'Code of the programme in proj.programmes once that module exists (ADR-17); null until then.';
comment on column content.pages.sort_order is 'Display order within its kind (lower first).';

create index pages_district_idx on content.pages (district_id);
create index pages_geo_path_gist on content.pages using gist (geo_path);
create unique index pages_slug_idx on content.pages (district_id, kind, slug) where deleted_at is null;
create unique index pages_source_idx on content.pages (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- content.page_translations (district and geography inherited from the page)
-- ---------------------------------------------------------------------------------------------
create table content.page_translations (
  id               uuid primary key default gen_random_uuid(),
  page_id          uuid not null references content.pages (id),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  locale           text not null check (locale in ('te', 'en')),
  title            text not null check (length(title) between 1 and 200),
  summary          text check (summary is null or length(summary) <= 500),
  body_text        text check (body_text is null or length(body_text) <= 50000),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'public',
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

comment on table content.page_translations is 'Telugu and English text of a content.pages row (one row per locale). District and geography are copied from the page by trigger; visible to anon only while the page is published.';
comment on column content.page_translations.page_id is 'The page this text belongs to (fixed after insert).';
comment on column content.page_translations.district_id is 'District of the page (copied from content.pages by trigger).';
comment on column content.page_translations.geo_unit_id is 'Geography of the page (copied from content.pages by trigger).';
comment on column content.page_translations.locale is 'te | en.';
comment on column content.page_translations.title is 'Page title in this language (the page''s h1).';
comment on column content.page_translations.summary is 'One-line lead shown under the title and on cards.';
comment on column content.page_translations.body_text is 'Body as plain text; blank lines separate paragraphs (no HTML; DATABASE_DESIGN §10.1).';

create index page_translations_district_idx on content.page_translations (district_id);
create index page_translations_geo_path_gist on content.page_translations using gist (geo_path);
create index page_translations_page_idx on content.page_translations (page_id);
create unique index page_translations_locale_idx on content.page_translations (page_id, locale) where deleted_at is null;
create unique index page_translations_source_idx on content.page_translations (source_system, source_record_id) where source_record_id is not null;

create function content.tg_translation_inherit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_page content.pages%rowtype;
begin
  if tg_op = 'UPDATE' and new.page_id is distinct from old.page_id then
    raise exception using errcode = '42501', message = 'translation: the page of a translation is fixed';
  end if;
  select * into v_page from content.pages p where p.id = new.page_id;
  if not found then
    raise exception using errcode = '23503', message = 'translation: page not found';
  end if;
  new.district_id := v_page.district_id;
  new.geo_unit_id := v_page.geo_unit_id;
  new.trust_level := v_page.trust_level;
  if auth.uid() is not null and v_page.status in ('published', 'withdrawn')
     and not authz.can('content.publish', v_page.district_id, v_page.geo_path) then
    raise exception using errcode = '42501', message = 'translation: changing the text of a published page needs content.publish';
  end if;
  return new;
end;
$$;

comment on function content.tg_translation_inherit() is 'BEFORE INSERT/UPDATE on content.page_translations: copies district, geography and trust level from the page; the page is fixed; editing the text of a published or withdrawn page needs content.publish.';
revoke execute on function content.tg_translation_inherit() from public;

-- ---------------------------------------------------------------------------------------------
-- content.media (metadata; files live in the public-media bucket once published, SECURITY_DESIGN §4)
-- ---------------------------------------------------------------------------------------------
create table content.media (
  id                  uuid primary key default gen_random_uuid(),
  district_id         uuid not null references core.districts (id),
  geo_unit_id         uuid references geo.geo_units (id),
  geo_path            extensions.ltree,
  kind                text not null check (kind in ('image', 'pdf', 'video')),
  usage               text not null check (usage in ('hero_slide', 'gallery', 'person_photo', 'document_file', 'post_image')),
  storage_bucket      text not null default 'public-media' check (storage_bucket ~ '^[a-z0-9-]+$'),
  storage_path        text not null check (storage_path ~ '^[A-Za-z0-9/_.-]+$' and storage_path !~ '\.\.' and length(storage_path) <= 400),
  mime_type           text not null check (mime_type ~ '^[a-z]+/[a-z0-9.+-]+$'),
  bytes               bigint check (bytes is null or bytes > 0),
  sha256              text check (sha256 is null or sha256 ~ '^[0-9a-f]{64}$'),
  width               integer check (width is null or width > 0),
  height              integer check (height is null or height > 0),
  alt_en              text check (alt_en is null or length(alt_en) <= 300),
  alt_te              text check (alt_te is null or length(alt_te) <= 300),
  caption_en          text check (caption_en is null or length(caption_en) <= 300),
  caption_te          text check (caption_te is null or length(caption_te) <= 300),
  credit              text check (credit is null or length(credit) <= 200),
  rights_confirmed_at timestamptz,
  sort_order          integer not null default 100,
  status              text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by         uuid references auth.users (id) on delete set null,
  approved_at         timestamptz,
  published_by        uuid references auth.users (id) on delete set null,
  published_at        timestamptz,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level         core.trust_level not null default 'reported',
  data_class          core.data_class not null default 'public',
  source_system       text not null default 'portal',
  source_record_id    text,
  import_batch_id     uuid,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint media_published_stamped check (status <> 'published' or published_at is not null),
  constraint media_rights_before_publish check (status <> 'published' or kind = 'pdf' or rights_confirmed_at is not null)
);

comment on table content.media is 'Images, PDFs and videos of a district''s public site (metadata). A photo or video is published only with rights and the consent of the people shown confirmed (DESIGN_DIRECTION §4.5); never newspaper, social-media or stock images.';
comment on column content.media.kind is 'image | pdf | video.';
comment on column content.media.usage is 'Where it is used: hero_slide | gallery | person_photo | document_file | post_image.';
comment on column content.media.storage_bucket is 'Supabase Storage bucket (public-media once published, SECURITY_DESIGN §4).';
comment on column content.media.storage_path is 'Object path in the bucket: d/{district_code}/content/{yyyy}/{uuid}.{ext}.';
comment on column content.media.mime_type is 'MIME type checked at upload.';
comment on column content.media.bytes is 'File size in bytes (shown next to PDF links, GIGW).';
comment on column content.media.sha256 is 'SHA-256 of the file (hex), for integrity.';
comment on column content.media.width is 'Image or video width in pixels (prevents layout shift).';
comment on column content.media.height is 'Image or video height in pixels (prevents layout shift).';
comment on column content.media.alt_en is 'Alternative text in English (WCAG 1.1.1).';
comment on column content.media.alt_te is 'Alternative text in Telugu.';
comment on column content.media.caption_en is 'Caption in English.';
comment on column content.media.caption_te is 'Caption in Telugu.';
comment on column content.media.credit is 'Photo credit as approved.';
comment on column content.media.rights_confirmed_at is 'When the uploader confirmed the rights and the written consent of the people shown; required to publish an image or video.';
comment on column content.media.sort_order is 'Display order (slides, gallery).';

create index media_district_idx on content.media (district_id);
create index media_geo_path_gist on content.media using gist (geo_path);
create unique index media_source_idx on content.media (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- content.documents
-- ---------------------------------------------------------------------------------------------
create table content.documents (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('report', 'notice', 'publication', 'order', 'form', 'other')),
  title_en         text not null check (length(title_en) between 1 and 300),
  title_te         text check (title_te is null or length(title_te) <= 300),
  description_en   text check (description_en is null or length(description_en) <= 1000),
  description_te   text check (description_te is null or length(description_te) <= 1000),
  issued_on        date,
  language         text not null default 'both' check (language in ('te', 'en', 'both')),
  media_id         uuid references content.media (id),
  status           text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by      uuid references auth.users (id) on delete set null,
  approved_at      timestamptz,
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'public',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint documents_published_stamped check (status <> 'published' or published_at is not null)
);

comment on table content.documents is 'Public reports and PDFs of a district (DATABASE_DESIGN §10). The file is a content.media row; reports show an honest empty state until approved documents are published.';
comment on column content.documents.kind is 'report | notice | publication | order | form | other.';
comment on column content.documents.title_en is 'Title in English.';
comment on column content.documents.title_te is 'Title in Telugu.';
comment on column content.documents.description_en is 'Short description in English.';
comment on column content.documents.description_te is 'Short description in Telugu.';
comment on column content.documents.issued_on is 'Issue date printed on the document.';
comment on column content.documents.language is 'Language of the file: te | en | both.';
comment on column content.documents.media_id is 'The file (content.media, kind pdf).';

create index documents_district_idx on content.documents (district_id);
create index documents_geo_path_gist on content.documents using gist (geo_path);
create unique index documents_source_idx on content.documents (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- content.posts (announcements, tenders, news, events, stories)
-- ---------------------------------------------------------------------------------------------
create table content.posts (
  id                  uuid primary key default gen_random_uuid(),
  district_id         uuid not null references core.districts (id),
  geo_unit_id         uuid references geo.geo_units (id),
  geo_path            extensions.ltree,
  kind                text not null check (kind in ('announcement', 'tender', 'news', 'event', 'story')),
  title_en            text not null check (length(title_en) between 1 and 300),
  title_te            text check (title_te is null or length(title_te) <= 300),
  summary_en          text check (summary_en is null or length(summary_en) <= 600),
  summary_te          text check (summary_te is null or length(summary_te) <= 600),
  body_en             text check (body_en is null or length(body_en) <= 20000),
  body_te             text check (body_te is null or length(body_te) <= 20000),
  issued_on           date,
  last_date           date,
  event_starts_at     timestamptz,
  event_ends_at       timestamptz,
  place_en            text check (place_en is null or length(place_en) <= 200),
  place_te            text check (place_te is null or length(place_te) <= 200),
  reference_no        text check (reference_no is null or length(reference_no) <= 120),
  document_id         uuid references content.documents (id),
  media_id            uuid references content.media (id),
  consent_recorded_at timestamptz,
  status              text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by         uuid references auth.users (id) on delete set null,
  approved_at         timestamptz,
  published_by        uuid references auth.users (id) on delete set null,
  published_at        timestamptz,
  record_status       text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level         core.trust_level not null default 'reported',
  data_class          core.data_class not null default 'public',
  source_system       text not null default 'portal',
  source_record_id    text,
  import_batch_id     uuid,
  created_at          timestamptz not null default now(),
  created_by          uuid references auth.users (id) on delete set null,
  updated_at          timestamptz not null default now(),
  updated_by          uuid references auth.users (id) on delete set null,
  row_version         integer not null default 1,
  deleted_at          timestamptz,
  constraint posts_published_stamped check (status <> 'published' or published_at is not null),
  constraint posts_dates_ordered check (last_date is null or issued_on is null or last_date >= issued_on),
  constraint posts_event_ordered check (event_ends_at is null or event_starts_at is null or event_ends_at >= event_starts_at),
  constraint posts_story_consent check (status <> 'published' or kind <> 'story' or consent_recorded_at is not null)
);

comment on table content.posts is 'Announcements, tenders, news, events and stories of a district (PUBLIC_WEBSITE_SITEMAP §1 /updates, /stories). Items past their last date move to the archive automatically. A story is published only with written consent recorded.';
comment on column content.posts.kind is 'announcement | tender | news | event | story.';
comment on column content.posts.title_en is 'Title in English.';
comment on column content.posts.title_te is 'Title in Telugu.';
comment on column content.posts.summary_en is 'Short summary in English.';
comment on column content.posts.summary_te is 'Short summary in Telugu.';
comment on column content.posts.body_en is 'Body in English (plain text).';
comment on column content.posts.body_te is 'Body in Telugu (plain text).';
comment on column content.posts.issued_on is 'Issue date of the notice or news item.';
comment on column content.posts.last_date is 'Closing date (tenders, notices); after it the item is listed in the archive (GIGW).';
comment on column content.posts.event_starts_at is 'Event start (events).';
comment on column content.posts.event_ends_at is 'Event end (events).';
comment on column content.posts.place_en is 'Place in English (events).';
comment on column content.posts.place_te is 'Place in Telugu (events).';
comment on column content.posts.reference_no is 'Reference or tender number as printed.';
comment on column content.posts.document_id is 'Attached document (PDF), if any.';
comment on column content.posts.media_id is 'Approved photo for the item, if any.';
comment on column content.posts.consent_recorded_at is 'When the written consent of the story subject was recorded (required to publish a story; DPDP).';

create index posts_district_idx on content.posts (district_id);
create index posts_geo_path_gist on content.posts using gist (geo_path);
create index posts_kind_idx on content.posts (district_id, kind, issued_on desc);
create unique index posts_source_idx on content.posts (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- content.offices
-- ---------------------------------------------------------------------------------------------
create table content.offices (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('drda', 'mandal', 'other')),
  name_en          text not null check (length(name_en) between 1 and 200),
  name_te          text check (name_te is null or length(name_te) <= 200),
  address_en       text check (address_en is null or length(address_en) <= 500),
  address_te       text check (address_te is null or length(address_te) <= 500),
  phone            text check (phone is null or phone ~ '^[0-9 +()-]{3,20}$'),
  email            text check (email is null or (email = lower(email) and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  hours_en         text check (hours_en is null or length(hours_en) <= 200),
  hours_te         text check (hours_te is null or length(hours_te) <= 200),
  services_en      text check (services_en is null or length(services_en) <= 1000),
  services_te      text check (services_te is null or length(services_te) <= 1000),
  sort_order       integer not null default 100,
  status           text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by      uuid references auth.users (id) on delete set null,
  approved_at      timestamptz,
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'public',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint offices_published_stamped check (status <> 'published' or published_at is not null),
  constraint offices_mandal_has_unit check (kind <> 'mandal' or geo_unit_id is not null)
);

comment on table content.offices is 'Public contact details of the DRDA office and the mandal offices of a district (office numbers and addresses only, never personal numbers). The Contact page shows them once published.';
comment on column content.offices.kind is 'drda | mandal | other. A mandal office carries its LGD mandal in geo_unit_id.';
comment on column content.offices.name_en is 'Office name in English.';
comment on column content.offices.name_te is 'Office name in Telugu.';
comment on column content.offices.address_en is 'Postal address in English.';
comment on column content.offices.address_te is 'Postal address in Telugu.';
comment on column content.offices.phone is 'Office telephone number (not a personal number).';
comment on column content.offices.email is 'Office email address (lower case).';
comment on column content.offices.hours_en is 'Opening hours in English.';
comment on column content.offices.hours_te is 'Opening hours in Telugu.';
comment on column content.offices.services_en is 'What a visitor can get at this office, in English.';
comment on column content.offices.services_te is 'What a visitor can get at this office, in Telugu.';
comment on column content.offices.sort_order is 'Display order (lower first).';

create index offices_district_idx on content.offices (district_id);
create index offices_geo_path_gist on content.offices using gist (geo_path);
create index offices_unit_idx on content.offices (geo_unit_id);
create unique index offices_source_idx on content.offices (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- content.people (who's who, our team)
-- ---------------------------------------------------------------------------------------------
create table content.people (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  kind             text not null check (kind in ('leader', 'team')),
  designation_en   text not null check (length(designation_en) between 1 and 200),
  designation_te   text check (designation_te is null or length(designation_te) <= 200),
  name_en          text check (name_en is null or length(name_en) <= 200),
  name_te          text check (name_te is null or length(name_te) <= 200),
  organisation_en  text check (organisation_en is null or length(organisation_en) <= 200),
  organisation_te  text check (organisation_te is null or length(organisation_te) <= 200),
  office_phone     text check (office_phone is null or office_phone ~ '^[0-9 +()-]{3,20}$'),
  photo_media_id   uuid references content.media (id),
  sort_order       integer not null default 100,
  status           text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'published', 'withdrawn')),
  approved_by      uuid references auth.users (id) on delete set null,
  approved_at      timestamptz,
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz,
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'reported',
  data_class       core.data_class not null default 'public',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint people_published_stamped check (status <> 'published' or published_at is not null)
);

comment on table content.people is 'Leadership ("Who''s who") and team entries of a district public site. Officials appear by designation only until a name and an official photo are approved (PUBLIC_WEBSITE_SITEMAP §1).';
comment on column content.people.kind is 'leader (Who''s who) | team (Our team).';
comment on column content.people.designation_en is 'Designation in English, e.g. Project Director, DRDA.';
comment on column content.people.designation_te is 'Designation in Telugu.';
comment on column content.people.name_en is 'Name in English once approved; null = shown by designation only.';
comment on column content.people.name_te is 'Name in Telugu once approved.';
comment on column content.people.organisation_en is 'Organisation in English.';
comment on column content.people.organisation_te is 'Organisation in Telugu.';
comment on column content.people.office_phone is 'Office number of the post (never a personal number).';
comment on column content.people.photo_media_id is 'Approved official photo (content.media, usage person_photo); null = drawn placeholder.';
comment on column content.people.sort_order is 'Display order (lower first).';

create index people_district_idx on content.people (district_id);
create index people_geo_path_gist on content.people using gist (geo_path);
create unique index people_source_idx on content.people (source_system, source_record_id) where source_record_id is not null;

-- ---------------------------------------------------------------------------------------------
-- analytics.published_figures (immutable dated snapshots)
-- ---------------------------------------------------------------------------------------------
create table analytics.published_figures (
  id               uuid primary key default gen_random_uuid(),
  district_id      uuid not null references core.districts (id),
  geo_unit_id      uuid references geo.geo_units (id),
  geo_path         extensions.ltree,
  indicator_code   text not null check (indicator_code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  value            numeric not null,
  unit             text not null default 'count' check (unit in ('count', 'percent', 'inr')),
  as_of            date not null,
  period_label     text check (period_label is null or length(period_label) <= 80),
  source_note_en   text not null check (length(source_note_en) between 1 and 500),
  source_note_te   text check (source_note_te is null or length(source_note_te) <= 500),
  status           text not null default 'published' check (status in ('published', 'withdrawn')),
  published_by     uuid references auth.users (id) on delete set null,
  published_at     timestamptz not null default now(),
  withdrawn_by     uuid references auth.users (id) on delete set null,
  withdrawn_at     timestamptz,
  withdrawn_reason text check (withdrawn_reason is null or length(withdrawn_reason) <= 500),
  record_status    text not null default 'active' check (record_status in ('active', 'inactive', 'merged', 'deleted')),
  trust_level      core.trust_level not null default 'published',
  data_class       core.data_class not null default 'public',
  source_system    text not null default 'portal',
  source_record_id text,
  import_batch_id  uuid,
  created_at       timestamptz not null default now(),
  created_by       uuid references auth.users (id) on delete set null,
  updated_at       timestamptz not null default now(),
  updated_by       uuid references auth.users (id) on delete set null,
  row_version      integer not null default 1,
  deleted_at       timestamptz,
  constraint published_figures_withdrawn_consistent check ((status = 'withdrawn') = (withdrawn_at is not null))
);

comment on table analytics.published_figures is 'Immutable dated snapshots of public statistics (DATABASE_DESIGN §10, §10.1): indicator, district, geography, as-of date, value and source note. After insert only a withdrawal may change a row; a correction is a new snapshot.';
comment on column analytics.published_figures.district_id is 'District the figure describes (tenant).';
comment on column analytics.published_figures.geo_unit_id is 'Geography the figure describes; null = the whole district.';
comment on column analytics.published_figures.geo_path is 'Path of geo_unit_id (set by trigger); null = district level.';
comment on column analytics.published_figures.indicator_code is 'Indicator code (SCHEME_CATALOGUE, e.g. cbo.shg_count); the label comes from the indicator registry / i18n.';
comment on column analytics.published_figures.value is 'The published value.';
comment on column analytics.published_figures.unit is 'count | percent | inr.';
comment on column analytics.published_figures.as_of is 'Date the value describes (shown as "as of").';
comment on column analytics.published_figures.period_label is 'Optional period label, e.g. 2026-27 Q2.';
comment on column analytics.published_figures.source_note_en is 'Source note shown with the figure, in English (every number has a source).';
comment on column analytics.published_figures.source_note_te is 'Source note in Telugu.';
comment on column analytics.published_figures.status is 'published | withdrawn. A withdrawn figure is no longer shown; it is never edited.';
comment on column analytics.published_figures.published_by is 'auth.users id that published the figure (from the session).';
comment on column analytics.published_figures.published_at is 'When the figure was published (set by trigger).';
comment on column analytics.published_figures.withdrawn_by is 'auth.users id that withdrew the figure (from the session).';
comment on column analytics.published_figures.withdrawn_at is 'When the figure was withdrawn (set by trigger).';
comment on column analytics.published_figures.withdrawn_reason is 'Why the figure was withdrawn (required).';

create index published_figures_district_idx on analytics.published_figures (district_id);
create index published_figures_geo_path_gist on analytics.published_figures using gist (geo_path);
create index published_figures_indicator_idx on analytics.published_figures (district_id, indicator_code, as_of desc);
create unique index published_figures_source_idx on analytics.published_figures (source_system, source_record_id) where source_record_id is not null;

create function analytics.tg_figures_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mutable text[] := array['status', 'withdrawn_by', 'withdrawn_at', 'withdrawn_reason',
                            'created_at', 'created_by', 'updated_at', 'updated_by', 'row_version'];
begin
  if tg_op = 'INSERT' then
    if new.status <> 'published' then
      raise exception using errcode = '22023', message = 'figure: a figure is inserted as published';
    end if;
    new.published_at := now();
    new.published_by := auth.uid();
    new.withdrawn_at := null; new.withdrawn_by := null; new.withdrawn_reason := null;
    new.trust_level := 'published';
    return new;
  end if;

  if (to_jsonb(new) - v_mutable) is distinct from (to_jsonb(old) - v_mutable) then
    raise exception using errcode = '42501', message = 'figure: published figures are immutable; withdraw it and publish a new snapshot';
  end if;
  if old.status = 'withdrawn' then
    if (new.status, new.withdrawn_reason) is distinct from (old.status, old.withdrawn_reason) then
      raise exception using errcode = '42501', message = 'figure: a withdrawn figure stays withdrawn';
    end if;
    new.withdrawn_at := old.withdrawn_at; new.withdrawn_by := old.withdrawn_by;
  elsif new.status = 'withdrawn' then
    if coalesce(trim(new.withdrawn_reason), '') = '' then
      raise exception using errcode = '22023', message = 'figure: a withdrawal needs a reason';
    end if;
    new.withdrawn_at := now();
    new.withdrawn_by := auth.uid();
  else
    new.withdrawn_at := null; new.withdrawn_by := null; new.withdrawn_reason := null;
  end if;
  return new;
end;
$$;

comment on function analytics.tg_figures_guard() is 'BEFORE INSERT/UPDATE on analytics.published_figures: inserted as published (stamped from the session); afterwards only published -> withdrawn with a reason; every other column is immutable.';
revoke execute on function analytics.tg_figures_guard() from public;

-- ---------------------------------------------------------------------------------------------
-- Triggers (names order the BEFORE triggers: geography, inherit/guard, housekeeping; audit after).
-- ---------------------------------------------------------------------------------------------
create trigger pages_05_geo_path before insert or update on content.pages for each row execute function geo.tg_set_geo_path();
create trigger pages_10_workflow before insert or update on content.pages for each row execute function content.tg_workflow_guard();
create trigger pages_20_housekeeping before insert or update on content.pages for each row execute function core.tg_row_housekeeping();
create trigger pages_90_audit after insert or update or delete on content.pages for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger page_translations_03_inherit before insert or update on content.page_translations for each row execute function content.tg_translation_inherit();
create trigger page_translations_05_geo_path before insert or update on content.page_translations for each row execute function geo.tg_set_geo_path();
create trigger page_translations_20_housekeeping before insert or update on content.page_translations for each row execute function core.tg_row_housekeeping();
create trigger page_translations_90_audit after insert or update or delete on content.page_translations for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger media_05_geo_path before insert or update on content.media for each row execute function geo.tg_set_geo_path();
create trigger media_10_workflow before insert or update on content.media for each row execute function content.tg_workflow_guard();
create trigger media_20_housekeeping before insert or update on content.media for each row execute function core.tg_row_housekeeping();
create trigger media_90_audit after insert or update or delete on content.media for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger documents_05_geo_path before insert or update on content.documents for each row execute function geo.tg_set_geo_path();
create trigger documents_10_workflow before insert or update on content.documents for each row execute function content.tg_workflow_guard();
create trigger documents_20_housekeeping before insert or update on content.documents for each row execute function core.tg_row_housekeeping();
create trigger documents_90_audit after insert or update or delete on content.documents for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger posts_05_geo_path before insert or update on content.posts for each row execute function geo.tg_set_geo_path();
create trigger posts_10_workflow before insert or update on content.posts for each row execute function content.tg_workflow_guard();
create trigger posts_20_housekeeping before insert or update on content.posts for each row execute function core.tg_row_housekeeping();
create trigger posts_90_audit after insert or update or delete on content.posts for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger offices_05_geo_path before insert or update on content.offices for each row execute function geo.tg_set_geo_path();
create trigger offices_10_workflow before insert or update on content.offices for each row execute function content.tg_workflow_guard();
create trigger offices_20_housekeeping before insert or update on content.offices for each row execute function core.tg_row_housekeeping();
create trigger offices_90_audit after insert or update or delete on content.offices for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger people_05_geo_path before insert or update on content.people for each row execute function geo.tg_set_geo_path();
create trigger people_10_workflow before insert or update on content.people for each row execute function content.tg_workflow_guard();
create trigger people_20_housekeeping before insert or update on content.people for each row execute function core.tg_row_housekeeping();
create trigger people_90_audit after insert or update or delete on content.people for each row execute function audit.tg_row_change('id', 'district_id', '');

create trigger published_figures_05_geo_path before insert or update on analytics.published_figures for each row execute function geo.tg_set_geo_path();
create trigger published_figures_10_guard before insert or update on analytics.published_figures for each row execute function analytics.tg_figures_guard();
create trigger published_figures_20_housekeeping before insert or update on analytics.published_figures for each row execute function core.tg_row_housekeeping();
create trigger published_figures_90_audit after insert or update or delete on analytics.published_figures for each row execute function audit.tg_row_change('id', 'district_id', '');

-- ---------------------------------------------------------------------------------------------
-- Row level security. Staff: authz.can over district + geography. Public site: anon, published rows of a
-- site-enabled district only. No delete policies (soft delete, SECURITY_DESIGN §2.3).
-- ---------------------------------------------------------------------------------------------
alter table content.pages enable row level security;
alter table content.page_translations enable row level security;
alter table content.media enable row level security;
alter table content.documents enable row level security;
alter table content.posts enable row level security;
alter table content.offices enable row level security;
alter table content.people enable row level security;
alter table analytics.published_figures enable row level security;

create policy pages_select on content.pages for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy pages_insert on content.pages for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy pages_update on content.pages for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy pages_public_select on content.pages for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy page_translations_select on content.page_translations for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy page_translations_insert on content.page_translations for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path) or authz.can('content.page.update', district_id, geo_path));
create policy page_translations_update on content.page_translations for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.publish', district_id, geo_path));
create policy page_translations_public_select on content.page_translations for select to anon
  using (deleted_at is null and authz.public_site_enabled(district_id)
         and exists (select 1 from content.pages p where p.id = page_id and p.status = 'published' and p.deleted_at is null));

create policy media_select on content.media for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy media_insert on content.media for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy media_update on content.media for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy media_public_select on content.media for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy documents_select on content.documents for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy documents_insert on content.documents for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy documents_update on content.documents for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy documents_public_select on content.documents for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy posts_select on content.posts for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy posts_insert on content.posts for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy posts_update on content.posts for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy posts_public_select on content.posts for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy offices_select on content.offices for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy offices_insert on content.offices for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy offices_update on content.offices for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy offices_public_select on content.offices for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy people_select on content.people for select to authenticated
  using (authz.can('content.page.read', district_id, geo_path));
create policy people_insert on content.people for insert to authenticated
  with check (authz.can('content.page.create', district_id, geo_path));
create policy people_update on content.people for update to authenticated
  using (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
         or authz.can('content.publish', district_id, geo_path))
  with check (authz.can('content.page.update', district_id, geo_path) or authz.can('content.page.approve', district_id, geo_path)
              or authz.can('content.publish', district_id, geo_path));
create policy people_public_select on content.people for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

create policy published_figures_select on analytics.published_figures for select to authenticated
  using (authz.can('analytics.figure.read', district_id, geo_path) or authz.can('analytics.figure.publish', district_id, geo_path));
create policy published_figures_insert on analytics.published_figures for insert to authenticated
  with check (authz.can('analytics.figure.publish', district_id, geo_path));
create policy published_figures_update on analytics.published_figures for update to authenticated
  using (authz.can('analytics.figure.publish', district_id, geo_path))
  with check (authz.can('analytics.figure.publish', district_id, geo_path));
create policy published_figures_public_select on analytics.published_figures for select to anon
  using (status = 'published' and deleted_at is null and authz.public_site_enabled(district_id));

-- ---------------------------------------------------------------------------------------------
-- Grants. Staff: select/insert/update (no delete). anon: column-level select on public columns only.
-- ---------------------------------------------------------------------------------------------
grant usage on schema content, analytics to anon, authenticated, service_role;
grant select, insert, update on content.pages, content.page_translations, content.media, content.documents,
  content.posts, content.offices, content.people, analytics.published_figures to authenticated;
grant all on content.pages, content.page_translations, content.media, content.documents,
  content.posts, content.offices, content.people, analytics.published_figures to service_role;

grant select (id, district_id, kind, slug, category, audiences, programme_code, sort_order, status, published_at,
              updated_at, deleted_at, trust_level) on content.pages to anon;
grant select (id, page_id, district_id, locale, title, summary, body_text, updated_at, deleted_at)
  on content.page_translations to anon;
grant select (id, district_id, kind, usage, storage_bucket, storage_path, mime_type, bytes, width, height, alt_en, alt_te,
              caption_en, caption_te, credit, sort_order, status, published_at, updated_at, deleted_at) on content.media to anon;
grant select (id, district_id, kind, title_en, title_te, description_en, description_te, issued_on, language, media_id,
              status, published_at, updated_at, deleted_at) on content.documents to anon;
grant select (id, district_id, kind, title_en, title_te, summary_en, summary_te, body_en, body_te, issued_on, last_date,
              event_starts_at, event_ends_at, place_en, place_te, reference_no, document_id, media_id, status,
              published_at, updated_at, deleted_at, trust_level) on content.posts to anon;
grant select (id, district_id, geo_unit_id, kind, name_en, name_te, address_en, address_te, phone, email, hours_en, hours_te,
              services_en, services_te, sort_order, status, published_at, updated_at, deleted_at) on content.offices to anon;
grant select (id, district_id, kind, designation_en, designation_te, name_en, name_te, organisation_en, organisation_te,
              office_phone, photo_media_id, sort_order, status, published_at, updated_at, deleted_at) on content.people to anon;
grant select (id, district_id, geo_unit_id, indicator_code, value, unit, as_of, period_label, source_note_en, source_note_te,
              status, published_at, deleted_at, trust_level) on analytics.published_figures to anon;

-- The public site labels "last updated" from the district row and filters soft-deleted rows explicitly.
grant select (updated_at, deleted_at) on core.districts to anon;
grant select (deleted_at) on core.district_domains to anon;

-- ---------------------------------------------------------------------------------------------
-- Comments on the standard and workflow columns of every new table (DATABASE_DESIGN §2, §10.1).
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_table text;
  v_col   record;
begin
  foreach v_table in array array['content.pages', 'content.page_translations', 'content.media', 'content.documents',
                                 'content.posts', 'content.offices', 'content.people', 'analytics.published_figures'] loop
    for v_col in
      select c.column_name, v.txt
        from information_schema.columns c
        join (values
          ('id', 'Row id.'),
          ('district_id', 'District that owns the row (tenant); every query is filtered by it.'),
          ('geo_unit_id', 'Lowest applicable geography (geo.geo_units.id) in the same district; null = district level.'),
          ('geo_path', 'Path of geo_unit_id (set by trigger); drives RLS. Null = district level.'),
          ('status', 'Publication workflow: draft | in_review | approved | published | withdrawn. Only published rows reach the public site.'),
          ('approved_by', 'auth.users id that approved the item (set by trigger from the session).'),
          ('approved_at', 'When the item was approved (set by trigger).'),
          ('published_by', 'auth.users id that published the item (set by trigger from the session).'),
          ('published_at', 'When the item was published (set by trigger).'),
          ('record_status', 'active | inactive | merged | deleted.'),
          ('trust_level', 'Trust ladder (ADR-08); follows the workflow: approved -> approved, published -> published.'),
          ('data_class', 'Data classification; public content (shown only once published).'),
          ('source_system', 'Origin of the row: portal unless imported.'),
          ('source_record_id', 'Id in the source system, when imported.'),
          ('import_batch_id', 'Data Exchange batch that loaded the row (FK added with the data-exchange module).'),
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
