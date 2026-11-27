-- Project spine slice 1 (DATABASE_DESIGN §14.1.2; CORE_FOUNDATION §3-§7, §13): the tracking history as a role x
-- district x action matrix through portal.proj_* functions: stage order (no skipping), reasons for exceptions and
-- backward corrections, delay reasons for late milestones, review state by permission, review by someone other than the
-- author, acceptance re-checked against the current stage, append-only events, offline idempotency, handovers between
-- legs; milestone delay reasons; assignments; typed links; the pipeline counts and the unit-based achievement function.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('apm2_a'); select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));
select tests.create_user('dpm_b');  select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.ev_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.ev_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.ev_type(p_code text)
returns uuid language sql stable security definer set search_path = ''
as $$ select id from proj.project_types where code = p_code and status = 'published' order by version desc limit 1 $$;
create or replace function tests.ev_project(p_id uuid)
returns proj.projects language sql stable security definer set search_path = ''
as $$ select * from proj.projects where id = p_id $$;
create or replace function tests.ev_unit(p_id uuid)
returns proj.units language sql stable security definer set search_path = ''
as $$ select * from proj.units where id = p_id $$;
create or replace function tests.ev_event(p_id uuid)
returns proj.events language sql stable security definer set search_path = ''
as $$ select * from proj.events where id = p_id $$;
create or replace function tests.ev_milestone(p_project uuid, p_unit uuid, p_code text)
returns proj.milestones language sql stable security definer set search_path = ''
as $$ select * from proj.milestones where project_id = p_project and unit_id is not distinct from p_unit and code = p_code $$;
create or replace function tests.ev_leg(p_project uuid, p_key text)
returns proj.legs language sql stable security definer set search_path = ''
as $$ select * from proj.legs where project_id = p_project and key = p_key $$;
create or replace function tests.ev_programme()
returns uuid language sql stable security definer set search_path = ''
as $$ select id from proj.programmes where deleted_at is null order by code limit 1 $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.ev_save(p_district uuid, p_name text, p_geo uuid, p_type text, p_start date)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_save_project(tests.ev_dcode(p_district), null, null, tests.ev_type(p_type), null, p_name, null, p_geo,
        null, null, null, p_start, null, '{}', null) $$;
create or replace function tests.ev_add_unit(p_district uuid, p_project uuid, p_kind text, p_label text, p_geo uuid, p_sector text, p_shg uuid)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_save_unit(tests.ev_dcode(p_district), null, null, p_project, p_kind, p_label, p_geo, p_sector,
        null, null, true, null, null, null, null, p_shg) $$;
