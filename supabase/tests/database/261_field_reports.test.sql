-- Field reports (DATABASE_DESIGN §8.2; MOBILE_ARCHITECTURE §3, §6.1) as a role x district x action matrix through the
-- portal.field_* functions: drafts and sending (answers checked by the database), offline idempotency (client_uuid), who
-- sees which report (author; supervisors by geography; another district never), review by holders of field.report.verify
-- and never by the author, a return needs a reason, the correction is a new version linked to the original, acceptance is
-- final and verified, the append-only history, the task hook (work.complete_from_report, only when it exists) and the IFC
-- consolidation (pull in accepted CRP reports of the period; figures summed, nothing typed twice).
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('crp2_a'); select tests.assign('crp2_a', 'crp', tests.id('A'), tests.id('V2'));
select tests.create_user('ifc_a');  select tests.assign('ifc_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('crp_b');  select tests.assign('crp_b', 'crp', tests.id('B'), tests.id('VB1'));

create or replace function tests.fr_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fr_version(p_key text)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.form_versions v where v.form_key = p_key and v.status = 'published' order by v.version desc limit 1 $$;
create or replace function tests.fr_report(p_id uuid)
returns field.reports language sql stable security definer set search_path = ''
as $$ select * from field.reports where id = p_id $$;
create or replace function tests.fr_sub(p_id uuid)
returns data.form_submissions language sql stable security definer set search_path = ''
as $$ select * from data.form_submissions where id = p_id $$;
create or replace function tests.fr_month()
returns date language sql stable set search_path = ''
as $$ select date_trunc('month', (now() at time zone 'Asia/Kolkata'))::date $$;
create or replace function tests.fr_events(p_id uuid)
returns text language sql stable security definer set search_path = ''
as $$ select string_agg(kind || ':' || version, ',' order by occurred_at, created_at) from field.report_events where report_id = p_id $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.fr_save(p_district uuid, p_id uuid, p_form text, p_geo uuid, p_answers jsonb, p_submit boolean,
                                         p_client uuid default null, p_task uuid default null, p_subject_type text default null,
                                         p_subject uuid default null, p_start date default null, p_end date default null)
returns uuid language sql volatile set search_path = ''
as $$ select report_id from portal.field_save_report(tests.fr_dcode(p_district), p_id, null, tests.fr_version(p_form), p_geo, p_subject_type,
        p_subject, coalesce(p_start, tests.fr_month()), coalesce(p_end, (tests.fr_month() + interval '1 month - 1 day')::date), p_answers,
        p_submit, p_task, null, null, p_client) $$;
create or replace function tests.fr_dup(p_district uuid, p_form text, p_geo uuid, p_answers jsonb, p_client uuid)
returns boolean language sql volatile set search_path = ''
as $$ select duplicate from portal.field_save_report(tests.fr_dcode(p_district), null, null, tests.fr_version(p_form), p_geo, null, null,
        tests.fr_month(), (tests.fr_month() + interval '1 month - 1 day')::date, p_answers, true, null, null, null, p_client) $$;
create or replace function tests.fr_review(p_district uuid, p_id uuid, p_decision text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.field_review_report(tests.fr_dcode(p_district), p_id, p_decision, p_note) $$;
create or replace function tests.fr_seen(p_district uuid, p_id uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.field_reports(tests.fr_dcode(p_district), p_id, 'all') $$;
create or replace function tests.fr_queue(p_district uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.field_reports(tests.fr_dcode(p_district), null, 'review') $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table fr (k text primary key, v jsonb);
insert into fr values
  ('ok', '{"meeting_held": true, "groups_met": 2, "members_present": 23, "savings_collected": 1500, "topics": ["savings_credit"], "overall": "good", "follow_up_needed": false}'),
  ('ok2', '{"meeting_held": true, "groups_met": 3, "members_present": 30, "savings_collected": 2000.5, "topics": ["livelihoods"], "overall": "needs_attention", "follow_up_needed": false}'),
  ('partial', '{"meeting_held": true, "groups_met": 2}'),
  ('ifc', '{"highlights": "Two new groups started saving", "lsc_working": true}');
grant select on fr to authenticated;

-- ===== drafts and sending ==========================================================================
select tests.authenticate_as('crp_a');
select tests.remember('R1', tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'partial'), false));
select is((tests.fr_report(tests.id('R1'))).status, 'draft', 'CRP A: a draft with partial answers');
select is((tests.fr_report(tests.id('R1'))).reporter_id, tests.uid('crp_a'), 'the reporter is the signed-in user');
select is((tests.fr_report(tests.id('R1'))).kind, 'field_report', 'kind from the form''s purpose');
select throws_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'partial'), true)$$,
  '22023', 'forms: answer follow_up_needed: required', 'sending with missing required answers is refused by the database');
