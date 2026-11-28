-- Form builder validation parity (DATABASE_DESIGN §7.4.1). The full shared fixture packages/db/test/fixtures/form-parity.json
-- is run against these SQL functions by tools/db-harness/test/form-parity.test.ts and against @serp/db/forms by
-- packages/db/test/form-parity.test.ts; this file pins the new rules in pgTAP: show_if equals / not_equals / in, the
-- Telugu gaps, the builder's "Check with the database" (portal.form_check) returning exactly the codes the submission guard
-- raises, and every definition valid before this migration staying valid. No district, mandal or role literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fb_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table cond (def jsonb);
insert into cond values ($j${"sections": [{"key": "s1", "title_en": "S1", "title_te": "విభాగం 1", "fields": [
  {"key": "kind", "type": "select", "required": true, "label_en": "Kind", "label_te": "రకం", "options": [
    {"value": "a", "label_en": "A", "label_te": "ఎ"}, {"value": "b", "label_en": "B", "label_te": "బి"}, {"value": "c", "label_en": "C", "label_te": "సి"}]},
  {"key": "why", "type": "text", "required": true, "label_en": "Why", "label_te": "ఎందుకు", "show_if": {"field": "kind", "not_equals": "a"}},
  {"key": "size", "type": "count", "label_en": "Size", "label_te": "పరిమాణం", "show_if": {"field": "kind", "in": ["b", "c"]}},
  {"key": "big", "type": "yes_no", "label_en": "Big?", "label_te": "పెద్దదా?", "show_if": {"field": "size", "in": [10, 20]}},
  {"key": "num", "type": "number", "label_en": "N", "label_te": "సంఖ్య", "show_if": {"field": "size", "not_equals": 0}}]}]}$j$);
grant select on cond to authenticated;

-- ===== condition helpers =============================================================================
select is(config.form_condition_ok('{"field": "k", "equals": true}', array['k']), true, 'equals a yes/no');
select is(config.form_condition_ok('{"field": "k", "not_equals": "x"}', array['k']), true, 'not_equals a text');
select is(config.form_condition_ok('{"field": "k", "in": [1, "x", false]}', array['k']), true, 'in a list of scalars');
select is(config.form_condition_ok('{"field": "k", "in": []}', array['k']), false, 'in an empty list: refused');
select is(config.form_condition_ok('{"field": "k", "in": [[1]]}', array['k']), false, 'in a list of lists: refused');
select is(config.form_condition_ok('{"field": "k", "equals": 1, "in": [1]}', array['k']), false, 'two operators: refused');
select is(config.form_condition_ok('{"field": "k", "contains": 1}', array['k']), false, 'an unknown operator: refused');
select is(config.form_condition_ok('{"field": "z", "equals": 1}', array['k']), false, 'a field that is not earlier: refused');
select is(config.form_condition_ok('"k"', array['k']), false, 'not an object: refused');
select is(config.form_condition_holds('{"field": "k", "equals": 1}', '1.0'), true, 'equals compares JSON values (1 = 1.0)');
select is(config.form_condition_holds('{"field": "k", "equals": 1}', '"1"'), false, 'a text "1" is not the number 1');
select is(config.form_condition_holds('{"field": "k", "not_equals": "a"}', null), false, 'not_equals never holds before an answer');
select is(config.form_condition_holds('{"field": "k", "not_equals": "a"}', 'null'), false, 'nor for a JSON null');
select is(config.form_condition_holds('{"field": "k", "not_equals": "a"}', '["a"]'), true, 'a list answer differs from a single value');
select is(config.form_condition_holds('{"field": "k", "in": ["a", "b"]}', '"b"'), true, 'in holds for a listed value');
select is(config.form_condition_holds('{"field": "k", "in": ["a", "b"]}', '"c"'), false, 'and not for another');

-- ===== answers with the new conditions (same expectations as the shared fixture) =============================
select is(config.form_answer_errors((select def from cond), '{}', true), '{"kind": "required"}'::jsonb, 'not_equals waits for the answer');
select is(config.form_answer_errors((select def from cond), '{"kind": "a"}', true), '{}'::jsonb, 'kind a: why is skipped');
select is(config.form_answer_errors((select def from cond), '{"kind": "b"}', true), '{"why": "required"}'::jsonb, 'kind b: why is required');
select is(config.form_answer_errors((select def from cond), '{"kind": "a", "why": "x"}', false), '{"why": "not_shown"}'::jsonb, 'a skipped why must not be answered');
select is(config.form_answer_errors((select def from cond), '{"kind": "b", "why": "x", "size": 10, "big": true}', true), '{}'::jsonb, 'in holds: big shown');
select is(config.form_answer_errors((select def from cond), '{"kind": "b", "why": "x", "size": 5, "big": true}', false), '{"big": "not_shown"}'::jsonb, 'in does not hold');
select is(config.form_answer_errors((select def from cond), '{"kind": "a", "size": 10, "big": true}', false),
  '{"size": "not_shown", "big": "not_shown"}'::jsonb, 'a hidden controlling field hides its dependants');
