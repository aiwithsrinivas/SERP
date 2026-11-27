-- Public site slice 1 (DATABASE_DESIGN §10.1, ADR-24): anon reads ONLY published rows of site-enabled districts and
-- only through public_site.* (content/analytics are not exposed; direct reads still obey the anon policies and column
-- grants); the publication workflow (draft -> approved -> published -> withdrawn) is enforced in the database; the
-- staff RLS matrix (role x district x action) for the new tables; immutable published figures.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

-- A district whose site is NOT switched on (first planned district by LGD code).
select tests.remember('C', (select d.id from core.districts d where d.status = 'planned' order by d.lgd_code limit 1));

-- ===== structure ================================================================================
select tables_are('content', array['pages', 'page_translations', 'media', 'documents', 'posts', 'offices', 'people', 'products'], 'content tables (DATABASE_DESIGN §10.1; products §10.3, tested in 300-304)');
select tables_are('analytics', array['published_figures'], 'analytics tables');
select tables_are('public_site', array[]::name[], 'public_site holds functions only');
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('content', 'analytics') and c.relkind in ('r', 'p') and not c.relrowsecurity),
  0::bigint, 'RLS is enabled on every content and analytics table');
select policies_are('content', 'pages', array['pages_select', 'pages_insert', 'pages_update', 'pages_public_select']);
select policies_are('content', 'page_translations', array['page_translations_select', 'page_translations_insert', 'page_translations_update', 'page_translations_public_select']);
select policies_are('content', 'media', array['media_select', 'media_insert', 'media_update', 'media_public_select']);
select policies_are('content', 'documents', array['documents_select', 'documents_insert', 'documents_update', 'documents_public_select']);
select policies_are('content', 'posts', array['posts_select', 'posts_insert', 'posts_update', 'posts_public_select']);
select policies_are('content', 'offices', array['offices_select', 'offices_insert', 'offices_update', 'offices_public_select']);
select policies_are('content', 'people', array['people_select', 'people_insert', 'people_update', 'people_public_select']);
select policies_are('analytics', 'published_figures', array['published_figures_select', 'published_figures_insert', 'published_figures_update', 'published_figures_public_select']);
select is(
  (select count(*) from pg_policies where schemaname in ('content', 'analytics') and cmd in ('DELETE', 'ALL')),
  0::bigint, 'no DELETE policy on content or analytics');
select is(
  (select count(*) from pg_policies where schemaname in ('content', 'analytics') and 'anon' = any (roles)
      and cmd <> 'SELECT'),
  0::bigint, 'anon policies are select-only');
select is(
  (select count(*) from pg_policies where schemaname in ('content', 'analytics') and 'anon' = any (roles)
      and coalesce(qual, '') not like '%public_site_enabled%'),
  0::bigint, 'every anon policy checks that the district''s public site is switched on');
select is(
  (select count(*) from information_schema.role_table_grants
    where table_schema in ('content', 'analytics') and grantee in ('anon', 'authenticated')
      and privilege_type in ('DELETE', 'TRUNCATE')),
  0::bigint, 'no DELETE or TRUNCATE grant on content or analytics');
select is(
  (select count(*) from information_schema.column_privileges
    where table_schema in ('content', 'analytics') and grantee = 'anon' and privilege_type <> 'SELECT'),
  0::bigint, 'anon holds only SELECT column privileges');