select throws_ok($$select tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), '{"members_present": "many"}', false)$$,
  '22023', null, 'even a draft has typed answers');
select throws_ok($$select tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V2'), '{}', false)$$, '42501', null,
  'CRP A: not for a village outside their scope');
select lives_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), true,
  null, '00000000-0000-4000-8000-0000000001a1')$$, 'CRP A: completes and sends it (with a task id)');
select is((tests.fr_report(tests.id('R1'))).status, 'submitted', 'sent');
select isnt((tests.fr_report(tests.id('R1'))).submitted_at, null, 'submitted_at stamped');
select is((tests.fr_sub((tests.fr_report(tests.id('R1'))).form_submission_id)).state, 'final', 'its answers are final');
select is(tests.fr_events(tests.id('R1')), 'created:1,submitted:1', 'history: created, submitted');
select throws_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), true)$$,
  '22023', 'field: a report waiting for review or accepted is not changed', 'a sent report waits for review');

-- Offline idempotency: the same client_uuid twice is one report.
select tests.remember('R2', tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok2'), true,
  '00000000-0000-4000-8000-000000000261'));
select is(tests.fr_dup(tests.id('A'), 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok2'), '00000000-0000-4000-8000-000000000261'),
  true, 'a retry with the same client_uuid is "already received"');
select is((select count(*) from field.reports where client_uuid = '00000000-0000-4000-8000-000000000261'), 1::bigint, 'and no duplicate exists');
select tests.authenticate_as('crp2_a');
select throws_ok($$select tests.fr_dup(tests.id('A'), 'field.visit_note_sample', tests.id('V2'), (select v from fr where k = 'ok'), '00000000-0000-4000-8000-000000000261')$$,
  '23505', null, 'another user cannot reuse someone else''s client_uuid');

-- ===== who sees which report ======================================================================
select tests.authenticate_as('crp_a');   select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'CRP A: sees their own report');
select tests.authenticate_as('crp2_a');  select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 0::bigint, 'CRP A2 (other village): does not');
select tests.authenticate_as('apm_a');   select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'APM A (mandal): sees it');
select tests.authenticate_as('ifc_a');   select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'IFC Anchor A (mandal): reads CRP reports');
select tests.authenticate_as('dpm_a');   select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'DPM A (district): sees it');
select tests.authenticate_as('pd_a');    select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'PD A: sees it');
select tests.authenticate_as('da_a');    select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'District Admin A: sees it');
select tests.authenticate_as('state');   select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 1::bigint, 'State Admin: sees it');
select tests.authenticate_as('ce_a');    select is((select count(*) from field.reports), 0::bigint, 'website editor: no field reports');
select tests.authenticate_as('partner_a'); select is((select count(*) from field.reports), 0::bigint, 'partner: no field reports');
select tests.authenticate_as('pd_b');    select is((select count(*) from field.reports where district_id = tests.id('A')), 0::bigint, 'PD B: nothing of district A');
select is(tests.fr_seen(tests.id('A'), tests.id('R1')), 0::bigint, 'PD B: not through the portal function either');
select tests.authenticate_as('ended_a'); select is((select count(*) from field.reports), 0::bigint, 'an ended assignment sees nothing');
select tests.authenticate_as('nobody');  select is((select count(*) from field.reports), 0::bigint, 'no assignment, no reports');
select tests.authenticate_as('crp_b');
select throws_ok($$select tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), '{}', false)$$, '42501', null,
  'CRP B: cannot report in district A');

-- ===== review ===================================================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fr_review(tests.id('A'), tests.id('R1'), 'accept')$$, '42501', null, 'CRP A: cannot review (no field.report.verify)');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.fr_review(tests.id('A'), tests.id('R1'), 'accept')$$, '42501', null, 'District Admin A: reads but cannot review');
select is(tests.fr_queue(tests.id('A')), 0::bigint, 'District Admin A: no review queue');
select tests.authenticate_as('apm_a');
select is(tests.fr_queue(tests.id('A')), 2::bigint, 'APM A: both sent reports are in the review queue');
select throws_ok($$select tests.fr_review(tests.id('A'), tests.id('R1'), 'return')$$, '22023', 'field: say why the report is returned',
  'a return needs a reason');
select is(tests.fr_review(tests.id('A'), tests.id('R1'), 'return', 'Please add the follow-up date'), 'returned', 'APM A: returns with a reason');
select is((tests.fr_report(tests.id('R1'))).reviewed_by, tests.uid('apm_a'), 'reviewer from the session');
select is((tests.fr_report(tests.id('R1'))).review_note, 'Please add the follow-up date', 'the reason is kept for the reporter');
select throws_ok($$select tests.fr_review(tests.id('A'), tests.id('R1'), 'accept')$$, '22023', 'field: only a sent report is accepted or returned',
  'a returned report is not decided again');

