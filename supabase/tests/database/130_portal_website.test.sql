-- Website Manager slice 1 (DATABASE_DESIGN §10.2): the portal.website_* staff functions. Role x own/other district x
-- action matrix; the workflow (draft -> in_review -> approved -> published -> withdrawn) through the functions and the
-- guard v2; APM limited to their mandal; published figures; site details; history from the audit log; and the proof
-- that what is published through the portal is what anon reads through public_site.* (and nothing else).
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

-- Short wrappers (security invoker: they run as the role under test).
create or replace function tests.save_office(p_district uuid, p_id uuid, p_kind text, p_unit uuid, p_name text, p_submit boolean,
                                             p_row_version integer default null)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.website_save_office(tests.dcode(p_district), p_id, p_row_version, p_kind, p_unit, p_name, null,
    'Office address', null, '08922 000000', 'Office@Example.invalid', '10:00-17:00', null, null, null, 10, p_submit)
$$;
create or replace function tests.save_post(p_district uuid, p_id uuid, p_kind text, p_unit uuid, p_title text, p_submit boolean,
                                           p_consent date default null)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.website_save_post(tests.dcode(p_district), p_id, null, p_kind, p_unit, p_title, null, 'Summary', null,
    'Body paragraph one.' || chr(10) || chr(10) || 'Paragraph two.', null, current_date, current_date + 7,
    now(), now() + interval '2 hours', 'Place', null, 'REF-1', p_consent, p_submit)
$$;
create or replace function tests.save_page(p_district uuid, p_id uuid, p_slug text, p_title_en text, p_title_te text, p_submit boolean)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.website_save_page(tests.dcode(p_district), p_id, null, 'page', p_slug, null, 10,
    p_title_en, 'Lead', 'Para one.' || chr(10) || chr(10) || 'Para two.', p_title_te, null, null, p_submit)
$$;
create or replace function tests.save_person(p_district uuid, p_id uuid, p_designation text, p_submit boolean)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.website_save_person(tests.dcode(p_district), p_id, null, 'leader', p_designation, null, null, null,
    null, null, null, 10, p_submit)
$$;
create or replace function tests.move(p_district uuid, p_type text, p_id uuid, p_action text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.website_transition(tests.dcode(p_district), p_type, p_id, p_action, p_note) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure ================================================================================
select has_function('portal', 'website_overview', array['text'], 'website_overview exists');
select has_function('portal', 'website_transition', array['text', 'text', 'uuid', 'text', 'text'], 'website_transition exists');
select has_function('portal', 'website_queue', array['text'], 'website_queue exists');
select has_function('portal', 'website_history', array['text', 'text', 'uuid'], 'website_history exists');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and p.proname like 'website\_%'),
  17::bigint, 'seventeen portal.website_* functions');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and p.proname like 'website\_%' and p.prosecdef),
  0::bigint, 'every portal.website_* function is SECURITY INVOKER (RLS decides every row)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('portal', 'content') and (p.proname like 'website\_%' or p.proname in ('workflow_history', 'put_translation', 'clean', 'status_after_edit'))
      and not coalesce(p.proconfig, '{}') @> array['search_path=""']),
  0::bigint, 'every new function pins search_path');
select ok((select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'content' and p.proname = 'workflow_history'),
  'content.workflow_history is the one security-definer helper (reads audit.events)');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and p.proname like 'website\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.website_* function');
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'portal' and p.proname like 'website\_%' and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every portal.website_* function (RLS decides)');
select ok(not has_function_privilege('anon', 'content.workflow_history(uuid, text, uuid)', 'execute'), 'anon cannot read workflow history');
select is((select count(*) from information_schema.tables where table_schema in ('content', 'analytics') and table_name <> 'products'), 8::bigint,
  'no new table: the slice uses the §10.1 tables');