select ok(not has_column_privilege('anon', 'content.pages', 'created_by', 'select'), 'anon cannot read who created a page');
select ok(not has_column_privilege('anon', 'content.pages', 'approved_by', 'select'), 'anon cannot read who approved a page');
select ok(not has_column_privilege('anon', 'content.media', 'sha256', 'select'), 'anon cannot read internal media columns');
select ok(not has_column_privilege('anon', 'content.posts', 'consent_recorded_at', 'select'), 'anon cannot read consent records');
select ok(not has_schema_privilege('anon', 'geo', 'usage'), 'anon still has no access to schema geo');
select ok(not has_schema_privilege('anon', 'iam', 'usage'), 'anon still has no access to schema iam');
select ok(not has_table_privilege('anon', 'core.settings', 'select'), 'anon cannot read core.settings');
select ok(not has_schema_privilege('anon', 'portal', 'usage'), 'anon cannot use the portal RPC schema');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public_site' and p.prosecdef),
  0::bigint, 'every public_site function is SECURITY INVOKER (RLS decides every row)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public_site' and not coalesce(p.proconfig, '{}') @> array['search_path=""']),
  0::bigint, 'every public_site function pins search_path');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public_site' and has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users cannot call public_site (the public site has no session; staff use portal.*)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public_site' and not has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon can call every public_site function');
select ok(has_function_privilege('anon', 'authz.public_site_enabled(uuid)', 'execute'), 'anon policies can call authz.public_site_enabled');
select is(authz.public_setting('iam.invitation.ttl_hours', null), null, 'authz.public_setting refuses non-public keys');
select is(authz.public_setting('public_site.helpline', tests.id('C')), null, 'authz.public_setting returns nothing for a district without a site');

-- ===== configuration ============================================================================
select ok(authz.public_site_enabled(tests.id('A')), 'pilot A: public site switched on by seed');
select ok(authz.public_site_enabled(tests.id('B')), 'pilot B: public site switched on by seed');
select ok(not authz.public_site_enabled(tests.id('C')), 'planned district C: no public site');
select is(core.setting('public_site.enabled', null), 'false'::jsonb, 'platform default: public sites are off');
select isnt(core.setting('geo.lgd.snapshot', null) ->> 'extracted_at', null, 'the LGD snapshot source is recorded');

-- ===== fixtures (as the session owner, i.e. a system process) ===================================
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('A'), 'page', 'drda-profile', 'published') returning id)
select tests.remember('PA_pub', id) from x;
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('A'), 'page', 'district-profile', 'draft') returning id)
select tests.remember('PA_draft', id) from x;
with x as (insert into content.pages (district_id, kind, slug, category, status) values (tests.id('A'), 'scheme', 'sample-scheme', 'loan', 'published') returning id)
select tests.remember('PA_scheme', id) from x;
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('A'), 'page', 'approved-not-published', 'approved') returning id)
select tests.remember('PA_approved', id) from x;
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('B'), 'page', 'drda-profile', 'published') returning id)
select tests.remember('PB_pub', id) from x;
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('B'), 'page', 'district-profile', 'draft') returning id)
select tests.remember('PB_draft', id) from x;
with x as (insert into content.pages (district_id, kind, slug, status) values (tests.id('C'), 'page', 'drda-profile', 'published') returning id)
select tests.remember('PC_pub', id) from x;
with x as (insert into content.pages (district_id, geo_unit_id, kind, slug, status) values (tests.id('A'), tests.id('M1'), 'page', 'm1-page', 'draft') returning id)
select tests.remember('PA_m1', id) from x;

insert into content.page_translations (page_id, district_id, locale, title, summary, body_text) values
  (tests.id('PA_pub'), tests.id('B'), 'en', 'About the DRDA', 'Lead', 'First paragraph.' || chr(10) || chr(10) || 'Second paragraph.'),
  (tests.id('PA_pub'), tests.id('A'), 'te', 'డీఆర్‌డీఏ గురించి', null, null),
  (tests.id('PA_draft'), tests.id('A'), 'en', 'DRAFT district profile', null, 'Not public yet'),
  (tests.id('PA_scheme'), tests.id('A'), 'en', 'Sample scheme', 'One line', null),
  (tests.id('PA_approved'), tests.id('A'), 'en', 'Approved only', null, null),
  (tests.id('PB_pub'), tests.id('B'), 'en', 'About DRDA B', null, null),
  (tests.id('PB_draft'), tests.id('B'), 'en', 'DRAFT of B', null, null),
  (tests.id('PC_pub'), tests.id('C'), 'en', 'Site that is switched off', null, null);

