-- Minimal form registry (DATABASE_DESIGN §7.4): the seeded sample forms, definition checks, answer checks (the same codes
-- as @serp/db/forms answerErrors), immutable published versions, who reads and writes the registry, and the database
-- refusing a submission that does not match its version. No district, mandal or role literal: tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.fm_def(p_key text)
returns jsonb language sql stable security definer set search_path = ''
as $$ select v.definition from config.form_versions v where v.form_key = p_key and v.status = 'published' order by v.version desc limit 1 $$;
create or replace function tests.fm_version(p_key text)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.form_versions v where v.form_key = p_key and v.status = 'published' order by v.version desc limit 1 $$;
create or replace function tests.fm_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

-- A compact definition with one field of every type, used for the answer checks.
create temporary table fm (def jsonb);
insert into fm values ($j${"sections": [
  {"key": "a", "title_en": "A", "fields": [
    {"key": "held", "type": "yes_no", "required": true, "label_en": "Held?"},
    {"key": "people", "type": "count", "required": true, "min": 0, "max": 100, "label_en": "People", "show_if": {"field": "held", "equals": true}},
    {"key": "amount", "type": "number", "min": 0, "max": 1000, "decimals": 2, "unit_en": "₹", "label_en": "Amount"},
    {"key": "on", "type": "date", "not_future": true, "label_en": "On"},
    {"key": "kind", "type": "select", "label_en": "Kind", "options": [{"value": "x", "label_en": "X"}, {"value": "y", "label_en": "Y"}]},
    {"key": "tags", "type": "multi_select", "min_choices": 1, "max_choices": 2, "label_en": "Tags",
     "options": [{"value": "p", "label_en": "P"}, {"value": "q", "label_en": "Q"}, {"value": "r", "label_en": "R"}]},
    {"key": "note", "type": "text", "max_length": 5, "label_en": "Note"}]}]}$j$);
grant select on fm to authenticated;

-- ===== seeded samples =============================================================================
select is((select count(*) from config.forms where is_sample), 2::bigint, 'two sample forms are seeded (OPEN_DECISIONS #240)');
select ok((select bool_and(title_en like '%(sample)%') from config.forms where is_sample), 'every sample says "(sample)" in its title');
select ok((select bool_and(title_te is not null) from config.forms where is_sample), 'and has a Telugu title');
select is((select count(*) from config.form_versions where status = 'published'), 2::bigint, 'each sample has a published version');
select is((select count(*) from config.form_versions v where config.form_definition_problem(v.definition) is not null), 0::bigint,
  'every seeded definition is valid');
select is((select purpose from config.forms where key = 'field.ifc_summary_sample'), 'ifc_consolidated', 'the IFC sample consolidates CRP reports');
select ok(not exists (
  select 1 from config.form_versions v, jsonb_array_elements(v.definition -> 'sections') s, jsonb_array_elements(s -> 'fields') f
   where f ->> 'key' ~ '(name|phone|mobile|aadhaar|aadhar|bank|account|ifsc)'), 'no field asks for names, phones, Aadhaar or bank numbers');
select ok((select bool_and(link_roles @> array['field_subject']) from inst.institution_types where deleted_at is null),
  'institution types may be named as a visit or report subject (configuration)');

-- ===== definition checks ==========================================================================
select is(config.form_definition_problem((select def from fm)), null, 'the test definition is valid');
select isnt(config.form_definition_problem('{}'), null, 'sections are required');
select isnt(config.form_definition_problem('{"sections": [], "x": 1}'), null, 'unknown top-level properties are refused');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [{"key": "f", "type": "photo", "label_en": "F"}]}]}$j$),
  null, 'an unknown field type is refused');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [{"key": "f", "type": "text", "label_en": "F"},
  {"key": "f", "type": "text", "label_en": "G"}]}]}$j$), null, 'field keys are unique');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [
  {"key": "f", "type": "text", "label_en": "F", "show_if": {"field": "g", "equals": true}}, {"key": "g", "type": "yes_no", "label_en": "G"}]}]}$j$),
  null, 'show_if refers to an earlier field');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [
  {"key": "f", "type": "select", "label_en": "F", "options": [{"value": "a", "label_en": "A"}, {"value": "a", "label_en": "B"}]}]}]}$j$),
  null, 'option values are unique');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [
  {"key": "f", "type": "text", "label_en": "F", "min": 1}]}]}$j$), null, 'a property of another type is refused');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [
  {"key": "f", "type": "count", "label_en": "F", "min": 5, "max": 1}]}]}$j$), null, 'min above max is refused');
select isnt(config.form_definition_problem($j${"sections": [{"key": "a", "title_en": "A", "fields": [
  {"key": "f", "type": "text"}]}]}$j$), null, 'a label is required');