-- ===== overview and what each role may do district-wide ==========================================
select tests.authenticate_as('dpm_a');
select isnt(portal.website_overview(tests.dcode(tests.id('A'))), null, 'DPM A: overview of A');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,update}', 'true', 'DPM A: may edit');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,approve}', 'false', 'DPM A: may not approve');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,publish}', 'false', 'DPM A: may not publish');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{site,enabled}', 'true', 'overview: A''s public site is switched on');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{site,helpline}', '1902', 'overview: helpline from core.settings');
select is(portal.website_overview(tests.dcode(tests.id('B'))), null, 'DPM A: no overview of B');
select tests.authenticate_as('pd_a');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,approve}', 'true', 'PD A: may approve');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,publish}', 'false', 'PD A: may not publish');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,create_district}', 'false', 'PD A: does not create content');
select tests.authenticate_as('da_a');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,publish}', 'true', 'DA A: may publish');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,approve}', 'false', 'DA A: may not approve');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,site_name}', 'true', 'DA A: may set the Telugu district name');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,site_settings}', 'false', 'DA A: may not change site settings (Super Admin only)');
select tests.authenticate_as('apm_a');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,create_district}', 'false', 'APM A: no district-level content (own mandal only)');
select tests.authenticate_as('super');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{can,site_settings}', 'true', 'Super Admin: may change site settings');
select tests.authenticate_as('partner_a');
select is(portal.website_overview(tests.dcode(tests.id('A'))), null, 'partner: no overview');

-- ===== DPM creates, sends for review; PD approves; DA publishes; anon sees it; DA withdraws ======
select tests.authenticate_as('dpm_a');
select tests.remember('OFF', tests.save_office(tests.id('A'), null, 'drda', null, 'DRDA office', false));
select is((select status from portal.website_offices(tests.dcode(tests.id('A')), tests.id('OFF'))), 'draft', 'DPM A: a new office is a draft');
select is((select email from portal.website_offices(tests.dcode(tests.id('A')), tests.id('OFF'))), 'office@example.invalid', 'office email is stored in lower case');
select is(tests.move(tests.id('A'), 'office', tests.id('OFF'), 'submit'), 'in_review', 'DPM A: sends the office for review');
select tests.remember('POST', tests.save_post(tests.id('A'), null, 'news', null, 'District news', true));
select is((select status from portal.website_posts(tests.dcode(tests.id('A')), tests.id('POST'))), 'in_review', 'DPM A: a post can be sent for review on save');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'approve')$$, '42501', null, 'DPM A: cannot approve');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'publish')$$, '42501', null, 'DPM A: cannot publish');

select tests.authenticate_as('pd_a');
select throws_ok($$select tests.save_office(tests.id('A'), null, 'drda', null, 'PD office', false)$$, '42501', null, 'PD A: cannot create content');
select is((select count(*) from portal.website_queue(tests.dcode(tests.id('A'))) where status = 'in_review'), 2::bigint, 'PD A: two items wait for review');
select is((select created_by_name from portal.website_queue(tests.dcode(tests.id('A'))) where id = tests.id('OFF')), 'dpm_a', 'queue: who created it');
select is(tests.move(tests.id('A'), 'office', tests.id('OFF'), 'approve'), 'approved', 'PD A: approves the office');
select is((select approved_by_name from portal.website_queue(tests.dcode(tests.id('A'))) where id = tests.id('OFF')), 'pd_a', 'queue: who approved it');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'publish')$$, '42501', null, 'PD A: cannot publish');
select throws_ok($$select tests.move(tests.id('A'), 'post', tests.id('POST'), 'send_back')$$, '22023', null, 'send back needs a note');
select is(tests.move(tests.id('A'), 'post', tests.id('POST'), 'send_back', 'Add the date of the event'), 'draft', 'PD A: sends the post back with a note');

select tests.authenticate_as('da_a');
select throws_ok($$select tests.move(tests.id('A'), 'post', tests.id('POST'), 'publish')$$, '22023', null, 'DA A: a draft cannot be published (status)');
select throws_ok($$update content.posts set status = 'published' where id = tests.id('POST')$$, '42501', null, 'guard: only an approved row can be published (direct update)');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'approve')$$, '42501', null, 'DA A: cannot approve');
select tests.authenticate_anon();
select is((select count(*) from public_site.offices(tests.dcode(tests.id('A')))), 0::bigint, 'anon: the approved but unpublished office is not on the site');
select tests.authenticate_as('da_a');
select is(tests.move(tests.id('A'), 'office', tests.id('OFF'), 'publish'), 'published', 'DA A: publishes the approved office');
select tests.authenticate_anon();
select is((select name_en from public_site.offices(tests.dcode(tests.id('A')))), 'DRDA office', 'anon: the published office appears on the public site');
select is((select count(*) from public_site.posts(tests.dcode(tests.id('A')), null)), 0::bigint, 'anon: the draft post does not');

select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.save_office(tests.id('A'), tests.id('OFF'), 'drda', null, 'Renamed by DPM', false)$$, '42501', null,
  'DPM A: cannot change a published office');