select is(config.form_answer_errors((select def from cond), '{"kind": "c", "why": "x", "size": 0, "num": 1}', false), '{"num": "not_shown"}'::jsonb, 'not_equals 0 for 0');
select is(config.form_answer_errors((select def from cond), '{"kind": "c", "why": "x", "size": "10", "big": true}', false),
  '{"size": "type", "big": "not_shown"}'::jsonb, 'a text never equals a number in the list');

-- ===== Telugu gaps ==============================================================================================
select is(config.form_translation_gaps((select def from cond)), '{}'::text[], 'full Telugu: no gap');
select is(config.form_translation_gaps($j${"note_en": "N", "sections": [{"key": "s1", "title_en": "S1", "description_en": "D", "description_te": "వివరణ", "fields": [
  {"key": "f1", "type": "number", "label_en": "F1", "label_te": "ఎఫ్1", "help_en": "H", "unit_en": "kg", "unit_te": "కిలో"},
  {"key": "f2", "type": "select", "label_en": "F2", "options": [{"value": "x", "label_en": "X", "label_te": "ఎక్స్"}, {"value": "y", "label_en": "Y"}]}]},
  {"key": "s2", "title_en": "S2", "title_te": "విభాగం 2", "fields": [{"key": "f3", "type": "count", "label_en": "F3", "unit_en": "people"}]}]}$j$),
  array['note', 'sections.s1.title', 'fields.f1.help', 'fields.f2.label', 'fields.f2.options.y', 'fields.f3.label', 'fields.f3.unit'],
  'every kind of gap, in form order');

-- ===== every definition valid before the migration stays valid ==========================================================
select is((select count(*) from config.form_versions v where config.form_definition_problem(v.definition) is not null), 0::bigint,
  'every seeded definition is still valid');

-- ===== the builder's check = what the database would raise ===================================================================
select tests.authenticate_as('da_a');
select is(portal.form_check(tests.fb_dcode(tests.id('A')), (select def from cond), '{"kind": "b"}', true),
  jsonb_build_object('problem', null, 'gaps', '[]'::jsonb, 'errors', '{"why": "required"}'::jsonb), 'form_check: the answer errors of a sent form');
select is(portal.form_check(tests.fb_dcode(tests.id('A')), (select def from cond), '{"kind": "b"}', false) -> 'errors', '{}'::jsonb,
  'form_check as a draft: required answers are not needed yet');
select is(portal.form_check(tests.fb_dcode(tests.id('A')), '{"sections": []}', '{}', true) ->> 'problem', 'sections: an array of 1 to 30 sections',
  'form_check: the definition problem, in the database''s words');
select is(portal.form_check(tests.fb_dcode(tests.id('A')), jsonb_set((select def from cond), '{sections,0,title_te}', 'null'), '{}', false) -> 'gaps',
  '["sections.s1.title"]'::jsonb, 'form_check: the Telugu gaps');
select tests.authenticate_as('nobody');
select throws_ok($$select portal.form_check(tests.fb_dcode(tests.id('A')), (select def from cond), '{}', true)$$, '42501', null,
  'nobody: no check (not a member of the district)');

-- The check and the guard agree: a submission refused by the guard names the same first error.
select tests.authenticate_as('super');
select lives_ok($$insert into config.forms (key, module_key, purpose, title_en, read_permission, submit_permission)
  values ('field.parity_test', 'field', 'field_report', 'Parity', 'field.report.read', 'field.report.create')$$, 'a state test form');
select lives_ok($$insert into config.form_versions (form_key, version, status, definition) select 'field.parity_test', 1, 'published', def from cond$$,
  'published with the condition definition');
select tests.authenticate_as('crp_a');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, state)
  select v.id, tests.id('A'), tests.id('V1'), '{"kind": "b"}', 'final' from config.form_versions v where v.form_key = 'field.parity_test'$$,
  '22023', 'forms: answer why: required', 'the guard raises the error form_check reported');
select lives_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, state)
  select v.id, tests.id('A'), tests.id('V1'), '{"kind": "c", "why": "dry", "size": 20, "big": false, "num": 3.5}', 'final'
    from config.form_versions v where v.form_key = 'field.parity_test'$$, 'answers form_check accepts are accepted');

select tests.clear_authentication();
select * from finish();
rollback;
