-- Form builder RLS matrix (DATABASE_DESIGN §7.4.1): role × district × action on config.forms and config.form_versions for
-- a state form and the district forms of districts A and B, through the tables and through the portal.form_* functions.
-- Who reads: state forms every member; district forms the holders of the form's read / submit permission or of
-- field.form.manage in that district. Who writes: state forms the Super Admin; district forms field.form.manage + the
-- delegated forms.manage (seeded: State Admin, District Admin). No district, mandal or role literal: tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fb_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fb_def()
returns jsonb language sql immutable set search_path = ''
as $$ select $j${"sections": [{"key": "visit", "title_en": "Visit", "title_te": "సందర్శన", "fields": [
  {"key": "held", "type": "yes_no", "required": true, "label_en": "Held?", "label_te": "జరిగిందా?"},
  {"key": "people", "type": "count", "min": 0, "max": 500, "label_en": "People", "label_te": "వ్యక్తులు", "show_if": {"field": "held", "equals": true}}]}]}$j$::jsonb $$;
-- Whether the signed-in user's update of a form row goes through (RLS + guard); the change is undone.
create or replace function tests.fb_can_update_form(p_key text)
returns boolean language plpgsql set search_path = ''
as $$
declare n integer;
begin
  update config.forms set sort_order = sort_order + 1 where key = p_key;
  get diagnostics n = row_count;
  raise exception using errcode = 'P0001', message = n::text;
exception
  when sqlstate 'P0001' then return sqlerrm = '1';
  when others then return false;
end;
$$;
-- Whether the signed-in user may add a draft version to a form (the insert is undone).
create or replace function tests.fb_can_add_version(p_key text)
returns boolean language plpgsql set search_path = ''
as $$
begin
  insert into config.form_versions (form_key, version, definition)
  values (p_key, (select coalesce(max(v.version), 0) + 1 from config.form_versions v where v.form_key = p_key), tests.fb_def());
  raise exception using errcode = 'P0001', message = 'undo';
exception
  when sqlstate 'P0001' then return true;
  when others then return false;
end;
$$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== the District Admins build one district form each (portal.form_save) ===========================
select tests.authenticate_as('da_a');
select lives_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'monthly',
  'field_report', 'Monthly visit', 'నెలవారీ సందర్శన', null, null, 'field.report.read', 'field.report.create', tests.fb_def())$$,
  'DA A creates a district form of A with a first draft');
select is((select count(*) from config.forms where district_id = tests.id('A')), 1::bigint, 'DA A reads it');
select tests.clear_authentication();
create temporary table fb (k text, d text);
insert into fb select key, 'A' from config.forms where district_id = tests.id('A');
grant select on fb to authenticated, anon;
select tests.authenticate_as('da_b');
select lives_ok($$select portal.form_save(tests.fb_dcode(tests.id('B')), null, null, 'district', 'monthly', 'field_report', 'Monthly visit B',
  'నెలవారీ సందర్శన B', null, null, 'field.report.read', 'field.report.create', tests.fb_def())$$, 'DA B creates a form of the same short name in B');
select tests.clear_authentication();
insert into fb select key, 'B' from config.forms where district_id = tests.id('B');
select isnt((select k from fb where d = 'A'), (select k from fb where d = 'B'), 'keys differ by district: no clash, no shadowing');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'monthly', 'field_report', 'Again', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '23505', null, 'DA A: the same name twice in one district is refused');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'state', 'statewide', 'field_report', 'State', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '42501', 'forms: you may not build forms here', 'DA A: no state form');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('B')), null, null, 'district', 'other', 'field_report', 'Other', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '42501', null, 'DA A: no form in district B (not their district)');

-- ===== read matrix ==================================================================================
select tests.authenticate_as('super');
select is((select count(*) from config.forms where key = 'field.visit_note_sample'), 1::bigint, 'super: reads the state form');
select is((select count(*) from config.forms f join fb on fb.k = f.key), 2::bigint, 'super: reads both district forms');
select tests.authenticate_as('state');
select is((select count(*) from config.forms f join fb on fb.k = f.key), 2::bigint, 'state: reads both district forms (field.report.read everywhere)');
select tests.authenticate_as('da_a');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'A'), 1::bigint, 'da_a: reads A''s form');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'B'), 0::bigint, 'da_a: not B''s form');
select is((select count(*) from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'B'), 0::bigint, 'da_a: nor its versions');
select tests.authenticate_as('da_b');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'A'), 0::bigint, 'da_b: not A''s form');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'B'), 1::bigint, 'da_b: reads B''s form');
select tests.authenticate_as('pd_a');
select is((select count(*) from config.forms f join fb on fb.k = f.key), 1::bigint, 'pd_a: reads only A''s form');
select tests.authenticate_as('dpm_a');
select is((select count(*) from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'), 1::bigint, 'dpm_a: reads A''s versions');
select tests.authenticate_as('apm_a');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'A'), 1::bigint, 'apm_a (mandal scope): reads A''s form');
select tests.authenticate_as('crp_a');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'A'), 1::bigint, 'crp_a (submit permission): reads A''s form');
select is((select count(*) from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'), 1::bigint, 'crp_a: and its versions');
select tests.authenticate_as('ce_a');
select is((select count(*) from config.forms f join fb on fb.k = f.key), 0::bigint, 'ce_a (no field permission): no district form');
select is((select count(*) from config.forms where key = 'field.visit_note_sample'), 1::bigint, 'ce_a: still reads state forms (members)');
select tests.authenticate_as('pd_b');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'B'), 1::bigint, 'pd_b: reads B''s form');
select is((select count(*) from config.forms f join fb on fb.k = f.key and fb.d = 'A'), 0::bigint, 'pd_b: not A''s');
select tests.authenticate_as('nobody');
select is((select count(*) from config.forms), 0::bigint, 'nobody: reads no form at all');