-- Never your own: the Super Admin holds every code, still cannot review their own report.
select tests.authenticate_as('super');
select tests.remember('R_SUPER', tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), true));
select throws_ok($$select tests.fr_review(tests.id('A'), tests.id('R_SUPER'), 'accept')$$, '42501', 'field: you cannot review your own report',
  'nobody reviews their own report');

-- ===== correction: a new version linked to the original ============================================
select tests.authenticate_as('crp_a');
select is((select last_return_note from (select portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('R1')) ->> 'last_return_note' as last_return_note) x),
  'Please add the follow-up date', 'the reporter sees "You asked"');
select lives_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'),
  (select v from fr where k = 'ok') || '{"follow_up_needed": true, "follow_up_by": "2026-12-15"}', false)$$, 'CRP A: saves the correction as a draft');
select is((tests.fr_report(tests.id('R1'))).status, 'returned', 'still returned while the correction is a draft');
select is((tests.fr_report(tests.id('R1'))).version, 2, 'version 2');
select is((tests.fr_sub((tests.fr_report(tests.id('R1'))).form_submission_id)).state, 'draft', 'its answers are a draft');
select isnt((tests.fr_sub((tests.fr_report(tests.id('R1'))).form_submission_id)).previous_id, null, 'linked to the returned version');
select lives_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'),
  (select v from fr where k = 'ok') || '{"follow_up_needed": true, "follow_up_by": "2026-12-15"}', true)$$, 'and sends it again');
select is((tests.fr_report(tests.id('R1'))).status, 'submitted', 'waiting for review again');
select is((tests.fr_report(tests.id('R1'))).version, 2, 'as version 2');
select is((tests.fr_report(tests.id('R1'))).review_note, null, 'the header starts the new review clean');
select is(jsonb_array_length(portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('R1')) -> 'versions'), 2, 'both versions are kept');
select is(tests.fr_events(tests.id('R1')), 'created:1,submitted:1,returned:1,resubmitted:2', 'history: created, submitted, returned, resubmitted v2');

select tests.authenticate_as('pd_a');
select is(tests.fr_review(tests.id('A'), tests.id('R1'), 'accept', 'Thank you'), 'accepted', 'PD A: accepts version 2');
select is((tests.fr_report(tests.id('R1'))).trust_level::text, 'verified', 'an accepted report is verified');
select is((tests.fr_sub((tests.fr_report(tests.id('R1'))).form_submission_id)).trust_level::text, 'verified', 'and so are its answers');
select tests.authenticate_as('apm_a');
select is(tests.fr_review(tests.id('A'), tests.id('R2'), 'accept'), 'accepted', 'APM A: accepts the second report');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fr_save(tests.id('A'), tests.id('R1'), 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), false)$$,
  '22023', null, 'an accepted report is final');
select throws_ok($$update field.reports set period_end = period_end where id = tests.id('R1')$$, '22023', null, 'even directly');

-- ===== append-only history ========================================================================
select throws_ok($$insert into field.report_events (report_id, district_id, kind, version) values (tests.id('R1'), tests.id('A'), 'accepted', 9)$$,
  '42501', null, 'the history is written only by the report itself');
select tests.authenticate_as('super');
select throws_ok($$update field.report_events set note = 'changed' where report_id = tests.id('R1')$$, '42501', null, 'and never changed');
select throws_ok($$delete from field.report_events where report_id = tests.id('R1')$$, '42501', null, 'nor deleted');

-- ===== the task hook (tasks slice contract) =======================================================
-- Without work.complete_from_report the send works (above, R1 carried a task id). With it, the function is called.
select tests.clear_authentication();
create schema if not exists work;
create table work.test_closed (task_id uuid, report_id uuid);
create function work.complete_from_report(p_task_id uuid, p_report_id uuid) returns void
  language sql security definer set search_path = '' as $$ insert into work.test_closed values (p_task_id, p_report_id) $$;
grant usage on schema work to authenticated;
grant execute on function work.complete_from_report(uuid, uuid) to authenticated;
select tests.authenticate_as('crp_a');
select tests.remember('R3', tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), true,
  null, '00000000-0000-4000-8000-0000000003a3'));
select tests.clear_authentication();
select is((select count(*) from work.test_closed where task_id = '00000000-0000-4000-8000-0000000003a3' and report_id = tests.id('R3')), 1::bigint,
  'sending a report with a task id calls work.complete_from_report(task, report) once');
