-- Form builder structure (DATABASE_DESIGN §7.4.1; OPEN_DECISIONS #350-#364): district forms on config.forms, the guard that
-- fixes key, scope and purpose, the district key shape, the catalogue rows (permission, delegable capability, seeded
-- delegation policies), comments and the audit trail with the district. No district, mandal or role literal: tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fb_key(p_district uuid, p_name text)
returns text language sql stable security definer set search_path = ''
as $$ select 'field.' || config.form_district_segment(p_district) || '.' || p_name $$;
create or replace function tests.fb_def()
returns jsonb language sql immutable set search_path = ''
as $$ select $j${"sections": [{"key": "visit", "title_en": "Visit", "title_te": "సందర్శన", "fields": [
  {"key": "held", "type": "yes_no", "required": true, "label_en": "Held?", "label_te": "జరిగిందా?"},
  {"key": "people", "type": "count", "min": 0, "max": 500, "label_en": "People", "label_te": "వ్యక్తులు", "show_if": {"field": "held", "equals": true}}]}]}$j$::jsonb $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== columns, indexes, triggers, comments ========================================================
select has_column('config', 'forms', 'district_id', 'config.forms has district_id');
select col_is_null('config', 'forms', 'district_id', 'district_id is nullable (null = a state form)');
select col_is_fk('config', 'forms', 'district_id', 'district_id references core.districts');
select isnt(col_description('config.forms'::regclass, (select attnum from pg_attribute where attrelid = 'config.forms'::regclass and attname = 'district_id')),
  null, 'district_id has a comment');
select has_index('config', 'form_versions', 'form_versions_one_draft', 'one open draft per form (partial unique index)');
select has_trigger('config', 'forms', 'forms_10_guard', 'config.forms has its guard');
select has_trigger('config', 'forms', 'forms_90_audit', 'and its audit trigger');
select is((select count(*) from config.forms where district_id is not null), 0::bigint, 'the migration adds no district form');
select is((select count(*) from config.forms where district_id is null), 2::bigint, 'the two state sample forms stay state forms');
select ok((select bool_and(obj_description(p.oid, 'pg_proc') is not null) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'portal' and p.proname like 'form\_%') or (n.nspname = 'config' and p.proname in
              ('form_district_segment', 'tg_form_guard', 'form_condition_ok', 'form_condition_holds', 'form_te_missing', 'form_translation_gaps', 'form_usage'))
              or (n.nspname = 'authz' and p.proname in ('can_manage_forms', 'can_manage_form', 'can_read_form', 'can_read_form_key'))),
  'every new function has a COMMENT ON');
select ok((select bool_and(not p.prosecdef) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'form\_%'), 'every portal.form_* function is security invoker');

-- ===== catalogue ===================================================================================
select is((select module_key from iam.permissions where code = 'field.form.manage'), 'field', 'permission field.form.manage is seeded (module field)');
select ok(exists (select 1 from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
                   where r.key = 'district_admin' and r.district_id is null and rp.permission_code = 'field.form.manage'),
  'the District Admin template holds field.form.manage');
select ok(exists (select 1 from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
                   where r.key = 'state_admin' and r.district_id is null and rp.permission_code = 'field.form.manage'),
  'the State Admin template holds field.form.manage');
select is((select count(*) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
            where r.key in ('project_director', 'dpm', 'apm', 'crp') and rp.permission_code = 'field.form.manage'), 0::bigint,
  'PD, DPM, APM and CRP templates do not');
select is((select name_te is not null from config.delegable_capabilities where code = 'forms.manage'), true,
  'forms.manage is a delegable capability with a Telugu name');
select is((select string_agg(r.key || ':' || d.effect, ',' order by r.key) from core.delegation_policies d join iam.roles r on r.id = d.grantee_role_id
            where d.capability = 'forms.manage' and d.district_id is null),
  'district_admin:allow,dpm:deny,module_admin:deny,project_director:deny,state_admin:allow',
  'seeded: allow for State Admin and District Admin, deny for PD, DPM and Module Admin');
