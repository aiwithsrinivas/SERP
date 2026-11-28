-- Form builder versions (DATABASE_DESIGN §7.4.1): drafts editable and checked on save, one open draft, published versions
-- immutable, Telugu needed to publish, a newer version supersedes (the older one still accepts sends until retired), retire,
-- discard, switch a form off, and the impact rule for answered fields. Through the portal.form_* functions as the District
-- Admin of A. No district, mandal or role literal: tests.setup_cast.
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
create or replace function tests.fb_v(p_version integer)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.form_versions v where v.form_key = 'field.' || config.form_district_segment(tests.id('A')) || '.monthly'
        and v.version = p_version $$;
create or replace function tests.fb_rv(p_version integer)
returns integer language sql stable security definer set search_path = ''
as $$ select v.row_version from config.form_versions v where v.id = tests.fb_v(p_version) $$;
create or replace function tests.fb_status(p_version integer)
returns text language sql stable security definer set search_path = ''
as $$ select v.status || case when v.deleted_at is not null then ' (discarded)' else '' end from config.form_versions v where v.id = tests.fb_v(p_version) $$;
create or replace function tests.fb_key()
returns text language sql stable security definer set search_path = ''
as $$ select 'field.' || config.form_district_segment(tests.id('A')) || '.monthly' $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.authenticate_as('da_a');
select is(portal.form_save(tests.fb_dcode(tests.id('A')), null, null, 'district', 'monthly', 'field_report', 'Monthly visit', 'నెలవారీ సందర్శన',
  'Our own monthly visit form.', null, 'field.report.read', 'field.report.create', tests.fb_def()), tests.fb_key(),
  'create: the key is <module>.<district>.<name>');
select is(tests.fb_status(1), 'draft', 'version 1 starts as a draft');
select throws_ok($$select portal.form_new_version(tests.fb_dcode(tests.id('A')), tests.fb_key(), null)$$, '22023', 'forms: a draft is already open',
  'one open draft per form');

-- ===== drafts: checked on save ======================================================================
select throws_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), '{"sections": []}', null)$$, '22023',
  'forms: sections: an array of 1 to 30 sections', 'an invalid definition is refused with its problem');
select throws_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1),
  '{"sections": [{"key": "a", "title_en": "A", "fields": [{"key": "d", "type": "text", "label_en": "D", "show_if": {"field": "zz", "in": ["x"]}}]}]}', null)$$,
  '22023', null, 'a condition on an unknown field is refused');
select lives_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1),
  jsonb_set(tests.fb_def(), '{sections,0,fields,1,label_te}', 'null'), 'first draft')$$, 'a draft may have Telugu gaps');
select throws_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1) - 1, tests.fb_def(), null)$$,
  '40001', null, 'a stale row_version is refused (someone else saved first)');
select throws_ok($$select portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), false)$$, '22023',
  'forms: telugu missing: fields.people.label', 'publishing needs every Telugu text');
select lives_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), tests.fb_def(), 'first draft')$$,
  'the Telugu is added');
select throws_ok($$select portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1) + 5, false)$$, '40001', null,
  'publish with a stale row_version is refused');
select is((portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), false) ->> 'version')::integer, 1, 'version 1 is published');
select is(tests.fb_status(1), 'published', 'its status');

-- ===== published versions are immutable ==============================================================
select throws_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), tests.fb_def(), null)$$, '42501',
  'forms: a published version is never changed; make a new version', 'the portal refuses to change a published version');
select throws_ok($$update config.form_versions set definition = jsonb_set(definition, '{sections,0,title_en}', '"Changed"') where id = tests.fb_v(1)$$,
  '42501', null, 'so does the table guard');
select throws_ok($$update config.form_versions set status = 'draft' where id = tests.fb_v(1)$$, '22023', null, 'it never goes back to draft');
select throws_ok($$select portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1), false)$$, '22023',
  'forms: only a draft is published', 'and is not published twice');

-- ===== the field app and portal pick it up ============================================================
select tests.authenticate_as('crp_a');
select is((select version from portal.field_forms(tests.fb_dcode(tests.id('A'))) where form_key = tests.fb_key()), 1, 'the chooser offers version 1');
select lives_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers, state)
  values (tests.fb_v(1), tests.id('A'), tests.id('V1'), '{"held": true, "people": 7}', 'final')$$, 'CRP A sends answers against version 1');

-- ===== a new version: copied, discarded, numbered on ===================================================
select tests.authenticate_as('da_a');
select lives_ok($$select portal.form_new_version(tests.fb_dcode(tests.id('A')), tests.fb_key(), 'try')$$, 'a new draft');
select is(tests.fb_status(2), 'draft', 'version 2 is a draft');
select is((select definition from config.form_versions where id = tests.fb_v(2)), tests.fb_def(), 'copied from the newest version');
select lives_ok($$select portal.form_discard_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(2), tests.fb_rv(2))$$, 'discard it');
select is(tests.fb_status(2), 'draft (discarded)', 'version 2 is discarded');
select throws_ok($$select portal.form_discard_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1))$$, '22023',
  'forms: only a draft is discarded', 'a published version is never discarded');
select throws_ok($$select portal.form_discard_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(2), tests.fb_rv(2))$$, 'P0002', null,
  'a discarded draft is gone from view');
