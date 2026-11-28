-- Form builder delegation (DATABASE_DESIGN §7.4.1; OPEN_DECISIONS #351): a district form needs BOTH field.form.manage
-- district-wide in that district AND an effective allow for forms.manage in core.delegation_policies (district row wins over
-- the all-district row); state forms stay with the Super Admin whatever the delegation says. The Delegation screen sees the
-- capability. No district, mandal or role literal: tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fb_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fb_def()
returns jsonb language sql immutable set search_path = ''
as $$ select $j${"sections": [{"key": "visit", "title_en": "Visit", "title_te": "సందర్శన", "fields": [
  {"key": "held", "type": "yes_no", "required": true, "label_en": "Held?", "label_te": "జరిగిందా?"}]}]}$j$::jsonb $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== seeded defaults ==============================================================================
select tests.authenticate_as('super');
select is(authz.can_manage_forms(null), true, 'super: state forms');
select is(authz.can_manage_forms(tests.id('A')), true, 'super: district forms');
select tests.authenticate_as('state');
select is(authz.can_manage_forms(null), false, 'state: never state forms (Super Admin only)');
select is(authz.can_manage_forms(tests.id('A')), true, 'state: district forms of A (permission + all-district allow)');
select is(authz.can_manage_forms(tests.id('B')), true, 'state: and of B');
select tests.authenticate_as('da_a');
select is(authz.can_manage_forms(tests.id('A')), true, 'da_a: own district');
select is(authz.can_manage_forms(tests.id('B')), false, 'da_a: not district B (no permission there)');
select is(authz.can_manage_forms(null), false, 'da_a: not state forms');
select is((portal.form_options(tests.fb_dcode(tests.id('A'))) ->> 'can_manage_district')::boolean, true, 'form_options: DA A builds district forms');
select is((portal.form_options(tests.fb_dcode(tests.id('A'))) ->> 'can_manage_state')::boolean, false, 'form_options: but not state forms');
select is(portal.form_options(tests.fb_dcode(tests.id('A'))) -> 'defaults' -> 'field_report',
  (select jsonb_build_object('read_permission', read_permission, 'submit_permission', submit_permission) from config.forms where key = 'field.visit_note_sample'),
  'form_options: the suggested permissions are those of the state forms of that purpose');
select ok(jsonb_array_length(portal.form_options(tests.fb_dcode(tests.id('A'))) -> 'permissions') > 0, 'form_options: permissions to choose from');
select tests.authenticate_as('pd_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'pd_a: no permission and a seeded deny');
select tests.authenticate_as('dpm_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'dpm_a: no');
select tests.authenticate_as('apm_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'apm_a: no');
select tests.authenticate_as('crp_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'crp_a: no');
select tests.authenticate_as('nobody');
select is(authz.can_manage_forms(tests.id('A')), false, 'nobody: no');

-- ===== a district exception: deny the District Admin of A ===============================================
select tests.authenticate_as('super');
select lives_ok($$insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
  values ('forms.manage', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: the State keeps district A''s forms')$$,
  'the Super Admin denies forms.manage to District Admins of A');
select tests.authenticate_as('da_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'da_a: the district deny wins over the all-district allow');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'denied', 'field_report', 'Denied', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '42501', null, 'da_a: creating a form is refused');
select tests.authenticate_as('da_b');
select is(authz.can_manage_forms(tests.id('B')), true, 'da_b: district B is not affected');
select tests.authenticate_as('state');
select is(authz.can_manage_forms(tests.id('A')), true, 'state: still builds A''s forms');
select lives_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'by_state', 'field_report', 'By the State', 'రాష్ట్రం ద్వారా',
  null, null, 'field.report.read', 'field.report.create', tests.fb_def())$$, 'state: creates a district form of A');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'state', 'by_state2', 'field_report', 'State form', null, null, null,
  'field.report.read', 'field.report.create', tests.fb_def())$$, '42501', null, 'state: but no state form');
select tests.authenticate_as('da_a');
select is((select can_manage from portal.form_list(tests.fb_dcode(tests.id('A'))) where key like '%.by\_state'), false,
  'da_a: lists the State''s form of A, read only while denied');

-- ===== an allow alone is not enough: the permission is needed too ==========================================
select tests.authenticate_as('super');
select lives_ok($$insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
  values ('forms.manage', tests.role_id('project_director'), tests.id('A'), 'allow', 'test: allow the PD of A')$$, 'allow PDs of A');
select tests.authenticate_as('pd_a');
select is(authz.can_manage_forms(tests.id('A')), false, 'pd_a: an allow without field.form.manage is still no');
select tests.authenticate_as('super');
select lives_ok($$insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
  values ('forms.manage', tests.role_id('state_admin'), null, 'deny', 'test: deny State Admins') on conflict on constraint delegation_policies_uniq
  do update set effect = 'deny'$$, 'the Super Admin turns the State Admin allow into a deny');
select tests.authenticate_as('state');
select is(authz.can_manage_forms(tests.id('A')), false, 'state: the permission without an allow is no');
select tests.authenticate_as('super');
select is(authz.can_manage_forms(tests.id('A')), true, 'super: always');

-- ===== the Delegation screen sees the capability ============================================================
select ok(exists (select 1 from portal.delegation_options() o where o.code = 'forms.manage'), 'the Delegation screen offers forms.manage');
select is((select string_agg(x ->> 'key', ',' order by x ->> 'key') from jsonb_array_elements(core.delegated_roles('forms.manage', tests.id('B'))) x),
  'district_admin', 'who may build forms in B now: District Admins (the State Admin allow was turned into a deny)');

select tests.clear_authentication();
select * from finish();
rollback;