select tests.authenticate_as('crp_a');
select tests.remember('R4', tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), (select v from fr where k = 'ok'), false,
  null, '00000000-0000-4000-8000-0000000004a4'));
select tests.clear_authentication();
select is((select count(*) from work.test_closed where task_id = '00000000-0000-4000-8000-0000000004a4'), 0::bigint, 'a draft closes nothing');

-- ===== IFC consolidation ==========================================================================
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fr_save(tests.id('A'), null, 'field.ifc_summary_sample', tests.id('M1'), '{}', false)$$, '42501', null,
  'CRP A (village scope): cannot write an IFC report for the mandal');
select tests.authenticate_as('ifc_a');
select tests.remember('IFC', tests.fr_save(tests.id('A'), null, 'field.ifc_summary_sample', tests.id('M1'), (select v from fr where k = 'ifc'), false));
select is((tests.fr_report(tests.id('IFC'))).kind, 'ifc_consolidated', 'IFC Anchor A: an IFC report for the mandal');
select is((select count(*) from portal.field_link_candidates(tests.fr_dcode(tests.id('A')), tests.id('IFC'))), 2::bigint,
  'the period''s accepted CRP reports of the mandal are offered (not the ones waiting or returned)');
select is(portal.field_set_links(tests.fr_dcode(tests.id('A')), tests.id('IFC'), jsonb_build_array(tests.id('R1'), tests.id('R2'))), 2, 'pull both in');
select is((select count(*) from portal.field_link_candidates(tests.fr_dcode(tests.id('A')), tests.id('IFC')) where linked), 2::bigint, 'both linked');
select is((select (x ->> 'total')::numeric from jsonb_array_elements(portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('IFC')) -> 'figures') x
            where x ->> 'key' = 'members_present'), 53::numeric, 'members present summed from the linked reports (23 + 30)');
select is((select (x ->> 'total')::numeric from jsonb_array_elements(portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('IFC')) -> 'figures') x
            where x ->> 'key' = 'savings_collected'), 3500.5::numeric, 'savings summed (1500 + 2000.5)');
select is((select (x ->> 'total')::numeric from jsonb_array_elements(portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('IFC')) -> 'figures') x
            where x ->> 'key' = 'meeting_held'), 2::numeric, 'yes answers counted');
select throws_ok($$select portal.field_set_links(tests.fr_dcode(tests.id('A')), tests.id('IFC'), jsonb_build_array(tests.id('R4')))$$, '22023',
  'field: only accepted field reports are pulled in', 'a draft CRP report cannot be pulled in');
select is(portal.field_set_links(tests.fr_dcode(tests.id('A')), tests.id('IFC'), jsonb_build_array(tests.id('R1'))), 1, 'leave one out');
select is((select count(*) from field.report_links where report_id = tests.id('IFC')), 2::bigint, 'the removed link is kept as history');
select lives_ok($$select tests.fr_save(tests.id('A'), tests.id('IFC'), 'field.ifc_summary_sample', tests.id('M1'), (select v from fr where k = 'ifc'), true)$$,
  'IFC Anchor A: sends the IFC report');
select throws_ok($$select portal.field_set_links(tests.fr_dcode(tests.id('A')), tests.id('IFC'), '[]')$$, '22023', null,
  'links stay as sent while the report waits for review');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.field_set_links(tests.fr_dcode(tests.id('A')), tests.id('IFC'), '[]')$$, '42501', null,
  'APM A: only the IFC report''s author changes its links');
select is(jsonb_array_length(portal.field_report(tests.fr_dcode(tests.id('A')), tests.id('IFC')) -> 'links'), 1, 'APM A: sees the linked report');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fr_save(tests.id('A'), null, 'field.visit_note_sample', tests.id('V1'), '{}', false, null, null, 'institution',
  '00000000-0000-4000-8000-000000000000')$$, '23503', null, 'an unknown subject is refused');

-- ===== overview counts =============================================================================
select tests.authenticate_as('apm_a');
select is((portal.field_overview(tests.fr_dcode(tests.id('A'))) -> 'reports' ->> 'accepted')::integer, 2, 'APM A: two accepted reports');
select is((portal.field_overview(tests.fr_dcode(tests.id('A'))) ->> 'to_review')::integer, 3, 'three waiting for APM A (super''s, R3, IFC)');
select tests.authenticate_as('crp_a');
select is((portal.field_overview(tests.fr_dcode(tests.id('A'))) -> 'mine' ->> 'draft')::integer, 1, 'CRP A: one draft of their own');
select is((portal.field_overview(tests.fr_dcode(tests.id('A'))) ->> 'to_review')::integer, 0, 'CRP A: nothing to review');

select tests.clear_authentication();
select * from finish();
rollback;