create or replace function tests.ev_move(p_district uuid, p_project uuid, p_unit uuid, p_to text, p_reason text default null,
                                         p_note text default null, p_on date default null, p_client uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select event_id from portal.proj_record_event(tests.ev_dcode(p_district), p_project, p_unit, null, 'status_change', p_to, p_on, p_note,
        p_reason, null, null, p_client) $$;
create or replace function tests.ev_record(p_district uuid, p_project uuid, p_unit uuid, p_kind text, p_note text,
                                           p_quantities jsonb default null, p_leg uuid default null, p_to_leg uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select event_id from portal.proj_record_event(tests.ev_dcode(p_district), p_project, p_unit, p_leg, p_kind, null, null, p_note, null,
        p_quantities, p_to_leg, null) $$;
create or replace function tests.ev_review(p_district uuid, p_id uuid, p_decision text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.proj_review_event(tests.ev_dcode(p_district), p_id, p_decision, p_note) $$;
create or replace function tests.ev_inst(p_district uuid, p_type text, p_unit uuid, p_name text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.inst_save(tests.ev_dcode(p_district), null, null, p_type, p_unit, null, p_name, null, null,
                                            'active', null, null) $$;
create or replace function tests.ev_link(p_district uuid, p_project uuid, p_unit uuid, p_type text, p_object uuid, p_role text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_add_link(tests.ev_dcode(p_district), p_project, p_unit, p_type, p_object, p_role, null, null) $$;
create or replace function tests.ev_assign(p_district uuid, p_project uuid, p_user uuid, p_role text, p_from date default null, p_to date default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.proj_save_assignment(tests.ev_dcode(p_district), null, null, p_project, null, null, p_user, p_role,
        p_from, p_to, null) $$;
create or replace function tests.ev_stage(p_district uuid, p_type text, p_stage text, p_field text)
returns bigint language sql stable set search_path = ''
as $$ select (s ->> p_field)::bigint from jsonb_array_elements(portal.proj_pipeline(tests.ev_dcode(p_district), p_type, null) -> 'stages') s
        where s ->> 'code' = p_stage $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== setup ======================================================================================
select tests.authenticate_as('super');
select lives_ok($$insert into proj.project_types (code, version, name_en, status, template) values ('test.value_chain', 1, 'Value chain', 'published',
  '{"legs": [{"key": "procure", "name_en": "Raw material"}, {"key": "process", "name_en": "Processing", "lead": true}],
    "project_stages": [{"code": "sanctioned", "name_en": "Sanctioned", "canonical": "sanctioned"}, {"code": "grounded", "name_en": "Grounded", "canonical": "grounded", "counts_as_achievement": true}]}')$$,
  'a two-leg template for the handover');
select tests.authenticate_as('dpm_a');
select tests.remember('P', tests.ev_save(tests.id('A'), 'Facility project', tests.id('DA'), 'generic.facility_project', tests.ev_today() - 100));
select tests.remember('P_NEW', tests.ev_save(tests.id('A'), 'Fresh project', tests.id('M1'), 'generic.facility_project', tests.ev_today()));
select tests.remember('P_VC', tests.ev_save(tests.id('A'), 'Value chain project', tests.id('M1'), 'test.value_chain', tests.ev_today()));
select tests.remember('ENT', tests.ev_save(tests.id('A'), 'Entrepreneurs', tests.id('DA'), 'ent.women_entrepreneurs', tests.ev_today() - 30));
select tests.remember('SHG1', tests.ev_inst(tests.id('A'), 'shg', tests.id('V1'), 'SHG one'));
select tests.remember('SHG2', tests.ev_inst(tests.id('A'), 'shg', tests.id('V2'), 'SHG two'));
select tests.remember('FPO1', tests.ev_inst(tests.id('A'), 'fpo', tests.id('M1'), 'FPO one'));
select tests.remember('E1', tests.ev_add_unit(tests.id('A'), tests.id('ENT'), 'individual_enterprise', null, tests.id('V1'), 'livestock', tests.id('SHG1')));
select tests.remember('E2', tests.ev_add_unit(tests.id('A'), tests.id('ENT'), 'individual_enterprise', null, tests.id('V2'), 'trading', tests.id('SHG2')));
select tests.remember('E3', tests.ev_add_unit(tests.id('A'), tests.id('ENT'), 'individual_enterprise', null, tests.id('V1'), 'services', tests.id('SHG1')));
select tests.authenticate_as('dpm_b');
select tests.remember('SHG_B', tests.ev_inst(tests.id('B'), 'shg', tests.id('VB1'), 'SHG of B'));

-- ===== stage order, reasons, delay reasons (DPM: auto-accepted) ==================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'fpo_identified')$$, '22023',
  'events: stages are recorded in order; the next stage is funds_released', 'no skipping: the next stage is named');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'funds_released')$$, '22023',
  'events: a milestone is reached after its planned date; give the delay reason', 'a late milestone needs a delay reason');
select tests.remember('EV1', tests.ev_move(tests.id('A'), tests.id('P'), null, 'funds_released', 'fund_lapse'));
select is((tests.ev_event(tests.id('EV1'))).review_state, 'auto_accepted', 'DPM (holds proj.event.review): accepted automatically');
select is((tests.ev_project(tests.id('P'))).stage_code, 'funds_released', 'the project moved');
select is((tests.ev_project(tests.id('P'))).canonical_status, 'funded', 'with the canonical status of the stage');
select is((tests.ev_event(tests.id('EV1'))).from_stage, 'sanctioned', 'the event records where it came from');
select is((tests.ev_milestone(tests.id('P'), null, 'funds_released')).actual_on, tests.ev_today(), 'the milestone''s actual date is the event''s');
select is((tests.ev_milestone(tests.id('P'), null, 'funds_released')).delay_reason_code, 'fund_lapse', 'and its delay reason');
select is((select state from portal.proj_milestones(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where code = 'funds_released'),
  'reached_late', 'shown as reached late');
select is((select days_late from portal.proj_milestones(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where code = 'funds_released'),
  70, 'seventy days late');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'funds_released')$$, '22023', 'events: already at this stage',
  'no move to the current stage');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'teleported')$$, '22023', null, 'an unknown stage is refused');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'sanctioned')$$, '22023',
  'events: moving back to an earlier stage needs a reason', 'a backward correction needs a reason');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'sanctioned', 'other')$$, '22023', 'events: this reason needs a note',
  'reason "other" needs a note');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'sanctioned', 'other', 'Entered by mistake')$$, 'backward with a reason and note');