select is((select district_id from content.page_translations where page_id = tests.id('PA_pub') and locale = 'en'), tests.id('A'),
  'translation: the district is inherited from the page (a wrong district on insert is corrected)');

insert into content.posts (district_id, kind, title_en, issued_on, last_date, status) values
  (tests.id('A'), 'announcement', 'Open announcement', current_date - 1, current_date + 10, 'published'),
  (tests.id('A'), 'tender', 'Closed tender', current_date - 30, current_date - 2, 'published'),
  (tests.id('A'), 'news', 'Draft news', current_date, null, 'draft'),
  (tests.id('B'), 'news', 'News of B', current_date, null, 'published');
insert into content.offices (district_id, geo_unit_id, kind, name_en, phone, status) values
  (tests.id('A'), tests.id('M1'), 'mandal', 'Mandal office M1', '0800 000000', 'published'),
  (tests.id('A'), null, 'drda', 'DRDA office (draft)', null, 'draft');
insert into content.people (district_id, kind, designation_en, status) values
  (tests.id('A'), 'leader', 'Project Director, DRDA', 'published'),
  (tests.id('A'), 'team', 'Draft team entry', 'draft');
insert into content.media (district_id, kind, usage, storage_path, mime_type, width, height, alt_en, rights_confirmed_at, status) values
  (tests.id('A'), 'image', 'hero_slide', 'd/a/content/2026/one.jpg', 'image/jpeg', 1600, 900, 'A photo', now(), 'published'),
  (tests.id('A'), 'image', 'hero_slide', 'd/a/content/2026/two.jpg', 'image/jpeg', 1600, 900, 'Draft photo', null, 'draft');
insert into analytics.published_figures (district_id, indicator_code, value, as_of, source_note_en) values
  (tests.id('A'), 'cbo.shg_count', 100, current_date - 10, 'Test source'),
  (tests.id('A'), 'cbo.shg_count', 120, current_date - 1, 'Test source, newer'),
  (tests.id('A'), 'cbo.vo_count', 5, current_date - 1, 'Test source');
update analytics.published_figures set status = 'withdrawn', withdrawn_reason = 'test'
 where district_id = tests.id('A') and indicator_code = 'cbo.vo_count';
insert into core.district_domains (hostname, district_id, is_primary, status) values
  ('site-a.test.invalid', tests.id('A'), true, 'active'),
  ('site-b.test.invalid', tests.id('B'), true, 'pending'),
  ('site-c.test.invalid', tests.id('C'), true, 'active');

-- ===== anon through public_site =================================================================
select tests.authenticate_anon();
select ok(exists (select 1 from public_site.sites() where code = tests.dcode(tests.id('A'))), 'sites: A is listed');
select ok(exists (select 1 from public_site.sites() where code = tests.dcode(tests.id('B'))), 'sites: B is listed');
select ok(not exists (select 1 from public_site.sites() where code = tests.dcode(tests.id('C'))), 'sites: C (site off) is not listed');
select is((select count(*) from public_site.sites()), (select count(*) from core.districts where status in ('pilot', 'live'))::bigint,
  'sites: only site-enabled districts (the pilots)');
select is((select code from public_site.resolve_host('site-a.test.invalid')), tests.dcode(tests.id('A')), 'resolve_host: an active hostname resolves');
select is((select code from public_site.resolve_host('SITE-A.test.INVALID')), tests.dcode(tests.id('A')), 'resolve_host: hostnames are case-insensitive');
select is((select count(*) from public_site.resolve_host('site-b.test.invalid')), 0::bigint, 'resolve_host: a pending hostname does not resolve');
select is((select count(*) from public_site.resolve_host('site-c.test.invalid')), 0::bigint, 'resolve_host: a district without a site does not resolve');
select is((select count(*) from public_site.resolve_host('unknown.test.invalid')), 0::bigint, 'resolve_host: unknown host = no mapping');
select is((select primary_hostname from public_site.sites() where code = tests.dcode(tests.id('A'))), 'site-a.test.invalid', 'sites: primary hostname');