select tests.authenticate_as('da_a');
select is((select saved_status from portal.website_save_office(tests.dcode(tests.id('A')), tests.id('OFF'), null, 'drda', null, 'DRDA office, corrected', null,
  null, null, null, null, null, null, null, null, 10, true)), 'published', 'DA A: corrects a published office in place (stays published)');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'withdraw')$$, '22023', null, 'withdrawing needs a reason');
select is(tests.move(tests.id('A'), 'office', tests.id('OFF'), 'withdraw', 'Office moved'), 'withdrawn', 'DA A: withdraws with a reason');
select tests.authenticate_anon();
select is((select count(*) from public_site.offices(tests.dcode(tests.id('A')))), 0::bigint, 'anon: the withdrawn office disappears');

-- ===== history: who did what and when ============================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.website_history(tests.dcode(tests.id('A')), 'office', tests.id('OFF')) where event = 'status'), 4::bigint,
  'history: four status changes (review, approve, publish, withdraw)');
select is((select note from portal.website_history(tests.dcode(tests.id('A')), 'office', tests.id('OFF')) where to_status = 'withdrawn'), 'Office moved',
  'history: the withdrawal reason');
select is((select actor_name from portal.website_history(tests.dcode(tests.id('A')), 'office', tests.id('OFF')) where to_status = 'approved'), 'pd_a',
  'history: the approver');
select is((select actor_name from portal.website_history(tests.dcode(tests.id('A')), 'office', tests.id('OFF')) where event = 'created'), 'dpm_a',
  'history: the creator (PD may read staff profiles)');
select is((select note from portal.website_history(tests.dcode(tests.id('A')), 'post', tests.id('POST')) where from_status = 'in_review' and to_status = 'draft'),
  'Add the date of the event', 'history: the send-back note');
select tests.authenticate_as('ce_a');
select is((select actor_name from portal.website_history(tests.dcode(tests.id('A')), 'office', tests.id('OFF')) where to_status = 'approved'), null,
  'history: a content editor (no iam.user.read) sees the event but not the name');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.website_history(tests.dcode(tests.id('A')), null, null)), 0::bigint, 'history: DA B sees nothing of A');

-- ===== guard v2: approved items cannot change; edits send them back ==============================
select tests.authenticate_as('dpm_a');
select is(tests.move(tests.id('A'), 'post', tests.id('POST'), 'submit'), 'in_review', 'DPM A: resubmits the post');
select tests.authenticate_as('pd_a');
select is(tests.move(tests.id('A'), 'post', tests.id('POST'), 'approve'), 'approved', 'PD A: approves the post');
select tests.authenticate_as('dpm_a');
select throws_ok($$update content.posts set title_en = 'Changed after approval' where id = tests.id('POST')$$, '42501', null,
  'guard v2: an approved row cannot be edited while it stays approved');
select is((select saved_status from portal.website_save_post(tests.dcode(tests.id('A')), tests.id('POST'), null, 'news', null, 'District news, edited', null,
  null, null, null, null, current_date, null, null, null, null, null, null, null, false)), 'draft', 'an edit of an approved post returns it to draft');
select is((select approved_at from portal.website_posts(tests.dcode(tests.id('A')), tests.id('POST'))), null, 'guard v2: the approval stamp is cleared');
select throws_ok($$select saved_id from portal.website_save_post(tests.dcode(tests.id('A')), tests.id('POST'), 1, 'news', null, 'Stale', null,
  null, null, null, null, null, null, null, null, null, null, null, null, false)$$, '40001', null, 'a stale row_version is refused (someone else saved first)');
update content.posts set approved_by = tests.uid('dpm_a'), approved_at = now() where id = tests.id('POST');
select is((select approved_at from portal.website_posts(tests.dcode(tests.id('A')), tests.id('POST'))), null, 'approval stamps cannot be written by the client');