select is((tests.ev_milestone(tests.id('P'), null, 'funds_released')).actual_on, null, 'a backward correction un-reaches later milestones');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'funds_released', 'fund_lapse')$$, 'forward again');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'on_hold')$$, '22023', 'events: a reason is required for this stage',
  'on hold needs a reason');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'on_hold', 'water_issue')$$, 'on hold with a reason');
select is((tests.ev_project(tests.id('P'))).canonical_status, 'on_hold', 'the project is on hold');
select is((tests.ev_project(tests.id('P'))).progress_stage_code, 'funds_released', 'its progress stage is kept');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'due_diligence')$$, '22023', null, 'no skipping from on hold either');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'funds_released')$$, 'resume at the stage it stopped');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'fpo_identified')$$, 'and on to the next');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'due_diligence', null, null, tests.ev_today() + 1)$$, '22023', null,
  'an event cannot be in the future');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P'), null, 'issue', null)$$, '22023', 'events: describe the issue', 'an issue needs a note');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P'), null, 'progress_update', null)$$, '22023', null,
  'a progress update needs a note or a figure');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P'), null, 'progress_update', null, '{"farmers": "many"}')$$, '22023', null,
  'figures are numbers');
select lives_ok($$select tests.ev_record(tests.id('A'), tests.id('P'), null, 'progress_update', 'Farmers mobilised', '{"farmers": 28}')$$,
  'a progress update with a figure');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P'), null, 'fund_event', 'Release')$$, '22023', null,
  'fund events are not recorded from the portal yet');
select throws_ok($$insert into proj.events (project_id, district_id, kind, note) values (tests.id('P'), tests.id('A'), 'visit', 'Visit')$$,
  '22023', null, 'visits neither (guard)');

-- ===== append-only ===============================================================================
select throws_ok($$update proj.events set note = 'changed' where id = tests.id('EV1')$$, '42501', null, 'an event is never changed');
select throws_ok($$delete from proj.events where id = tests.id('EV1')$$, '42501', null, 'an event is never deleted');
select throws_ok($$update proj.events set deleted_at = now() where id = tests.id('EV1')$$, '42501', null, 'nor soft-deleted');

-- ===== pending updates and review ================================================================
select tests.authenticate_as('apm_a');
select tests.remember('EV_APM', tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E1'), 'credit_sanctioned'));
select is((tests.ev_event(tests.id('EV_APM'))).review_state, 'pending', 'APM A (no proj.event.review): the update waits for review');
select is((tests.ev_unit(tests.id('E1'))).stage_code, 'identified', 'a pending update does not move the unit');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E1'), 'credit_sanctioned')$$, '23505', null,
  'one pending status change per unit');
select throws_ok($$select tests.ev_review(tests.id('A'), tests.id('EV_APM'), 'accept')$$, '42501', null, 'APM A: cannot review');
select is((select count(*) from portal.proj_review_queue(tests.ev_dcode(tests.id('A')))), 0::bigint, 'APM A: no review queue');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E2'), 'credit_sanctioned')$$, 'P0002', null,
  'APM A: not on a unit of another mandal');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.proj_review_queue(tests.ev_dcode(tests.id('A')))), 1::bigint, 'PD A: the update is in the review queue');