-- ===== answer checks ==============================================================================
select is(config.form_answer_errors((select def from fm),
  '{"held": true, "people": 12, "amount": 10.5, "on": "2026-01-02", "kind": "x", "tags": ["p", "q"], "note": "ok"}', true), '{}'::jsonb,
  'complete, valid answers');
select is(config.form_answer_errors((select def from fm), '{"held": false}', true), '{}'::jsonb, 'a skipped required field is not required');
select is(config.form_answer_errors((select def from fm), '{}', true), '{"held": "required"}'::jsonb, 'a sent form needs its required answers');
select is(config.form_answer_errors((select def from fm), '{}', false), '{}'::jsonb, 'a draft does not');
select is(config.form_answer_errors((select def from fm), '{"held": true}', true), '{"people": "required"}'::jsonb, 'a shown field becomes required');
select is(config.form_answer_errors((select def from fm), '{"held": false, "people": 3}', false) ->> 'people', 'not_shown',
  'a skipped field must not be answered');
select is(config.form_answer_errors((select def from fm), '{"held": "yes"}', false) ->> 'held', 'type', 'yes/no is true or false');
select is(config.form_answer_errors((select def from fm), '{"held": true, "people": 2.5}', false) ->> 'people', 'whole_number', 'a count is whole');
select is(config.form_answer_errors((select def from fm), '{"held": true, "people": 101}', false) ->> 'people', 'max', 'above max');
select is(config.form_answer_errors((select def from fm), '{"amount": -1}', false) ->> 'amount', 'min', 'below min');
select is(config.form_answer_errors((select def from fm), '{"amount": 1.234}', false) ->> 'amount', 'decimals', 'too many decimals');
select is(config.form_answer_errors((select def from fm), '{"amount": "10"}', false) ->> 'amount', 'type', 'a number is a JSON number');
select is(config.form_answer_errors((select def from fm), '{"on": "2026-02-30"}', false) ->> 'on', 'date', 'an impossible date');
select is(config.form_answer_errors((select def from fm), '{"on": "2999-01-01"}', false) ->> 'on', 'future', 'not in the future (IST)');
select is(config.form_answer_errors((select def from fm), '{"kind": "z"}', false) ->> 'kind', 'not_option', 'a select answer is an option');
select is(config.form_answer_errors((select def from fm), '{"tags": ["p", "p"]}', false) ->> 'tags', 'duplicate', 'no repeated choice');
select is(config.form_answer_errors((select def from fm), '{"tags": ["p", "q", "r"]}', false) ->> 'tags', 'too_many', 'max_choices');
select is(config.form_answer_errors((select def from fm), '{"tags": ["s"]}', false) ->> 'tags', 'not_option', 'a choice is an option');
select is(config.form_answer_errors((select def from fm), '{"note": "toolong"}', false) ->> 'note', 'too_long', 'max_length');
select is(config.form_answer_errors((select def from fm), '{"note": "   "}', false) ->> 'note', 'empty', 'a text answer is not blank');
select is(config.form_answer_errors((select def from fm), '{"surname": "x"}', false) ->> 'surname', 'unknown_field', 'no answer outside the form');

-- ===== who reads and writes the registry ==========================================================
select tests.authenticate_as('crp_a');
select is((select count(*) from config.forms), 2::bigint, 'CRP A: members read the forms');
select is((select count(*) from config.form_versions), 2::bigint, 'and their versions');
select is((select count(*) from portal.field_forms(tests.fm_dcode(tests.id('A')))), 2::bigint, 'the form chooser offers both');
select ok((select bool_and(can_submit) from portal.field_forms(tests.fm_dcode(tests.id('A')))), 'CRP A: may fill them in');
select throws_ok($$insert into config.forms (key, module_key, purpose, title_en, read_permission, submit_permission)
  values ('field.mine', 'field', 'field_report', 'Mine', 'field.report.read', 'field.report.create')$$, '42501', null, 'CRP A: cannot add a form');
select tests.authenticate_as('dpm_a');
select ok(not (select bool_or(can_submit) from portal.field_forms(tests.fm_dcode(tests.id('A')))), 'DPM A: reads but does not fill in field reports');
select is((select count(*) from (select 1 from config.form_versions) x), 2::bigint, 'DPM A: reads the versions');
select tests.authenticate_as('state');
select throws_ok($$insert into config.form_versions (form_key, version, definition) select 'field.visit_note_sample', 2, def from fm$$, '42501', null,
  'State Admin: no config.form.manage, so no new version');
select tests.authenticate_as('nobody');
select is((select count(*) from config.forms), 0::bigint, 'a user without an assignment reads no forms');