-- ===== pages: both translations in one call ======================================================
select tests.authenticate_as('ce_a');
select throws_ok($$select tests.save_page(tests.id('A'), null, 'drda-profile', null, null, false)$$, '22023', null, 'a page needs a title');
select throws_ok($$select tests.save_page(tests.id('A'), null, 'Not A Slug', 'x', null, false)$$, '22023', null, 'the page address is validated');
select tests.remember('PAGE', tests.save_page(tests.id('A'), null, 'drda-profile', 'About the DRDA', 'డీఆర్‌డీఏ గురించి', true));
select is((select title_te from portal.website_pages(tests.dcode(tests.id('A')), tests.id('PAGE'))), 'డీఆర్‌డీఏ గురించి', 'page: Telugu title saved');
select is((select count(*) from content.page_translations where page_id = tests.id('PAGE')), 2::bigint, 'page: one translation per language');
select tests.authenticate_as('pd_a');
select is(tests.move(tests.id('A'), 'page', tests.id('PAGE'), 'approve'), 'approved', 'PD A: approves the page');
select tests.authenticate_as('ce_a');
select throws_ok($$update content.page_translations set title = 'Changed' where page_id = tests.id('PAGE') and locale = 'en'$$, '42501', null,
  'guard v2: the text of an approved page cannot change');
select tests.authenticate_as('da_a');
select is(tests.move(tests.id('A'), 'page', tests.id('PAGE'), 'publish'), 'published', 'DA A: publishes the page');
select tests.authenticate_anon();
select is((select title_en from public_site.page(tests.dcode(tests.id('A')), 'page', 'drda-profile')), 'About the DRDA', 'anon: the published page with its English text');
select is((select title_te from public_site.page(tests.dcode(tests.id('A')), 'page', 'drda-profile')), 'డీఆర్‌డీఏ గురించి', 'anon: and its Telugu text');
select tests.authenticate_as('da_a');
select is(tests.save_page(tests.id('A'), tests.id('PAGE'), 'drda-profile', 'About the DRDA office', 'డీఆర్‌డీఏ గురించి', false), tests.id('PAGE'),
  'DA A: corrects the published page text');
select tests.authenticate_anon();
select is((select title_en from public_site.page(tests.dcode(tests.id('A')), 'page', 'drda-profile')), 'About the DRDA office', 'anon: the correction is live');

-- ===== people and stories ========================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('PERSON', tests.save_person(tests.id('A'), null, 'Project Director, DRDA', true));
select tests.authenticate_as('pd_a');
select is(tests.move(tests.id('A'), 'person', tests.id('PERSON'), 'approve'), 'approved', 'PD A: approves a who''s-who entry');
select tests.authenticate_as('da_a');
select is(tests.move(tests.id('A'), 'person', tests.id('PERSON'), 'publish'), 'published', 'DA A: publishes it');
select tests.authenticate_anon();
select is((select designation_en from public_site.people(tests.dcode(tests.id('A')))), 'Project Director, DRDA', 'anon: the entry, by designation');

select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.save_post(tests.id('A'), null, 'story', null, 'A story', true)$$, '22023', null, 'a story cannot be sent for review without recorded consent');
select throws_ok($$select tests.save_post(tests.id('A'), null, 'story', null, 'A story', false, (now() at time zone 'Asia/Kolkata')::date + 1)$$, '22023', null, 'the consent date cannot be in the future (tomorrow in IST, as the function counts days)');
select tests.remember('STORY', tests.save_post(tests.id('A'), null, 'story', null, 'A story', false));
select throws_ok($$select tests.move(tests.id('A'), 'post', tests.id('STORY'), 'submit')$$, '22023', null, 'submit: a story needs its consent first');
select is(tests.save_post(tests.id('A'), tests.id('STORY'), 'story', null, 'A story', true, current_date), tests.id('STORY'), 'with the consent date it goes for review');
select isnt((select consent_recorded_at from portal.website_posts(tests.dcode(tests.id('A')), tests.id('STORY'))), null, 'consent recorded');
select is((select event_starts_at from portal.website_posts(tests.dcode(tests.id('A')), tests.id('STORY'))), null, 'event fields are kept only for events');

-- ===== APM: own mandal only ======================================================================
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.save_office(tests.id('A'), null, 'drda', null, 'APM DRDA office', true)$$, '42501', null, 'APM A: cannot create a district-level office');
select throws_ok($$select tests.save_office(tests.id('A'), null, 'mandal', tests.id('M2'), 'Office of another mandal', true)$$, '22023', null,
  'APM A: cannot create an office for a mandal outside their scope');