select is((select to_name_en from portal.proj_review_queue(tests.ev_dcode(tests.id('A')))), 'Credit sanctioned', 'with the stage''s name');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E1'), 'grounded')$$, '42501', null,
  'PD A: reviews but does not record (no proj.event.create)');
select is(tests.ev_review(tests.id('A'), tests.id('EV_APM'), 'accept'), 'accepted', 'PD A: accepts');
select is((tests.ev_unit(tests.id('E1'))).stage_code, 'credit_sanctioned', 'the accepted update moves the unit');
select is((tests.ev_event(tests.id('EV_APM'))).reviewed_by, tests.uid('pd_a'), 'reviewer from the session');
select is((tests.ev_event(tests.id('EV_APM'))).trust_level::text, 'verified', 'an accepted update is verified');
select is((tests.ev_milestone(tests.id('ENT'), tests.id('E1'), 'credit_sanctioned')).actual_on, tests.ev_today(), 'the unit milestone is reached');
select is((select state from portal.proj_milestones(tests.ev_dcode(tests.id('A')), tests.id('ENT'), tests.id('E1')) where code = 'grounded'),
  'no_plan', 'a milestone without an SLA has no planned date');
select throws_ok($$select tests.ev_review(tests.id('A'), tests.id('EV_APM'), 'return', 'Late')$$, '22023',
  'events: only a pending update can be accepted or returned', 'a decided update stays decided');

select tests.authenticate_as('apm_a');
select tests.remember('EV_RET', tests.ev_record(tests.id('A'), tests.id('ENT'), tests.id('E1'), 'progress_update', 'Shed half built'));
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.ev_review(tests.id('A'), tests.id('EV_RET'), 'return')$$, '22023', 'events: say why the update is returned',
  'returning needs a note');
select is(tests.ev_review(tests.id('A'), tests.id('EV_RET'), 'return', 'Add a photo'), 'returned', 'DPM A: returns with a note');
select is((tests.ev_event(tests.id('EV_RET'))).review_note, 'Add a photo', 'the note is kept for the author');

-- Acceptance is checked against the current stage.
select tests.authenticate_as('apm2_a');
select tests.remember('EV_OLD', tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E2'), 'credit_sanctioned'));
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E2'), 'credit_sanctioned')$$, 'DPM A: records the same move directly');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.ev_review(tests.id('A'), tests.id('EV_OLD'), 'accept')$$, '22023', null,
  'a pending move that no longer fits the current stage cannot be accepted');
select is(tests.ev_review(tests.id('A'), tests.id('EV_OLD'), 'return', 'Already recorded'), 'returned', 'it is returned instead');

-- Who sees which events.
select tests.authenticate_as('apm_a');
select ok(not exists (select 1 from portal.proj_events(tests.ev_dcode(tests.id('A')), tests.id('ENT'), null) where unit_id = tests.id('E2')),
  'APM A: no events of a unit in another mandal');
select ok(exists (select 1 from portal.proj_events(tests.ev_dcode(tests.id('A')), tests.id('ENT'), null) where unit_id = tests.id('E1')),
  'APM A: the events of own mandal');
select ok((select author_name from portal.proj_events(tests.ev_dcode(tests.id('A')), tests.id('ENT'), tests.id('E1')) where id = tests.id('EV_APM'))
  is not null, 'the author sees their own name');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.proj_events(tests.ev_dcode(tests.id('A')), tests.id('ENT'), null)), 0::bigint, 'partner: no events');
select tests.authenticate_as('dpm_b');
select is((select count(*) from portal.proj_events(tests.ev_dcode(tests.id('A')), tests.id('P'), null)), 0::bigint, 'DPM B: no events of A');
select throws_ok($$select tests.ev_move(tests.id('A'), tests.id('P'), null, 'due_diligence')$$, '42501', null, 'DPM B: cannot record in A');