-- ===== versions: draft -> published (immutable) -> retired =========================================
select tests.authenticate_as('super');
select lives_ok($$insert into config.forms (key, module_key, purpose, title_en, read_permission, submit_permission, is_sample)
  values ('field.test_form', 'field', 'field_report', 'Test form (sample)', 'field.report.read', 'field.report.create', true)$$, 'Super Admin adds a form');
select throws_ok($$insert into config.form_versions (form_key, version, definition) values ('field.test_form', 1, '{"sections": []}')$$, '22023', null,
  'an invalid definition is refused');
select lives_ok($$insert into config.form_versions (form_key, version, definition) select 'field.test_form', 1, def from fm$$, 'a draft version');
select lives_ok($$update config.form_versions set definition = definition where form_key = 'field.test_form'$$, 'a draft may change');
select tests.remember('TV', (select id from config.form_versions where form_key = 'field.test_form' and version = 1));
select tests.authenticate_as('crp_a');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers) values (tests.id('TV'), tests.id('A'), tests.id('V1'), '{}')$$,
  '22023', 'forms: only a published form version can be filled in', 'a draft version cannot be filled in');
select tests.authenticate_as('super');
select lives_ok($$update config.form_versions set status = 'published' where id = tests.id('TV')$$, 'publish');
select isnt((select published_at from config.form_versions where id = tests.id('TV')), null, 'published_at is stamped');
select throws_ok($$update config.form_versions set definition = '{"sections": [{"key": "b", "title_en": "B", "fields": [{"key": "z", "type": "text", "label_en": "Z"}]}]}'
  where id = tests.id('TV')$$, '42501', 'forms: a published version is never changed; make a new version', 'a published version is immutable');
select throws_ok($$update config.form_versions set status = 'draft' where id = tests.id('TV')$$, '22023', null, 'and never goes back to draft');

-- ===== the database refuses answers that do not match the version ==================================
select tests.authenticate_as('crp_a');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, state)
  values (tests.id('TV'), tests.id('A'), tests.id('V1'), '{"held": true}', 'final')$$, '22023', 'forms: answer people: required',
  'a sent submission with a missing answer is refused');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  values (tests.id('TV'), tests.id('A'), tests.id('V1'), '{"amount": "lots"}')$$, '22023', 'forms: answer amount: type',
  'a draft with a wrong type is refused');
select lives_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, client_uuid)
  values (tests.id('TV'), tests.id('A'), tests.id('V1'), '{"held": false}', '00000000-0000-4000-8000-000000000260')$$, 'CRP A: a draft');
select tests.remember('SUB', (select id from data.form_submissions where client_uuid = '00000000-0000-4000-8000-000000000260'));
select is((select form_key from data.form_submissions where id = tests.id('SUB')), 'field.test_form', 'form key copied from the version');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, client_uuid)
  values (tests.id('TV'), tests.id('A'), tests.id('V1'), '{}', '00000000-0000-4000-8000-000000000260')$$, '23505', null, 'client_uuid is unique');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  values (tests.id('TV'), tests.id('A'), tests.id('V2'), '{}')$$, '42501', null, 'CRP A: not at a village outside their scope (RLS)');
select lives_ok($$update data.form_submissions set answers = '{"held": true, "people": 4}', state = 'final' where id = tests.id('SUB')$$, 'send it');
select isnt((select finalized_at from data.form_submissions where id = tests.id('SUB')), null, 'finalized_at stamped');
select throws_ok($$update data.form_submissions set answers = '{"held": false}' where id = tests.id('SUB')$$, '42501', null,
  'a sent submission is never changed');
select tests.authenticate_as('apm_a');
select is((select count(*) from data.form_submissions where id = tests.id('SUB')), 1::bigint, 'APM A (field.report.read over M1) reads it');
select lives_ok($q$update data.form_submissions set answers = '{}' where id = tests.id('SUB')$q$, 'an update by someone else touches no row');
select is((select answers ->> 'people' from data.form_submissions where id = tests.id('SUB')), '4', 'but the answers are unchanged (RLS)');
select tests.authenticate_as('pd_b');
select is((select count(*) from data.form_submissions where id = tests.id('SUB')), 0::bigint, 'PD B: another district''s answers are invisible');

select tests.authenticate_as('super');
select lives_ok($$update config.form_versions set status = 'retired' where id = tests.id('TV')$$, 'retire the version');
select isnt((select retired_at from config.form_versions where id = tests.id('TV')), null, 'retired_at stamped');
select throws_ok($$update config.form_versions set status = 'published' where id = tests.id('TV')$$, '22023', null, 'a retired version stays retired');
select is((select count(*) from data.form_submissions where id = tests.id('SUB')), 1::bigint, 'its old submissions stay');

select tests.clear_authentication();
select * from finish();
rollback;