select tests.remember('OFF_M1', tests.save_office(tests.id('A'), null, 'mandal', tests.id('M1'), 'Mandal office', true));
select is((select status from portal.website_offices(tests.dcode(tests.id('A')), tests.id('OFF_M1'))), 'in_review', 'APM A: creates their mandal office and sends it for review');
select is((select count(*) from portal.website_offices(tests.dcode(tests.id('A')), null)), 1::bigint, 'APM A: lists only the offices of their mandal');
select is((select count(*) from portal.website_posts(tests.dcode(tests.id('A')), null)), 0::bigint, 'APM A: sees no district-level post');
select is((select count(*) from portal.website_queue(tests.dcode(tests.id('A')))), 1::bigint, 'APM A: the queue shows only their mandal');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF_M1'), 'send_back', 'x')$$, '42501', null, 'APM A: cannot send back');
select throws_ok($$select tests.save_office(tests.id('A'), tests.id('OFF_M1'), 'mandal', tests.id('M1'), 'Edited by APM', true)$$, '42501', null,
  'APM A: no content.page.update, so cannot edit after creating');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF'), 'submit')$$, 'P0002', null, 'APM A: a district-level item is not visible');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.save_post(tests.id('A'), null, 'news', tests.id('M1'), 'CRP news for the mandal', true)$$, '42501', null,
  'CRP A (village scope): cannot post at mandal level');

-- ===== other district: invisible, and every write refused ========================================
select tests.authenticate_as('da_b');
select is((select count(*) from portal.website_offices(tests.dcode(tests.id('A')), null)), 0::bigint, 'DA B: sees none of A''s offices');
select is((select count(*) from portal.website_pages(tests.dcode(tests.id('A')), null)), 0::bigint, 'DA B: sees none of A''s pages');
select is((select count(*) from portal.website_queue(tests.dcode(tests.id('A')))), 0::bigint, 'DA B: A''s queue is empty');
select throws_ok($$select tests.move(tests.id('A'), 'page', tests.id('PAGE'), 'withdraw', 'x')$$, '42501', null, 'DA B: cannot withdraw A''s page');
select throws_ok($$select tests.move(tests.id('B'), 'page', tests.id('PAGE'), 'withdraw', 'x')$$, 'P0002', null, 'DA B: A''s page is not found through B either');
select tests.authenticate_as('pd_b');
select throws_ok($$select tests.move(tests.id('A'), 'office', tests.id('OFF_M1'), 'approve')$$, '42501', null, 'PD B: cannot approve in A');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.save_office(tests.id('B'), null, 'drda', null, 'Office in B', false)$$, '42501', null, 'DPM A: cannot create in B');
select tests.authenticate_as('partner_a');
select throws_ok($$select tests.save_office(tests.id('A'), null, 'drda', null, 'Partner office', false)$$, '42501', null, 'partner: cannot create content');
select is((select count(*) from portal.website_offices(tests.dcode(tests.id('A')), null)), 0::bigint, 'partner: sees no content');

-- ===== published figures =========================================================================
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 100, 'count', current_date, null, 'DRDA register', null)$$,
  '42501', null, 'PD A: cannot publish figures');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 10.5, 'count', current_date, null, 'x', null)$$,
  '22023', null, 'a count is a whole number');
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 101, 'percent', current_date, null, 'x', null)$$,
  '22023', null, 'a percentage is at most 100');
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 1, 'count', current_date + 2, null, 'x', null)$$,
  '22023', null, 'the as-of date cannot be in the future');
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 1, 'count', current_date, null, '  ', null)$$,
  '22023', null, 'every figure needs a source');
select tests.remember('FIG', portal.website_publish_figure(tests.dcode(tests.id('A')), 'cbo.shg_count', 1234, 'count', current_date - 1, '2026-27 Q2',
  'DRDA SHG register', null));
select throws_ok($$select portal.website_publish_figure(tests.dcode(tests.id('B')), 'cbo.shg_count', 1, 'count', current_date, null, 'x', null)$$,
  '42501', null, 'DA A: cannot publish figures for B');