select lives_ok($$select portal.form_new_version(tests.fb_dcode(tests.id('A')), tests.fb_key(), 'remove people')$$, 'another draft');
select is(tests.fb_status(3), 'draft', 'numbered 3 (a discarded number is not reused)');

-- ===== impact: an answered field removed needs a confirmation ===========================================
select lives_ok($$select portal.form_save_draft(tests.fb_dcode(tests.id('A')), tests.fb_v(3), tests.fb_rv(3),
  tests.fb_def() #- '{sections,0,fields,1}', 'remove people')$$, 'the draft drops the answered question "people"');
select throws_ok($$select portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(3), tests.fb_rv(3), false)$$, '22023',
  'forms: confirm removed fields: people', 'publishing it needs a confirmation (people has answers)');
select is(portal.form_publish(tests.fb_dcode(tests.id('A')), tests.fb_v(3), tests.fb_rv(3), true) -> 'removed', '["people"]'::jsonb,
  'confirmed: version 3 is published and the removed field is reported');
select is(tests.fb_status(1), 'published', 'version 1 is superseded, not retired');
select is((select answers from data.form_submissions where form_version_id = tests.fb_v(1)), '{"held": true, "people": 7}'::jsonb,
  'the answers stay with their version');
select tests.authenticate_as('crp_a');
select is((select version from portal.field_forms(tests.fb_dcode(tests.id('A'))) where form_key = tests.fb_key()), 3, 'the chooser now offers version 3');
select lives_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  values (tests.fb_v(1), tests.id('A'), tests.id('V1'), '{"held": false}')$$, 'a phone still holding version 1 can still send against it');

-- ===== retire ===========================================================================================
select tests.authenticate_as('da_a');
select throws_ok($$select portal.form_retire(tests.fb_dcode(tests.id('A')), tests.fb_v(3) , tests.fb_rv(3) + 9)$$, '40001', null, 'retire: stale row_version');
select lives_ok($$select portal.form_retire(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1))$$, 'retire version 1');
select is(tests.fb_status(1), 'retired', 'version 1 is retired');
select throws_ok($$select portal.form_retire(tests.fb_dcode(tests.id('A')), tests.fb_v(1), tests.fb_rv(1))$$, '22023', null, 'only a published version is retired');
select tests.authenticate_as('crp_a');
select throws_ok($$insert into data.form_submissions (form_version_id, district_id, geo_unit_id, answers)
  values (tests.fb_v(1), tests.id('A'), tests.id('V1'), '{"held": false}')$$, '22023', 'forms: only a published form version can be filled in',
  'no new submission against a retired version');

-- ===== switch the form off and on; header ===================================================================
select tests.authenticate_as('da_a');
select lives_ok($$select portal.form_set_active(tests.fb_dcode(tests.id('A')), tests.fb_key(),
  (select row_version from config.forms where key = tests.fb_key()), false)$$, 'switch the form off');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.field_forms(tests.fb_dcode(tests.id('A'))) where form_key = tests.fb_key()), 0::bigint, 'an inactive form is not offered');
select tests.authenticate_as('da_a');
select lives_ok($$select portal.form_set_active(tests.fb_dcode(tests.id('A')), tests.fb_key(),
  (select row_version from config.forms where key = tests.fb_key()), true)$$, 'and on again');
select lives_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), tests.fb_key(), (select row_version from config.forms where key = tests.fb_key()),
  null, null, null, 'Monthly visit (new title)', 'నెలవారీ సందర్శన', null, null, null, null, null)$$, 'change the title');
select is((select title_en from config.forms where key = tests.fb_key()), 'Monthly visit (new title)', 'the title changed');
select throws_ok($$select portal.form_save(tests.fb_dcode(tests.id('A')), tests.fb_key(), 1, null, null, null, 'Stale', null, null, null, null, null, null)$$,
  '40001', null, 'a stale header save is refused');

-- ===== the record page ======================================================================================
select is(jsonb_array_length(portal.form_get(tests.fb_dcode(tests.id('A')), tests.fb_key()) -> 'versions'), 2, 'form_get lists the 2 versions in view (discarded hidden)');
select is((portal.form_get(tests.fb_dcode(tests.id('A')), tests.fb_key()) -> 'versions' -> 0 ->> 'version')::integer, 3, 'newest first');
select is((portal.form_get(tests.fb_dcode(tests.id('A')), tests.fb_key()) ->> 'submissions')::integer, 2, 'two submissions in A');
select is((portal.form_get(tests.fb_dcode(tests.id('A')), tests.fb_key()) -> 'answers' ->> 'people')::integer, 1, 'one of them answered people');
select is((portal.form_get(tests.fb_dcode(tests.id('A')), tests.fb_key()) -> 'versions' -> 1 ->> 'submissions')::integer, 2,
  'both against version 1');
select is((select submissions from portal.form_list(tests.fb_dcode(tests.id('A'))) where key = tests.fb_key()), 2, 'the list shows 2 submissions');
select is((select published_version from portal.form_list(tests.fb_dcode(tests.id('A'))) where key = tests.fb_key()), 3, 'and published version 3');

select tests.clear_authentication();
select * from finish();
rollback;