select isnt(public_site.site(tests.dcode(tests.id('A'))), null, 'site: A has a public site');
select is(public_site.site(tests.dcode(tests.id('C'))), null, 'site: C has none (404)');
select is(public_site.site('no-such-district'), null, 'site: unknown code = null (404)');
select is(public_site.site(tests.dcode(tests.id('A'))) ->> 'helpline', '1902', 'site: helpline from core.settings');
select is(public_site.site(tests.dcode(tests.id('A'))) -> 'grievance_url', 'null'::jsonb, 'site: no grievance link until the Super Admin sets one');
select is((public_site.site(tests.dcode(tests.id('A'))) #>> '{lgd,mandals}')::bigint,
  (select count(*) from authz.public_mandals(tests.id('A'))), 'site: LGD mandal count');
select ok((public_site.site(tests.dcode(tests.id('A'))) #>> '{lgd,villages}')::bigint > 0, 'site: LGD village count');
select isnt(public_site.site(tests.dcode(tests.id('A'))) #>> '{lgd,snapshot,source}', null, 'site: LGD source label');
select isnt(public_site.site(tests.dcode(tests.id('A'))) ->> 'last_updated', null, 'site: last updated date');

select is((select count(*) from public_site.pages(tests.dcode(tests.id('A')), null)), 2::bigint, 'pages: A shows its 2 published pages only');
select is((select count(*) from public_site.pages(tests.dcode(tests.id('A')), 'scheme')), 1::bigint, 'pages: filtered by kind');
select ok(not exists (select 1 from public_site.pages(tests.dcode(tests.id('A')), null) where title_en like 'DRAFT%'), 'pages: drafts are never listed');
select ok(not exists (select 1 from public_site.pages(tests.dcode(tests.id('A')), null) where slug = 'approved-not-published'), 'pages: approved but unpublished pages are not listed');
select is((select count(*) from public_site.page(tests.dcode(tests.id('A')), 'page', 'district-profile')), 0::bigint, 'page: a draft page is not visible');
select is((select title_en from public_site.page(tests.dcode(tests.id('A')), 'page', 'drda-profile')), 'About the DRDA', 'page: a published page has its English text');
select is((select title_te from public_site.page(tests.dcode(tests.id('A')), 'page', 'drda-profile')), 'డీఆర్‌డీఏ గురించి', 'page: and its Telugu text');
select is((select count(*) from public_site.page(tests.dcode(tests.id('B')), 'page', 'district-profile')), 0::bigint, 'page: B''s draft is not visible either');
select is((select title_en from public_site.page(tests.dcode(tests.id('B')), 'page', 'drda-profile')), 'About DRDA B', 'page: each district sees its own page under the same slug');
select is((select count(*) from public_site.page(tests.dcode(tests.id('C')), 'page', 'drda-profile')), 0::bigint, 'page: a published page of a district without a site is not visible');

select is((select count(*) from public_site.posts(tests.dcode(tests.id('A')), null)), 2::bigint, 'posts: 2 published posts of A');
select is((select is_open from public_site.posts(tests.dcode(tests.id('A')), 'announcement')), true, 'posts: an item before its last date is open');
select is((select is_open from public_site.posts(tests.dcode(tests.id('A')), 'tender')), false, 'posts: an item past its last date is closed (archive)');
select is((select count(*) from public_site.posts(tests.dcode(tests.id('A')), 'news')), 0::bigint, 'posts: draft news is not visible');

select is((select count(*) from public_site.mandals(tests.dcode(tests.id('A')))), (select count(*) from authz.public_mandals(tests.id('A'))),
  'mandals: every LGD mandal of A');
select is((select office_name_en from public_site.mandals(tests.dcode(tests.id('A'))) where id = tests.id('M1')), 'Mandal office M1', 'mandals: M1 shows its published office');
select is((select office_name_en from public_site.mandals(tests.dcode(tests.id('A'))) where id = tests.id('M2')), null, 'mandals: M2 has no office yet');
select is((select count(*) from public_site.mandals(tests.dcode(tests.id('C')))), 0::bigint, 'mandals: none for a district without a site');
select is((select count(*) from public_site.offices(tests.dcode(tests.id('A')))), 0::bigint, 'offices: the draft DRDA office is not visible');
select is((select count(*) from public_site.people(tests.dcode(tests.id('A')))), 1::bigint, 'people: only the published entry');
select is((select count(*) from public_site.media(tests.dcode(tests.id('A')), 'hero_slide')), 1::bigint, 'media: only the published slide');
select is((select value from public_site.figures(tests.dcode(tests.id('A'))) where indicator_code = 'cbo.shg_count'), 120::numeric, 'figures: the latest published snapshot');
select is((select count(*) from public_site.figures(tests.dcode(tests.id('A'))) where indicator_code = 'cbo.vo_count'), 0::bigint, 'figures: a withdrawn figure is not shown');
select is((select count(*) from public_site.figures(tests.dcode(tests.id('B')))), 0::bigint, 'figures: B has none (site shows "DRDA to confirm")');

-- ===== anon directly (schemas not exposed; policies and column grants still hold) ===============
select is((select count(*) from content.pages), 3::bigint, 'anon direct: only published pages of site-enabled districts (A 2, B 1)');
select is((select count(*) from content.page_translations), 4::bigint, 'anon direct: only translations of published pages of site-enabled districts');
select is((select count(*) from content.posts where status <> 'published'), 0::bigint, 'anon direct: no unpublished post');
select is((select count(*) from analytics.published_figures where status <> 'published'), 0::bigint, 'anon direct: no withdrawn figure');
select throws_ok($$select created_by from content.pages$$, '42501', null, 'anon direct: cannot read housekeeping columns');
select throws_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('A'), 'page', 'x')$$, '42501', null, 'anon: cannot insert content');
select throws_ok($$update content.pages set slug = 'x'$$, '42501', null, 'anon: cannot update content');
select throws_ok($$insert into analytics.published_figures (district_id, indicator_code, value, as_of, source_note_en) values (tests.id('A'), 'cbo.shg_count', 1, current_date, 'x')$$,
  '42501', null, 'anon: cannot publish figures');
select throws_ok($$select count(*) from core.settings$$, '42501', null, 'anon: cannot read settings');
select throws_ok($$select count(*) from geo.geo_units$$, '42501', null, 'anon: cannot read geography directly');
select throws_ok($$select portal.my_context()$$, '42501', null, 'anon: cannot call portal functions');

-- ===== switching a site off hides everything at once ============================================
select tests.clear_authentication();
insert into core.settings (key, district_id, value) values ('public_site.enabled', tests.id('A'), 'false'::jsonb)
on conflict on constraint settings_key_district_uniq do update set value = excluded.value;
select tests.authenticate_anon();
select is(public_site.site(tests.dcode(tests.id('A'))), null, 'site off: A has no public site');
select is((select count(*) from public_site.pages(tests.dcode(tests.id('A')), null)), 0::bigint, 'site off: no pages');
select is((select count(*) from content.pages where district_id = tests.id('A')), 0::bigint, 'site off: direct reads return nothing');
select is((select count(*) from public_site.resolve_host('site-a.test.invalid')), 0::bigint, 'site off: the hostname no longer resolves');
select is((select count(*) from public_site.pages(tests.dcode(tests.id('B')), null)), 1::bigint, 'site off: B is unaffected');
select tests.clear_authentication();
update core.settings set value = 'true'::jsonb where key = 'public_site.enabled' and district_id = tests.id('A');

-- ===== staff RLS matrix: read (role x district) =================================================
select tests.authenticate_as('super');
select is((select count(*) from content.pages where district_id in (tests.id('A'), tests.id('B'))), 7::bigint, 'super: reads every page incl. drafts');
select tests.authenticate_as('state');
select is((select count(*) from content.pages where district_id in (tests.id('A'), tests.id('B'))), 7::bigint, 'state admin: reads pages in every district');
select tests.authenticate_as('da_a');
select is((select count(*) from content.pages where district_id = tests.id('A')), 5::bigint, 'DA A: reads every page of A incl. drafts');
select is((select count(*) from content.pages where district_id = tests.id('B')), 0::bigint, 'DA A: reads nothing of B');
select tests.authenticate_as('pd_a');
select is((select count(*) from content.pages where district_id = tests.id('A')), 5::bigint, 'PD A: reads A incl. drafts');
select tests.authenticate_as('dpm_a');
select is((select count(*) from content.pages where district_id = tests.id('A')), 5::bigint, 'DPM A: reads A');
select tests.authenticate_as('apm_a');
select is((select count(*) from content.pages), 1::bigint, 'APM A (M1): reads only content in M1');
select is((select id from content.pages), tests.id('PA_m1'), 'APM A: it is the M1 page');
select tests.authenticate_as('crp_a');
select is((select count(*) from content.pages), 0::bigint, 'CRP A (V1): no page in V1');
select tests.authenticate_as('ce_a');
select is((select count(*) from content.pages where district_id = tests.id('A')), 5::bigint, 'content editor A: reads A');
select tests.authenticate_as('da_b');
select is((select count(*) from content.pages where district_id = tests.id('A')), 0::bigint, 'DA B: reads nothing of A');
select is((select count(*) from content.pages where district_id = tests.id('B')), 2::bigint, 'DA B: reads B');
select tests.authenticate_as('partner_a');
select is((select count(*) from content.pages), 0::bigint, 'partner: reads no content');
select tests.authenticate_as('nobody');
select is((select count(*) from content.pages), 0::bigint, 'user without assignment: reads no content');
select tests.authenticate_as('ended_a');
select is((select count(*) from content.pages), 0::bigint, 'ended assignment: reads no content');
select tests.authenticate_as('dpm_a');
select is((select count(*) from analytics.published_figures where district_id = tests.id('A')), 3::bigint, 'DPM A: reads figures incl. withdrawn');
select tests.authenticate_as('partner_a');
select is((select count(*) from analytics.published_figures), 0::bigint, 'partner: reads no figures');

-- ===== staff RLS matrix: create ==================================================================
select tests.authenticate_as('ce_a');
select lives_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('A'), 'page', 'ce-new')$$, 'content editor A: creates a draft in A');
select is((select created_by from content.pages where slug = 'ce-new'), tests.uid('ce_a'), 'the creator comes from the session');
select throws_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('B'), 'page', 'ce-new-b')$$, '42501', null, 'content editor A: cannot create in B');
select throws_ok($$insert into content.pages (district_id, kind, slug, status) values (tests.id('A'), 'page', 'ce-pub', 'published')$$,
  '42501', null, 'content editor A: cannot insert a published item');