-- ===== offline idempotency =======================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('CLIENT', gen_random_uuid());
select tests.remember('EV_C1', tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E3'), 'credit_sanctioned', null, null, null, tests.id('CLIENT')));
select is(tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E3'), 'credit_sanctioned', null, null, null, tests.id('CLIENT')), tests.id('EV_C1'),
  'a retry with the same client id returns the first event');
select ok((select duplicate from portal.proj_record_event(tests.ev_dcode(tests.id('A')), tests.id('ENT'), tests.id('E3'), null, 'status_change',
  'credit_sanctioned', null, null, null, null, null, tests.id('CLIENT'))), 'and says it is a duplicate');
select is((select count(*) from proj.events where client_uuid = tests.id('CLIENT')), 1::bigint, 'one event only');
select tests.authenticate_as('apm_a');
select throws_ok($$select event_id from portal.proj_record_event(tests.ev_dcode(tests.id('A')), tests.id('ENT'), tests.id('E1'), null, 'progress_update',
  null, null, 'Same id, other author', null, null, null, tests.id('CLIENT'))$$, '23505', null, 'another author cannot reuse a client id');

-- ===== handover between legs =====================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('EV_HO', tests.ev_record(tests.id('A'), tests.id('P_VC'), null, 'handover', 'Raw material ready',
  null, (tests.ev_leg(tests.id('P_VC'), 'procure')).id, (tests.ev_leg(tests.id('P_VC'), 'process')).id));
select is((tests.ev_event(tests.id('EV_HO'))).review_state, 'pending', 'a handover always waits for the receiving side');
select throws_ok($$select tests.ev_review(tests.id('A'), tests.id('EV_HO'), 'accept')$$, '42501', 'events: you cannot review your own update',
  'the author cannot accept their own handover');
select tests.authenticate_as('pd_a');
select is(tests.ev_review(tests.id('A'), tests.id('EV_HO'), 'accept'), 'accepted', 'PD A: accepts the handover');
select is((tests.ev_leg(tests.id('P_VC'), 'procure')).status, 'handed_over', 'the sending leg is handed over');
select is((tests.ev_leg(tests.id('P_VC'), 'process')).status, 'active', 'the receiving leg is active');
select tests.authenticate_as('dpm_a');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P_VC'), null, 'handover', 'Again', null,
  (tests.ev_leg(tests.id('P_VC'), 'procure')).id, (tests.ev_leg(tests.id('P_VC'), 'process')).id)$$, '22023', null, 'a leg is handed over once');
select throws_ok($$select tests.ev_record(tests.id('A'), tests.id('P_VC'), null, 'handover', 'Cross', null,
  (tests.ev_leg(tests.id('P_VC'), 'process')).id, (tests.ev_leg(tests.id('P'), 'main')).id)$$, '23514', null, 'a handover stays inside the project');

-- ===== milestone delay reasons ===================================================================
select tests.authenticate_as('dpm_a');
select lives_ok($$select portal.proj_set_delay_reason(tests.ev_dcode(tests.id('A')), (tests.ev_milestone(tests.id('P'), null, 'dpr_approved')).id,
  'water_issue', 'Site flooded')$$, 'DPM A: gives the reason of an overdue milestone');
select is((select delay_reason_code from portal.proj_milestones(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where code = 'dpr_approved'),
  'water_issue', 'the reason is shown');
select throws_ok($$select portal.proj_set_delay_reason(tests.ev_dcode(tests.id('A')), (tests.ev_milestone(tests.id('P'), null, 'dpr_approved')).id,
  'other', null)$$, '22023', null, 'reason "other" needs a note');
select throws_ok($$select portal.proj_set_delay_reason(tests.ev_dcode(tests.id('A')), (tests.ev_milestone(tests.id('P_NEW'), null, 'grounded')).id,
  'water_issue', null)$$, '22023', 'milestones: a delay reason is given only for a late milestone', 'not on a milestone that is not late');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.proj_set_delay_reason(tests.ev_dcode(tests.id('A')), (tests.ev_milestone(tests.id('P'), null, 'dpr_approved')).id,
  'fund_lapse', null)$$, '42501', null, 'APM A: cannot change a project milestone');

-- ===== assignments ===============================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('AS1', tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('dpm_a'), 'owner', tests.ev_today() - 10, tests.ev_today()));
select lives_ok($$select tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('pd_a'), 'owner', tests.ev_today())$$,
  'a new owner from the day the previous one ended');