select is(config.form_district_segment(tests.id('A')), (select replace(code, '-', '_') from core.districts where id = tests.id('A')),
  'the key segment is the district code with - as _');

-- ===== the guard ===================================================================================
select tests.authenticate_as('super');
select throws_ok(format($$insert into config.forms (key, district_id, module_key, purpose, title_en, read_permission, submit_permission)
  values ('field.monthly', %L, 'field', 'field_report', 'Monthly', 'field.report.read', 'field.report.create')$$, tests.id('A')),
  '22023', 'forms: a district form key is <module>.<district>.<name>', 'a district form key carries the district segment');
select throws_ok(format($$insert into config.forms (key, district_id, module_key, purpose, title_en, read_permission, submit_permission)
  values (%L, %L, 'field', 'field_report', 'Monthly', 'field.report.read', 'field.report.create')$$, tests.fb_key(tests.id('B'), 'monthly'), tests.id('A')),
  '22023', null, 'and the segment of its own district');
select throws_ok(format($$insert into config.forms (key, district_id, module_key, purpose, title_en, read_permission, submit_permission)
  values (%L, %L, 'field', 'field_report', 'Monthly', 'work.task.read', 'field.report.create')$$, tests.fb_key(tests.id('A'), 'monthly'), tests.id('A')),
  '22023', 'forms: read and submit permissions are codes of the form''s module', 'its permissions are codes of its module');
select lives_ok(format($$insert into config.forms (key, district_id, module_key, purpose, title_en, title_te, read_permission, submit_permission)
  values (%L, %L, 'field', 'field_report', 'Monthly', 'నెలవారీ', 'field.report.read', 'field.report.create')$$, tests.fb_key(tests.id('A'), 'monthly'), tests.id('A')),
  'a district form with a well-formed key');
select throws_ok(format($$update config.forms set district_id = %L where key = %L$$, tests.id('B'), tests.fb_key(tests.id('A'), 'monthly')),
  '42501', 'forms: a form stays in its scope (state or district)', 'the scope never changes');
select throws_ok(format($$update config.forms set district_id = null where key = %L$$, tests.fb_key(tests.id('A'), 'monthly')),
  '42501', null, 'not even to a state form');
select throws_ok(format($$update config.forms set district_id = %L where key = 'field.visit_note_sample'$$, tests.id('A')),
  '42501', null, 'and a state form never becomes a district form');
select lives_ok(format($$insert into config.form_versions (form_key, version, definition) values (%L, 1, tests.fb_def())$$, tests.fb_key(tests.id('A'), 'monthly')),
  'a first draft');
select lives_ok(format($$update config.forms set purpose = 'ifc_consolidated' where key = %L$$, tests.fb_key(tests.id('A'), 'monthly')),
  'the purpose may change while only a draft exists');
select lives_ok(format($$update config.forms set purpose = 'field_report' where key = %L$$, tests.fb_key(tests.id('A'), 'monthly')), 'and back');
select lives_ok(format($$update config.form_versions set status = 'published' where form_key = %L$$, tests.fb_key(tests.id('A'), 'monthly')), 'publish');
select throws_ok(format($$update config.forms set purpose = 'ifc_consolidated' where key = %L$$, tests.fb_key(tests.id('A'), 'monthly')),
  '22023', 'forms: the purpose and module are fixed once a version is published', 'then the purpose is fixed');
select throws_ok(format($$insert into config.form_versions (form_key, version, definition) values (%L, 2, tests.fb_def()),
  (%L, 3, tests.fb_def())$$, tests.fb_key(tests.id('A'), 'monthly'), tests.fb_key(tests.id('A'), 'monthly')),
  '23505', null, 'two open drafts of one form are refused');

-- ===== audit with the district ======================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events e where e.entity_type like '%forms' and e.entity_id = tests.fb_key(tests.id('A'), 'monthly')
                   and e.district_id = tests.id('A') and e.action = 'insert'),
  'the audit trail records the district of a district form');

select * from finish();
rollback;