select tests.authenticate_as('pd_a');
select throws_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('A'), 'page', 'pd-new')$$, '42501', null, 'PD A: approves, does not create');
select tests.authenticate_as('apm_a');
select throws_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('A'), 'page', 'apm-district')$$, '42501', null, 'APM A: cannot create district-level content');
select lives_ok($$insert into content.pages (district_id, geo_unit_id, kind, slug) values (tests.id('A'), tests.id('M1'), 'page', 'apm-m1')$$, 'APM A: creates content in own mandal');
select throws_ok($$insert into content.pages (district_id, geo_unit_id, kind, slug) values (tests.id('A'), tests.id('M2'), 'page', 'apm-m2')$$, '42501', null, 'APM A: cannot create in another mandal');
select tests.authenticate_as('partner_a');
select throws_ok($$insert into content.pages (district_id, kind, slug) values (tests.id('A'), 'page', 'partner')$$, '42501', null, 'partner: cannot create content');
select tests.authenticate_as('da_a');
select throws_ok($$insert into content.pages (district_id, geo_unit_id, kind, slug) values (tests.id('A'), tests.id('VB1'), 'page', 'wrong-geo')$$,
  '23514', null, 'geography from another district is rejected');

-- ===== staff RLS matrix: update and the publication workflow =====================================
select tests.authenticate_as('dpm_a');
select lives_ok($$update content.pages set sort_order = 5 where id = tests.id('PA_draft')$$, 'DPM A: edits a draft');
select tests.authenticate_as('pd_a');
select throws_ok($$update content.pages set sort_order = 6 where id = tests.id('PA_draft')$$, '42501', null, 'PD A: cannot edit text (approve only)');
select lives_ok($$update content.pages set status = 'approved' where id = tests.id('PA_draft')$$, 'PD A: approves a draft');
select tests.authenticate_as('ce_a');
select is((select approved_by from content.pages where id = tests.id('PA_draft')), tests.uid('pd_a'), 'the approver comes from the session');
select is((select trust_level::text from content.pages where id = tests.id('PA_draft')), 'approved', 'approved -> trust level approved');
select throws_ok($$update content.pages set status = 'published' where id = tests.id('PA_draft')$$, '42501', null, 'content editor: cannot publish');
select throws_ok($$update content.pages set status = 'approved' where id = tests.id('PA_m1')$$, '42501', null, 'content editor: cannot approve');
select tests.authenticate_as('da_a');
select throws_ok($$update content.pages set status = 'published' where id = tests.id('PA_m1')$$, '42501', null, 'DA A: cannot publish an item that was not approved');
select lives_ok($$update content.pages set status = 'published' where id = tests.id('PA_draft')$$, 'DA A: publishes an approved page');
select is((select published_by from content.pages where id = tests.id('PA_draft')), tests.uid('da_a'), 'the publisher comes from the session');
select is((select trust_level::text from content.pages where id = tests.id('PA_draft')), 'published', 'published -> trust level published');
select tests.authenticate_anon();
select is((select title_en from public_site.page(tests.dcode(tests.id('A')), 'page', 'district-profile')), 'DRAFT district profile', 'anon: the page appears once published');
select tests.authenticate_as('dpm_a');
select throws_ok($$update content.pages set sort_order = 9 where id = tests.id('PA_draft')$$, '42501', null, 'DPM A: cannot change a published page');
select throws_ok($$update content.page_translations set title = 'x' where page_id = tests.id('PA_draft')$$, '42501', null, 'DPM A: cannot change the text of a published page');
select tests.authenticate_as('da_a');
select lives_ok($$update content.page_translations set title = 'District profile' where page_id = tests.id('PA_draft') and locale = 'en'$$, 'DA A: corrects the text of a published page');
select lives_ok($$update content.pages set status = 'withdrawn' where id = tests.id('PA_draft')$$, 'DA A: withdraws a page');
select tests.authenticate_anon();
select is((select count(*) from public_site.page(tests.dcode(tests.id('A')), 'page', 'district-profile')), 0::bigint, 'anon: a withdrawn page disappears');
select tests.authenticate_as('da_b');
with u as (update content.pages set sort_order = 1 where id = tests.id('PA_pub') returning 1)
select is(count(*)::int, 0, 'DA B: cannot touch A''s pages') from u;
select tests.authenticate_as('state');
select lives_ok($$update content.pages set status = 'approved' where id = tests.id('PB_draft')$$, 'State Admin: approves in B');
select lives_ok($$update content.pages set status = 'published' where id = tests.id('PB_draft')$$, 'State Admin: publishes in B');
select throws_ok($$update content.pages set sort_order = 3 where id = tests.id('PA_m1')$$, '42501', null, 'State Admin: no content.page.update (approve/publish only)');