select throws_ok($$select tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('apm_a'), 'owner')$$, '23514', null, 'one owner per day');
select lives_ok($$select tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('apm_a'), 'updater')$$, 'an APM as updater');
select throws_ok($$select tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('da_b'), 'watcher')$$, '23514', null,
  'a person without a role in the district cannot be assigned');
select is((select owner_name from portal.proj_projects(tests.ev_dcode(tests.id('A')), tests.id('P'))), 'pd_a', 'the current owner is shown');
select is((select count(*) from portal.proj_assignments(tests.ev_dcode(tests.id('A')), tests.id('P')) where is_current), 2::bigint,
  'two current assignments (owner and updater), the ended one kept');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.ev_assign(tests.id('A'), tests.id('P'), tests.uid('apm_a'), 'watcher')$$, '42501', null, 'APM A: cannot assign');

-- ===== links =====================================================================================
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('FPO1'), 'beneficiary')$$, 'an FPO as beneficiary');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('FPO1'), 'beneficiary')$$, '23505', null,
  'no duplicate current link');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('SHG1'), 'implementing_body')$$, '23514', null,
  'an SHG cannot be the implementing body (type link roles)');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('SHG1'), 'enterprise_shg')$$, '22023', null,
  'the enterprise SHG role only on an individual enterprise');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('SHG_B'), 'beneficiary')$$, '23514', null,
  'an institution of another district is refused');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'institution', tests.id('FPO1'), 'owner_of_everything')$$, '22023', null,
  'an unknown role is refused');
select lives_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'geo_unit', tests.id('V1'), 'coverage')$$, 'a village as coverage');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'geo_unit', tests.id('VB1'), 'coverage')$$, '23514', null,
  'a village of another district is refused');
select lives_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'programme', tests.ev_programme(), 'funded_by')$$, 'a fund line');
select lives_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'ifc_cluster',
  (select saved_id from portal.ifc_save_cluster(tests.ev_dcode(tests.id('A')), null, null, 'T-1', 'Test cluster', null, 'I', tests.id('M1'),
     300, null, null, null, null, null)), 'located_in')$$, 'an IFC cluster');
select lives_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'chc_centre',
  (select saved_id from portal.chc_save_centre(tests.ev_dcode(tests.id('A')), null, null, 'Test centre', null, tests.id('M1'), null, null, null,
     null, null, 'operational', null, null)), 'delivery_point')$$, 'a CHC centre');
