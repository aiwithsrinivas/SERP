-- Import of CHC centres and equipment (DATABASE_DESIGN §9.1.1, §14.4.1): stage (place, managing institution by official
-- code, dates, in-file duplicates), matching by name inside the mandal / by registration number, conflicts decided
-- explicitly, stale matches, commit with the module's write rights, rollback only while untouched. No literals.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.gname(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.name_en from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.xupload(p_district uuid, p_template text, p_headers jsonb, p_rows jsonb)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'chc.xlsx', 'xlsx', repeat('ef', 32), 2048, 'Sheet1',
                                p_headers::text, p_rows::text)
$$;
create or replace function tests.xmap(p_district uuid, p_batch uuid, p_mapping jsonb)
returns jsonb language sql volatile set search_path = ''
as $$ select portal.exchange_map(tests.dcode(p_district), p_batch, p_mapping::text) $$;
create or replace function tests.xaction(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select r.action from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.xerrors(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select string_agg(e ->> 'column' || ':' || (e ->> 'code'), ',' order by e ->> 'column')
        from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r, jsonb_array_elements(r.errors) e where r.row_no = p_row_no $$;
create or replace function tests.xrowid(p_district uuid, p_batch uuid, p_row_no integer)
returns uuid language sql stable set search_path = ''
as $$ select r.id from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.centre(p_name text)
returns chc.centres language sql stable security definer set search_path = ''
as $$ select c.* from chc.centres c where c.name_en = p_name order by c.created_at desc limit 1 $$;
create or replace function tests.equipment(p_label text)
returns chc.equipment language sql stable security definer set search_path = ''
as $$ select e.* from chc.equipment e where e.label = p_label order by e.created_at desc limit 1 $$;
grant execute on all functions in schema tests to authenticated, anon;

-- A DPM who also holds the PD's commit right: exchange.import.commit plus the CHC write rights.
select tests.create_user('dpmpd');
select tests.assign('dpmpd', 'dpm', tests.id('A'));
select tests.assign('dpmpd', 'project_director', tests.id('A'));

select tests.create_user('mod_a'); select tests.assign('mod_a', 'module_admin', tests.id('A')); -- uploads but cannot commit (the DPM may commit since OPEN_DECISIONS #281)
select tests.authenticate_as('mod_a');
select tests.remember('FPO', (select saved_id from portal.inst_save(tests.dcode(tests.id('A')), null, null, 'fpo', tests.id('M1'), 'FPO-C1', 'Import Test FPO',
                                                                  null, null, 'active', null, null)));
select tests.clear_authentication();
insert into chc.centres (district_id, geo_unit_id, name_en, status) values (tests.id('A'), tests.id('M1'), 'Old CHC', 'operational');

-- ===== centres: stage ===========================================================================
select tests.authenticate_as('mod_a');
select tests.remember('C1', tests.xupload(tests.id('A'), 'chc.centre',
  '["Centre","Mandal","Village","Kind","FPO code","Opened","Committee","Status","Notes"]',
  jsonb_build_array(
    jsonb_build_array('New CHC', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', 'fpo-c1', '01/04/2025', '5', 'Proposed', ''),
    jsonb_build_array('old  chc.', upper(tests.gname(tests.id('M1'))), '', '', '', '', '', '', 'Shed repaired'),
    jsonb_build_array('Old CHC', tests.gname(tests.id('M1')), '', '', '', '', '', 'closed', ''),
    jsonb_build_array('Lost CHC', 'No such mandal', '', '', '', '', '', '', ''),
    jsonb_build_array('Code CHC', tests.gname(tests.id('M1')), '', '', 'NOPE-1', '', '', '', ''),
    jsonb_build_array('Future CHC', tests.gname(tests.id('M1')), '', '', '', to_char(current_date + 5, 'DD/MM/YYYY'), '', '', ''),
    jsonb_build_array('Kind CHC', tests.gname(tests.id('M1')), '', 'vo', 'FPO-C1', '', '', '', ''),
    jsonb_build_array('Far CHC', tests.gname(tests.id('M1')), tests.gname(tests.id('V2')), '', '', '', '', '', ''))));
select is(tests.xmap(tests.id('A'), tests.id('C1'), '{"name_en":"Centre","mandal":"Mandal","village":"Village","managed_by_kind":"Kind","managed_by_code":"FPO code","opened_on":"Opened","committee_size":"Committee","status":"Status","notes":"Notes"}') ->> 'insert',
  '1', 'Module Admin A validates the centres file: one new centre');
select is(tests.xaction(tests.id('A'), tests.id('C1'), 1), 'insert', 'a new centre with its FPO by official code (case-insensitive)');
select is((select x.mapped ->> '_managed_by_kind' from exchange.import_rows x where x.batch_id = tests.id('C1') and x.row_no = 1), 'fpo',
  'the kind is taken from the institution''s type');
select is(tests.xaction(tests.id('A'), tests.id('C1'), 2), 'update', 'the same name in the mandal (case, spaces, dots ignored) fills an empty field');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 3), 'name_en:duplicate_in_file', 'a second row for the same centre is an error');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 4), 'mandal:mandal_not_found', 'an unknown mandal is an error');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 5), 'managed_by_code:institution_not_found', 'an unknown institution code is an error');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 6), 'opened_on:future', 'an opening date in the future is an error');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 7), 'managed_by_kind:kind_mismatch', 'a kind that contradicts the institution is an error');
select is(tests.xerrors(tests.id('A'), tests.id('C1'), 8), 'village:village_not_found', 'a village of another mandal is not found (never guessed)');