-- Stamps cannot be forged by a client.
select tests.authenticate_as('dpm_a');
update content.pages set published_by = tests.uid('dpm_a'), published_at = now() - interval '1 year' where id = tests.id('PA_m1');
select is((select published_by from content.pages where id = tests.id('PA_m1')), null, 'publication stamps cannot be written by the client');

-- Translations follow their page.
select tests.authenticate_as('ce_a');
select lives_ok($$insert into content.page_translations (page_id, district_id, locale, title) values (tests.id('PA_m1'), tests.id('A'), 'te', 'మండల పేజీ')$$,
  'content editor A: adds a Telugu translation to a draft');
select throws_ok($$update content.page_translations set page_id = tests.id('PA_pub') where page_id = tests.id('PA_m1') and locale = 'te'$$,
  '42501', null, 'translation: the page cannot be changed');

-- Story consent and photo rights are required to publish.
select tests.clear_authentication();
with x as (insert into content.posts (district_id, kind, title_en, status) values (tests.id('A'), 'story', 'A story', 'approved') returning id)
select tests.remember('STORY', id) from x;
with x as (insert into content.media (district_id, kind, usage, storage_path, mime_type, status) values (tests.id('A'), 'image', 'gallery', 'd/a/x.jpg', 'image/jpeg', 'approved') returning id)
select tests.remember('PHOTO', id) from x;
select tests.authenticate_as('da_a');
select throws_ok($$update content.posts set status = 'published' where id = tests.id('STORY')$$, '23514', null, 'a story cannot be published without recorded consent');
select throws_ok($$update content.media set status = 'published' where id = tests.id('PHOTO')$$, '23514', null, 'a photo cannot be published without rights confirmed');