select tests.authenticate_anon();
select is((select value from public_site.figures(tests.dcode(tests.id('A'))) where indicator_code = 'cbo.shg_count'), 1234::numeric, 'anon: the published figure');
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.website_figures(tests.dcode(tests.id('A')))), 1::bigint, 'DPM A: reads the figure');
select throws_ok($$select portal.website_withdraw_figure(tests.dcode(tests.id('A')), tests.id('FIG'), 'wrong')$$, '42501', null, 'DPM A: cannot withdraw figures');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.website_figures(tests.dcode(tests.id('A')))), 0::bigint, 'CRP A: no figure read permission, no rows');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.website_withdraw_figure(tests.dcode(tests.id('A')), tests.id('FIG'), ' ')$$, '22023', null, 'withdrawing a figure needs a reason');
select ok(portal.website_withdraw_figure(tests.dcode(tests.id('A')), tests.id('FIG'), 'Typing error'), 'DA A: withdraws the figure with a reason');
select throws_ok($$select portal.website_withdraw_figure(tests.dcode(tests.id('A')), tests.id('FIG'), 'again')$$, '22023', null, 'a withdrawn figure stays withdrawn');
select is((select withdrawn_reason from portal.website_figures(tests.dcode(tests.id('A'))) where id = tests.id('FIG')), 'Typing error', 'the reason is kept');
select tests.authenticate_anon();
select is((select count(*) from public_site.figures(tests.dcode(tests.id('A')))), 0::bigint, 'anon: the withdrawn figure is gone');

-- ===== site details ==============================================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.website_save_site_name(tests.dcode(tests.id('A')), 'పరీక్ష జిల్లా')$$, '42501', null, 'DPM A: cannot change the district name');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.website_save_site_name(tests.dcode(tests.id('A')), 'Latin letters only')$$, '22023', null, 'the Telugu name must be in Telugu script');
select ok(portal.website_save_site_name(tests.dcode(tests.id('A')), 'పరీక్ష జిల్లా'), 'DA A: sets the Telugu district name');
select throws_ok($$select portal.website_save_site_name(tests.dcode(tests.id('B')), 'పరీక్ష జిల్లా')$$, '42501', null, 'DA A: cannot rename B');
select throws_ok($$select portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.helpline', '1800 000 000')$$, '42501', null,
  'DA A: site settings are Super Admin only (until delegated)');
select tests.authenticate_anon();
select is(public_site.site(tests.dcode(tests.id('A'))) ->> 'name_te', 'పరీక్ష జిల్లా', 'anon: the Telugu name is on the public site');
select tests.authenticate_as('super');
select throws_ok($$select portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.enabled', 'true')$$, '22023', null, 'only the two site keys can be set here');
select throws_ok($$select portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.grievance_url', 'http://example.invalid')$$, '22023', null,
  'the grievance link must be https');
select throws_ok($$select portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.helpline', 'call us')$$, '22023', null, 'the helpline is a number');
select ok(portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.helpline', '1800 000 000'), 'Super Admin: sets A''s helpline');
select ok(portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.grievance_url', 'https://example.invalid/pgrs'), 'Super Admin: sets A''s grievance link');
select is(portal.website_overview(tests.dcode(tests.id('A'))) #>> '{site,helpline_overridden}', 'true', 'overview: the helpline is a district override');
select tests.authenticate_anon();
select is(public_site.site(tests.dcode(tests.id('A'))) ->> 'helpline', '1800 000 000', 'anon: the new helpline');
select is(public_site.site(tests.dcode(tests.id('B'))) ->> 'helpline', '1902', 'anon: B keeps the platform default');
select tests.authenticate_as('super');
select ok(portal.website_save_setting(tests.dcode(tests.id('A')), 'public_site.helpline', ''), 'Super Admin: clears the override');
select tests.authenticate_anon();
select is(public_site.site(tests.dcode(tests.id('A'))) ->> 'helpline', '1902', 'anon: back to the platform default');

-- ===== overview counts follow RLS ================================================================
select tests.authenticate_as('dpm_a');
select is((select sum((c ->> 'n')::int) from jsonb_array_elements(portal.website_overview(tests.dcode(tests.id('A'))) -> 'counts') c), 6::bigint,
  'DPM A: counts every item of A (office, mandal office, post, story, page, person)');
select tests.authenticate_as('apm_a');
select is((select sum((c ->> 'n')::int) from jsonb_array_elements(portal.website_overview(tests.dcode(tests.id('A'))) -> 'counts') c), 1::bigint,
  'APM A: counts only their mandal''s item');

-- ===== audit =====================================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where action = 'content_sent_back' and entity_id = tests.id('POST')::text), 'send-back notes are in the audit log');
select ok(exists (select 1 from audit.events where action = 'content_withdrawn' and entity_id = tests.id('OFF')::text), 'withdrawal reasons are in the audit log');
select ok(exists (select 1 from audit.events where entity_type = 'core.districts' and after ? 'name_te'), 'the Telugu name change is audited');

select * from finish();
rollback;