-- ===== centres: commit needs exchange.import.commit AND the CHC write rights =======================
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C1'))$$, '42501', null, 'Module Admin A cannot commit (no exchange.import.commit)');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C1'))$$, '42501', null,
  'PD A cannot commit CHC rows: exchange.import.commit without chc.centre.create');
select throws_ok($$select chc.exchange_commit(tests.id('C1'))$$, '42501', null, '... not even by calling the target function directly');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C1')), '{"inserted": 1, "updated": 1, "skipped": 6}'::jsonb,
  'a committer with both rights commits: 1 inserted, 1 updated, 6 skipped');
select is((tests.centre('New CHC')).source_system, 'district_register', 'the new centre records its source');
select is((tests.centre('New CHC')).import_batch_id, tests.id('C1'), '... and its batch');
select is((tests.centre('New CHC')).trust_level, 'reported'::core.trust_level, '... and starts reported');
select is((tests.centre('New CHC')).geo_unit_id, tests.id('V1'), '... in the village of the file');
select is((tests.centre('New CHC')).managed_by_institution_id, tests.id('FPO'), '... managed by the FPO');
select is((tests.centre('New CHC')).status, 'proposed', '... with the status of the file');
select is((tests.centre('New CHC')).created_by, tests.uid('dpmpd'), 'the committer is the recorded author (they cannot verify it)');
select is((tests.centre('Old CHC')).notes, 'Shed repaired', 'the empty notes of the existing centre are filled');

-- ===== conflicts, stale matches ================================================================
select tests.authenticate_as('mod_a');
select tests.remember('C2', tests.xupload(tests.id('A'), 'chc.centre', '["Centre","Mandal","Status"]',
  jsonb_build_array(jsonb_build_array('Old CHC', tests.gname(tests.id('M1')), 'not operational'))));
select is(tests.xmap(tests.id('A'), tests.id('C2'), '{"name_en":"Centre","mandal":"Mandal","status":"Status"}') ->> 'conflict', '1',
  'replacing the status of an existing centre is a conflict');
select tests.authenticate_as('dpmpd');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C2'))$$, '22023', null, 'an undecided conflict stops the commit');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('C2'), tests.xrowid(tests.id('A'), tests.id('C2'), 1), 'update'), 1, 'decide: use the file');
select tests.clear_authentication();
update chc.centres set committee_size = 7 where id = (tests.centre('Old CHC')).id;
select tests.authenticate_as('dpmpd');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C2'))$$, '40001', null,
  'the centre changed after validation: the commit refuses');
select tests.authenticate_as('mod_a');
select is(tests.xmap(tests.id('A'), tests.id('C2'), '{"name_en":"Centre","mandal":"Mandal","status":"Status"}') ->> 'conflict', '1', 'validated again');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('C2'), tests.xrowid(tests.id('A'), tests.id('C2'), 1), 'update'), 1, 'decided again');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C2')) ->> 'updated', '1', 'committed');
select is((tests.centre('Old CHC')).status, 'not_operational', 'the decided value is written');
select is((tests.centre('Old CHC')).committee_size, 7::smallint, 'the other change is kept');

-- ===== equipment ===============================================================================
select tests.authenticate_as('mod_a');
select tests.remember('E1', tests.xupload(tests.id('A'), 'chc.equipment', '["CHC","Mandal","Type","Label","Reg no","Value","Working","Reason"]',
  jsonb_build_array(
    jsonb_build_array('new chc', tests.gname(tests.id('M1')), 'Tractor', 'Tractor 1', 'AP-01', '6,50,000', 'yes', ''),
    jsonb_build_array('New CHC', tests.gname(tests.id('M1')), 'power weeder', 'Weeder 1', '', '', 'no', ''),
    jsonb_build_array('Ghost CHC', tests.gname(tests.id('M1')), 'tractor', 'Tractor 9', '', '', '', ''),
    jsonb_build_array('New CHC', tests.gname(tests.id('M1')), 'trolley', 'Trolley 1', '', '', '', ''),
    jsonb_build_array('New CHC', tests.gname(tests.id('M1')), 'sprayer', 'Sprayer 1', '', '', 'yes', 'no_driver'),
    jsonb_build_array('New CHC', tests.gname(tests.id('M1')), 'sprayer', 'Sprayer 2', '', '', '', 'repair pending'))));