-- ===== write matrix (table level; each change is undone) ==============================================
select tests.authenticate_as('super');
select is(tests.fb_can_update_form('field.visit_note_sample'), true, 'super: updates the state form');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), true, 'super: updates A''s form');
select is(tests.fb_can_add_version('field.visit_note_sample'), true, 'super: adds a version to the state form');
select tests.authenticate_as('state');
select is(tests.fb_can_update_form('field.visit_note_sample'), false, 'state: not the state form');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), true, 'state: updates A''s form (delegated)');
select is(tests.fb_can_update_form((select k from fb where d = 'B')), true, 'state: and B''s');
select is(tests.fb_can_add_version('field.visit_note_sample'), false, 'state: no version of the state form');
select tests.authenticate_as('da_a');
select is(tests.fb_can_update_form('field.visit_note_sample'), false, 'da_a: not the state form');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), true, 'da_a: updates A''s form');
select is(tests.fb_can_add_version('field.visit_note_sample'), false, 'da_a: no version of the state form');
select tests.authenticate_as('da_b');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'da_b: not A''s form');
select is(tests.fb_can_update_form((select k from fb where d = 'B')), true, 'da_b: updates B''s form');
select tests.authenticate_as('pd_a');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'pd_a: no field.form.manage (and denied the capability)');
select tests.authenticate_as('dpm_a');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'dpm_a: cannot edit A''s form');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'dpm_form', 'field_report', 'DPM', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '42501', null, 'dpm_a: cannot create a district form');
select throws_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')),
  (select v.id from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'), 1, tests.fb_def(), null)$$, '42501', null,
  'dpm_a: cannot save A''s draft through the portal function');
select throws_ok($$insert into config.forms (key, district_id, module_key, purpose, title_en, read_permission, submit_permission)
  values ('field.' || config.form_district_segment(tests.id('A')) || '.direct', tests.id('A'), 'field', 'field_report', 'Direct', 'field.report.read', 'field.report.create')$$,
  '42501', null, 'dpm_a: no direct insert either (RLS)');
select tests.authenticate_as('apm_a');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'apm_a: cannot edit');
select tests.authenticate_as('crp_a');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'crp_a: cannot edit');
select is(tests.fb_can_add_version((select k from fb where d = 'A')), false, 'crp_a: cannot add a version');
select tests.authenticate_as('pd_b');
select is(tests.fb_can_update_form((select k from fb where d = 'B')), false, 'pd_b: cannot edit B''s form');
select tests.authenticate_as('nobody');
select is(tests.fb_can_update_form((select k from fb where d = 'A')), false, 'nobody: cannot edit');

-- ===== portal reads per district ======================================================================
select tests.authenticate_as('da_a');
select is((select count(*) from portal.form_list(tests.fb_dcode(tests.id('A')))), 3::bigint, 'form_list(A) for DA A: two state forms and A''s own');
select is((select string_agg(scope || ':' || can_manage::text, ',' order by scope) from portal.form_list(tests.fb_dcode(tests.id('A')))),
  'district:true,state:false,state:false', 'DA A manages only the district form');
select throws_ok($$select * from portal.form_list(tests.fb_dcode(tests.id('B')))$$, '42501', null, 'DA A: no list for district B');
select is(portal.form_get(tests.fb_dcode(tests.id('A')), (select k from fb where d = 'B')), null, 'form_get: B''s form is not found from A');
select is((portal.form_get(tests.fb_dcode(tests.id('A')), (select k from fb where d = 'A')) ->> 'can_manage')::boolean, true, 'form_get: A''s form, can manage');
select tests.authenticate_as('state');
select is((select count(*) from portal.form_list(tests.fb_dcode(tests.id('B')))), 3::bigint, 'form_list(B) for the State Admin: never A''s form in B''s list');
select tests.authenticate_as('dpm_a');
select is((select bool_or(can_manage) from portal.form_list(tests.fb_dcode(tests.id('A')))), false, 'DPM A: lists, manages nothing');

-- ===== submissions of a district form only in its district ===========================================
select tests.authenticate_as('da_a');
select lives_ok($$select portal.form_publish(tests.fb_dcode(tests.id('A')), v.id, v.row_version, false)
  from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'$$, 'DA A publishes A''s form');
select tests.authenticate_as('crp_a');
select ok(exists (select 1 from portal.field_forms(tests.fb_dcode(tests.id('A'))) f join fb on fb.k = f.form_key and fb.d = 'A' where f.can_submit),
  'the CRP of A is offered A''s form for a report (no deploy)');
select tests.authenticate_as('super');
select is((select count(*) from portal.field_forms(tests.fb_dcode(tests.id('B'))) f join fb on fb.k = f.form_key and fb.d = 'A'), 0::bigint,
  'B''s chooser never offers A''s form, even to the Super Admin');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  select v.id, tests.id('B'), tests.id('VB1'), '{}' from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'$$,
  '42501', null, 'a submission of A''s form in district B is refused (authz.can_submit_form)');
select tests.authenticate_as('crp_a');
select lives_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  select v.id, tests.id('A'), tests.id('V1'), '{"held": false}' from config.form_versions v join fb on fb.k = v.form_key and fb.d = 'A'$$,
  'the CRP of A fills it in, in A');

select tests.clear_authentication();
select * from finish();
rollback;