select is((select count(*) from portal.proj_links(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where is_current), 5::bigint, 'five current links');
select is((select object_name_en from portal.proj_links(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where object_type = 'institution'),
  'FPO one', 'the institution''s name is shown');
select ok(portal.proj_end_link(tests.ev_dcode(tests.id('A')),
  (select id from portal.proj_links(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where object_type = 'geo_unit')), 'a link is ended');
select is((select count(*) from portal.proj_links(tests.ev_dcode(tests.id('A')), tests.id('P'), null) where is_current), 4::bigint,
  'the ended link stays as history');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.ev_link(tests.id('A'), tests.id('P'), null, 'geo_unit', tests.id('V1'), 'location')$$, '42501', null,
  'APM A: cannot link a project');

-- ===== pipeline and unit-based achievement =======================================================
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E1'), 'grounded')$$, 'E1 grounded');
select lives_ok($$select tests.ev_move(tests.id('A'), tests.id('ENT'), tests.id('E3'), 'dropped', 'beneficiary_not_interested')$$, 'E3 dropped');
select is(tests.ev_stage(tests.id('A'), 'ent.women_entrepreneurs', 'identified', 'reached'), 2::bigint, 'identified: every live entrepreneur (cumulative)');
select is(tests.ev_stage(tests.id('A'), 'ent.women_entrepreneurs', 'credit_sanctioned', 'reached'), 2::bigint, 'credit sanctioned: cumulative');
select is(tests.ev_stage(tests.id('A'), 'ent.women_entrepreneurs', 'grounded', 'reached'), 1::bigint, 'grounded: one');
select is(tests.ev_stage(tests.id('A'), 'ent.women_entrepreneurs', 'credit_sanctioned', 'at'), 1::bigint, 'one is currently at credit sanctioned');
select is(tests.ev_stage(tests.id('A'), 'ent.women_entrepreneurs', 'dropped', 'at'), 1::bigint, 'one dropped');
select is((portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'ent.women_entrepreneurs', null) ->> 'cancelled')::int, 1, 'dropped counted apart');
select is((portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'ent.women_entrepreneurs', null) #>> '{totals,farm}')::int, 1, 'farm split from the sector group');
select is((portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'ent.women_entrepreneurs', null) #>> '{totals,non_farm}')::int, 1, 'non-farm split');
select is((portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'ent.women_entrepreneurs', tests.id('M1')) #>> '{totals,units}')::int, 1,
  'mandal filter');
select is(portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'no.such_type', null), null, 'unknown type: null');
select tests.authenticate_as('apm_a');
select is((portal.proj_pipeline(tests.ev_dcode(tests.id('A')), 'ent.women_entrepreneurs', null) #>> '{totals,units}')::int, 1,
  'APM A: the pipeline of own mandal only');

select tests.authenticate_as('dpm_a');
select is((select count(*) from proj.unit_achievement_values(tests.id('A'))), 0::bigint, 'no programme on the pipeline: no achievement rows');
select lives_ok($$select saved_id from portal.proj_save_project(tests.ev_dcode(tests.id('A')), tests.id('ENT'), null, null, tests.ev_programme(),
  'Entrepreneurs', null, tests.id('DA'), null, null, null, tests.ev_today() - 30, null, '{}', null)$$, 'the pipeline counts towards a programme');
select is((select units_total from proj.unit_achievement_values(tests.id('A'))), 2::bigint, 'units of the programme (dropped left out)');
select is((select units_achieved from proj.unit_achievement_values(tests.id('A'))), 1::bigint, 'achieved = grounded units');
select tests.authenticate_as('pd_a');
select is((select units_achieved from proj.unit_achievement_values(tests.id('A'))), 1::bigint, 'PD A: the same figure');
select tests.authenticate_as('apm_a');
select is((select count(*) from proj.unit_achievement_values(tests.id('A'))), 0::bigint,
  'APM A: no district figure from a mandal scope');
select tests.authenticate_as('dpm_b');
select is((select count(*) from proj.unit_achievement_values(tests.id('A'))), 0::bigint, 'DPM B: no figure of A');

-- ===== scheme achievement from units (proj.programme_unit_counts, Wave 2 links) ===================
select tests.authenticate_as('dpm_a');
select is((select achieved_value from proj.programme_unit_counts(tests.id('A'), null, null) where geo_unit_id is null), 1::numeric,
  'unit counts: the district total is the one grounded unit');
select is((select trust_level from proj.programme_unit_counts(tests.id('A'), null, null) where geo_unit_id is null), 'reported',
  'unit counts: a move accepted automatically (author may review) stays reported');
select is((select sum(achieved_value) from proj.programme_unit_counts(tests.id('A'), null, null) where geo_unit_id is not null), 1::numeric,
  'unit counts: the mandal rows add up to the district total');
select is((select count(*) from proj.programme_unit_counts(tests.id('A'), tests.ev_today() + 1, null)), 0::bigint,
  'unit counts: nothing reached after today');
select is((select achieved_value from proj.programme_unit_counts(tests.id('A'), tests.ev_today(), tests.ev_today() + 1) where geo_unit_id is null),
  1::numeric, 'unit counts: grounded today is inside [today, tomorrow)');
select is((select count(*) from proj.programme_unit_counts(tests.id('A'), null, tests.ev_today())), 0::bigint,
  'unit counts: nothing before today');
select ok((select bool_and(as_of <= tests.ev_today()) from proj.programme_unit_counts(tests.id('A'), null, null)), 'unit counts: as_of never in the future');
select tests.authenticate_as('apm_a');
select is((select count(*) from proj.programme_unit_counts(tests.id('A'), null, null)), 0::bigint,
  'unit counts: APM A gets no district figure from a mandal scope');
select tests.authenticate_as('dpm_b');
select is((select count(*) from proj.programme_unit_counts(tests.id('A'), null, null)), 0::bigint, 'unit counts: DPM B gets nothing of A');

select * from finish();
rollback;