select is(tests.xmap(tests.id('A'), tests.id('E1'), '{"centre_name":"CHC","mandal":"Mandal","equipment_type":"Type","label":"Label","registration_no":"Reg no","purchase_value":"Value","working":"Working","not_working_reason":"Reason"}') ->> 'insert',
  '2', 'two implements to add');
select is(tests.xerrors(tests.id('A'), tests.id('E1'), 2), 'not_working_reason:reason_required', 'not working needs a reason');
select is(tests.xerrors(tests.id('A'), tests.id('E1'), 3), 'centre_name:centre_not_found', 'an unknown centre is an error (import centres first)');
select is(tests.xerrors(tests.id('A'), tests.id('E1'), 4), 'equipment_type:choice', 'a type outside the vocabulary is an error');
select is(tests.xerrors(tests.id('A'), tests.id('E1'), 5), 'not_working_reason:reason_not_allowed', 'working with a reason is an error');
select is(tests.xaction(tests.id('A'), tests.id('E1'), 6), 'insert', 'a reason alone means not working');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('E1')) ->> 'inserted', '2', 'equipment committed');
select is((tests.equipment('Tractor 1')).purchase_value, 650000.00::numeric(14, 2), 'Indian grouping is read');
select is((tests.equipment('Tractor 1')).centre_id, (tests.centre('New CHC')).id, 'on the centre found by name');
select is((tests.equipment('Sprayer 2')).is_working, false, 'the implement with a reason is not working');
select is((tests.equipment('Sprayer 2')).not_working_reason, 'repair_pending', '... with the reason as a code');

select tests.authenticate_as('mod_a');
select tests.remember('E2', tests.xupload(tests.id('A'), 'chc.equipment', '["CHC","Mandal","Type","Label","Reg no","Make"]',
  jsonb_build_array(jsonb_build_array('New CHC', tests.gname(tests.id('M1')), 'tractor', 'Tractor One', 'ap-01', 'Example make'))));
select is(tests.xmap(tests.id('A'), tests.id('E2'), '{"centre_name":"CHC","mandal":"Mandal","equipment_type":"Type","label":"Label","registration_no":"Reg no","make":"Make"}') ->> 'conflict',
  '1', 'the same registration number with another label is a conflict');
select is((select x.match_kind from exchange.import_rows x where x.batch_id = tests.id('E2')), 'official_code', 'matched by registration number');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('E2'), null, 'skip'), 1, 'keep the record');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('E2')) ->> 'skipped', '1', 'nothing written');
select is((tests.equipment('Tractor 1')).make, null, 'the skipped row changed nothing');

-- ===== rollback only while untouched ============================================================
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('C1'), 'Wrong file')$$, '55000', null,
  'equipment now refers to a centre of the batch: no rollback');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('E1'), 'Wrong file') ->> 'reverted', '2', 'the equipment batch rolls back');
select ok((tests.equipment('Tractor 1')).deleted_at is not null, 'its implements are removed (soft delete)');
select tests.clear_authentication();
update chc.centres set name_te = 'మార్పు' where id = (tests.centre('Old CHC')).id;
select tests.authenticate_as('dpmpd');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('C2'), 'Wrong file')$$, '55000', null,
  'the centre was changed after the import: no rollback');
select tests.clear_authentication();
update chc.centres set notes = 'Shed repaired' where id = (tests.centre('Old CHC')).id;
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('C1'), 'Wrong file')$$, '42501', null,
  'PD A cannot roll back CHC rows (no CHC write right)');
select tests.authenticate_as('apm_a');
select throws_ok($$select chc.exchange_stage(tests.id('C1'))$$, '42501', null, 'APM A cannot run the stage function');
select throws_ok($$select chc.exchange_rollback(tests.id('C1'))$$, '42501', null, 'APM A cannot run the rollback function');
select tests.authenticate_as('pd_b');
select throws_ok($$select chc.exchange_commit(tests.id('C2'))$$, '42501', null, 'PD B cannot touch a batch of district A');

-- A fresh batch that nothing touched rolls back cleanly.
select tests.authenticate_as('mod_a');
select tests.remember('C3', tests.xupload(tests.id('A'), 'chc.centre', '["Centre","Mandal"]',
  jsonb_build_array(jsonb_build_array('Short-lived CHC', tests.gname(tests.id('M2'))))));
select is(tests.xmap(tests.id('A'), tests.id('C3'), '{"name_en":"Centre","mandal":"Mandal"}') ->> 'insert', '1', 'one more centre');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('C3')) ->> 'inserted', '1', 'committed');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('C3'), 'Test') ->> 'reverted', '1', 'and rolled back');
select ok((tests.centre('Short-lived CHC')).deleted_at is not null, 'the centre is removed');
select is((select b.status from exchange.import_batches b where b.id = tests.id('C3')), 'rolled_back', 'the batch is rolled back');
select tests.authenticate_as('mod_a');
select is((select count(*) from portal.chc_centres(tests.dcode(tests.id('A')), null) c where c.name_en = 'Short-lived CHC'), 0::bigint,
  'the register no longer lists it');

select * from finish();
rollback;