-- ===== published figures: immutable snapshots ====================================================
select tests.authenticate_as('pd_a');
select throws_ok($$insert into analytics.published_figures (district_id, indicator_code, value, as_of, source_note_en) values (tests.id('A'), 'cbo.member_count', 1, current_date, 'x')$$,
  '42501', null, 'PD A: cannot publish figures');
select tests.authenticate_as('da_a');
select lives_ok($$insert into analytics.published_figures (district_id, indicator_code, value, as_of, source_note_en) values (tests.id('A'), 'cbo.member_count', 1000, current_date, 'DRDA register')$$,
  'DA A: publishes a figure');
select is((select published_by from analytics.published_figures where indicator_code = 'cbo.member_count'), tests.uid('da_a'), 'figure: the publisher comes from the session');
select throws_ok($$update analytics.published_figures set value = 2000 where indicator_code = 'cbo.member_count'$$, '42501', null, 'figure: the value is immutable');
select throws_ok($$update analytics.published_figures set status = 'withdrawn' where indicator_code = 'cbo.member_count'$$, '22023', null, 'figure: a withdrawal needs a reason');
select lives_ok($$update analytics.published_figures set status = 'withdrawn', withdrawn_reason = 'typo' where indicator_code = 'cbo.member_count'$$, 'figure: withdrawn with a reason');
select throws_ok($$update analytics.published_figures set status = 'published' where indicator_code = 'cbo.member_count'$$, '42501', null, 'figure: a withdrawn figure stays withdrawn');
select throws_ok($$insert into analytics.published_figures (district_id, indicator_code, value, as_of, source_note_en) values (tests.id('B'), 'cbo.member_count', 1, current_date, 'x')$$,
  '42501', null, 'DA A: cannot publish figures for B');

-- ===== audit =====================================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where entity_type = 'content.pages' and entity_id = tests.id('PA_draft')::text and action = 'update'),
  'content changes are written to the audit log');
select ok(exists (select 1 from audit.events where entity_type = 'analytics.published_figures' and action = 'insert'),
  'published figures are audited');

select * from finish();
rollback;
