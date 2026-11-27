-- Import of women-entrepreneur units (DATABASE_DESIGN §9.1.1, §14.1.2; OPEN_DECISIONS #108): the SHG by official code or
-- name + village, sector of the project type, the stage reached written as ONE accepted import event per step with its own
-- date, stage rules (in order, never back, dates required), matching by unit code / SHG + sector + activity, commit with the
-- unit write rights, rollback while untouched (a recorded move back). No member name or personal data. No literals.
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
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'entrepreneurs.xlsx', 'xlsx', repeat('12', 32), 4096, 'Sheet1',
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
create or replace function tests.xtarget(p_batch uuid, p_row_no integer)
returns uuid language sql stable security definer set search_path = ''
as $$ select x.target_id from exchange.import_rows x where x.batch_id = p_batch and x.row_no = p_row_no $$;
create or replace function tests.unit(p_id uuid)
returns proj.units language sql stable security definer set search_path = ''
as $$ select u.* from proj.units u where u.id = p_id $$;
create or replace function tests.events(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select string_agg(format('%s@%s', e.to_stage, ((e.occurred_at at time zone 'Asia/Kolkata')::date - (now() at time zone 'Asia/Kolkata')::date)), ',' order by e.occurred_at, e.created_at)
        from proj.events e where e.unit_id = p_unit $$;
create or replace function tests.d(p_days integer)
returns text language sql stable set search_path = ''
as $$ select to_char((now() at time zone 'Asia/Kolkata')::date + p_days, 'DD/MM/YYYY') $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.create_user('dpmpd');
select tests.assign('dpmpd', 'dpm', tests.id('A'));
select tests.assign('dpmpd', 'project_director', tests.id('A'));

select tests.authenticate_as('dpm_a');
select tests.remember('SHG1', (select saved_id from portal.inst_save(tests.dcode(tests.id('A')), null, null, 'shg', tests.id('V1'), 'SHG-E1', 'Coded Group',
                                                                   null, null, 'active', null, null)));
select tests.remember('SHG2', (select saved_id from portal.inst_save(tests.dcode(tests.id('A')), null, null, 'shg', tests.id('V1'), null, 'Name Group',
                                                                   null, null, 'active', null, null)));
select tests.clear_authentication();
insert into proj.projects (district_id, geo_unit_id, project_type_id, name_en, start_date)
select tests.id('A'), tests.id('DA'), t.id, 'Test entrepreneurs project', (now() at time zone 'Asia/Kolkata')::date - 60
  from proj.project_types t where t.code = 'ent.women_entrepreneurs' and t.status = 'published' order by t.version desc limit 1;
select tests.remember('PRJ', (select p.id from proj.projects p where p.name_en = 'Test entrepreneurs project'));

-- ===== stage ====================================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('U1', tests.xupload(tests.id('A'), 'proj.women_entrepreneur',
  '["SHG code","SHG name","Mandal","Village","Sector","Activity","Stage","Credit sanctioned on","Grounded on","Identified on","Credit"]',
  jsonb_build_array(
    jsonb_build_array('shg-e1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'Livestock', 'Dairy unit', 'Grounded', tests.d(-20), tests.d(-10), tests.d(-30), '50,000'),
    jsonb_build_array('', 'name group', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'services', 'Tailoring', '', tests.d(-5), '', '', ''),
    jsonb_build_array('', 'Name Group', tests.gname(tests.id('M1')), '', 'trading', 'Shop', '', '', '', '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'Boats', 'Fishing', '', '', '', '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Goat', 'grounded', tests.d(-5), '', '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Poultry', 'Credit sanctioned', '', tests.d(-2), '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Sheep', 'Grounded', tests.d(-5), tests.d(-8), '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Bees', 'Dropped', '', '', '', ''),
    jsonb_build_array('NOPE-1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Pigs', '', '', '', '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Ducks', '', '', tests.d(-3), '', ''),
    jsonb_build_array('SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Future', '', tests.d(3), '', '', ''))));
select is(tests.xmap(tests.id('A'), tests.id('U1'), '{"shg_code":"SHG code","shg_name":"SHG name","mandal":"Mandal","village":"Village","sector":"Sector","activity_en":"Activity","stage":"Stage","credit_sanctioned_on":"Credit sanctioned on","grounded_on":"Grounded on","start_date":"Identified on","credit_amount":"Credit"}') ->> 'insert',
  '3', 'three new enterprises');
select is(tests.xaction(tests.id('A'), tests.id('U1'), 1), 'insert', 'SHG by official code; sector by name; grounded with its dates');
select is((select jsonb_array_length(x.mapped -> '_steps') from exchange.import_rows x where x.batch_id = tests.id('U1') and x.row_no = 1), 2,
  'two steps after the first stage');
select is(tests.xaction(tests.id('A'), tests.id('U1'), 2), 'insert', 'SHG by name in its village; the furthest dated step is the stage');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 3), 'village:shg_needs_village', 'an SHG is never found by name alone');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 4), 'sector:sector_not_found', 'a sector outside the project type is an error');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 5), 'grounded_on:stage_date_required', 'the stage reached needs its date');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 6), 'credit_sanctioned_on:stage_date_required,grounded_on:stage_date_beyond',
  'a date after the stage reached, and the reached stage without a date, are errors');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 7), 'grounded_on:stage_order', 'steps are dated in order');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 8), 'stage:stage_not_importable', 'an exception stage is not imported');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 9), 'shg_code:shg_not_found', 'an unknown SHG code is an error');
select is(tests.xaction(tests.id('A'), tests.id('U1'), 10), 'insert', 'a later date alone also dates the earlier step');
select is(tests.xerrors(tests.id('A'), tests.id('U1'), 11), 'credit_sanctioned_on:future', 'a step in the future is an error');

-- ===== commit ===================================================================================
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('U1'))$$, '42501', null,
  'PD A cannot commit units (no proj.unit.create)');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('U1')), '{"inserted": 3, "updated": 0, "skipped": 8}'::jsonb, 'three units written');
select tests.remember('UN1', tests.xtarget(tests.id('U1'), 1));
select tests.remember('UN2', tests.xtarget(tests.id('U1'), 2));
select is((tests.unit(tests.id('UN1'))).stage_code, 'grounded', 'the first unit is grounded');
select is((tests.unit(tests.id('UN1'))).canonical_status, 'grounded', '... canonical grounded (counted)');
select is((tests.unit(tests.id('UN1'))).start_date, (now() at time zone 'Asia/Kolkata')::date - 30, '... identified on its date');
select is((tests.unit(tests.id('UN1'))).credit_amount, 50000.00::numeric(14, 2), '... with its credit');
select ok((tests.unit(tests.id('UN1'))).code like 'UNT-%', '... and a generated unit code');
select is((tests.unit(tests.id('UN1'))).created_by, tests.uid('dpmpd'), 'the committer is the author of the unit');
select is(tests.events(tests.id('UN1')), 'credit_sanctioned@-20,grounded@-10', 'one event per step, each with its own date');
select is((select count(*) from proj.events e where e.unit_id = tests.id('UN1') and e.actor_type = 'import' and e.source = 'import'
            and e.review_state = 'auto_accepted' and e.import_batch_id = tests.id('U1') and e.created_by is null), 2::bigint,
  'the events are accepted system import events of the batch');
select is((select count(*) from proj.links k where k.unit_id = tests.id('UN1') and k.role = 'enterprise_shg' and k.institution_id = tests.id('SHG1')
            and k.deleted_at is null), 1::bigint, 'linked to its SHG');
select is((tests.unit(tests.id('UN2'))).stage_code, 'credit_sanctioned', 'the second unit has credit sanctioned');
select is(tests.events(tests.xtarget(tests.id('U1'), 10)), 'credit_sanctioned@-3,grounded@-3', 'an undated step takes the next later date');
select is((select count(*) from proj.milestones m where m.unit_id = tests.id('UN1') and m.actual_on is not null), 2::bigint,
  'the unit''s milestones are reached by the events');

-- ===== matching existing units ==================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('U2', tests.xupload(tests.id('A'), 'proj.women_entrepreneur', '["Unit","SHG code","SHG name","Mandal","Village","Sector","Activity","Stage","Grounded on","Credit"]',
  jsonb_build_array(
    jsonb_build_array('', 'SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'dairy  unit', 'grounded', tests.d(-10), '50000'),
    jsonb_build_array('', '', 'Name Group', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'services', 'Tailoring', '', tests.d(-1), ''),
    jsonb_build_array('', 'SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', 'Dairy unit', 'Identified', '', ''),
    jsonb_build_array((tests.unit(tests.id('UN1'))).code, 'SHG-E1', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'livestock', '', '', '', '60000'))));
select isnt(tests.xmap(tests.id('A'), tests.id('U2'), '{"unit_code":"Unit","shg_code":"SHG code","shg_name":"SHG name","mandal":"Mandal","village":"Village","sector":"Sector","activity_en":"Activity","stage":"Stage","grounded_on":"Grounded on","credit_amount":"Credit"}'),
  null, 'validated');
select is(tests.xaction(tests.id('A'), tests.id('U2'), 1), 'unchanged', 'same SHG, sector and activity, same stage: unchanged');
select is(tests.xaction(tests.id('A'), tests.id('U2'), 2), 'update', 'a later stage of an existing unit is an update');
select is((select c ->> 'kind' from exchange.import_rows x, jsonb_array_elements(x.changes) c where x.batch_id = tests.id('U2') and x.row_no = 2 and c ->> 'field' = 'stage'),
  'newer', '... shown as a newer stage');
select is(tests.xerrors(tests.id('A'), tests.id('U2'), 3), 'stage:stage_behind', 'an import never moves a unit back');
select is(tests.xaction(tests.id('A'), tests.id('U2'), 4), 'conflict', 'another credit for the unit (by its code) is a conflict');
select is((select x.match_kind from exchange.import_rows x where x.batch_id = tests.id('U2') and x.row_no = 4), 'official_code', 'matched by unit code');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('U2'), tests.xrowid(tests.id('A'), tests.id('U2'), 4), 'update'), 1, 'use the file');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('U2')), '{"inserted": 0, "updated": 2, "skipped": 2}'::jsonb, 'two units updated');
select is((tests.unit(tests.id('UN2'))).stage_code, 'grounded', 'the tailoring unit is grounded now');
select is(tests.events(tests.id('UN2')), 'credit_sanctioned@-5,grounded@-1', '... with one more event');
select is((tests.unit(tests.id('UN1'))).credit_amount, 60000.00::numeric(14, 2), 'the decided credit is written');

-- ===== rollback =================================================================================
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('U2'), 'Wrong file')$$, '42501', null,
  'PD A cannot roll back unit rows');
select tests.authenticate_as('dpmpd');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('U1'), 'Wrong file')$$, '55000', null,
  'units changed by a later batch: the first batch cannot be rolled back');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('U2'), 'Wrong file') ->> 'reverted', '2', 'the later batch rolls back');
select is((tests.unit(tests.id('UN2'))).stage_code, 'credit_sanctioned', 'the tailoring unit is back at credit sanctioned');
select is(tests.events(tests.id('UN2')), 'credit_sanctioned@-5,grounded@-1,credit_sanctioned@0', '... by a recorded move back (events are never deleted)');
select is((select e.reason_code from proj.events e where e.unit_id = tests.id('UN2') order by e.occurred_at desc limit 1), 'other', '... with a reason');
select is((tests.unit(tests.id('UN1'))).credit_amount, 50000.00::numeric(14, 2), 'the credit is restored');

select tests.authenticate_as('dpm_a');
select tests.remember('U3', tests.xupload(tests.id('A'), 'proj.women_entrepreneur', '["SHG code","Mandal","Village","Sector","Activity"]',
  jsonb_build_array(jsonb_build_array('SHG-E1', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), 'trading', 'Kirana'))));
select is(tests.xmap(tests.id('A'), tests.id('U3'), '{"shg_code":"SHG code","mandal":"Mandal","village":"Village","sector":"Sector","activity_en":"Activity"}') ->> 'insert',
  '1', 'a new enterprise at the first stage');
select tests.authenticate_as('dpmpd');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('U3')) ->> 'inserted', '1', 'committed');
select tests.remember('UN3', tests.xtarget(tests.id('U3'), 1));
select is((tests.unit(tests.id('UN3'))).stage_code, 'identified', 'identified, no event');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('U3'), 'Test') ->> 'reverted', '1', 'an untouched batch rolls back');
select ok((tests.unit(tests.id('UN3'))).deleted_at is not null, 'the unit is removed');
select is((select count(*) from proj.links k where k.unit_id = tests.id('UN3') and k.deleted_at is null), 0::bigint, '... with its SHG link');
select is((select count(*) from proj.milestones m where m.unit_id = tests.id('UN3') and m.deleted_at is null), 0::bigint, '... and its milestones');
select tests.authenticate_as('apm_a');
select throws_ok($$select proj.exchange_unit_commit(tests.id('U3'))$$, '42501', null, 'APM A cannot run the commit function');
select tests.authenticate_as('pd_b');
select throws_ok($$select proj.exchange_unit_stage(tests.id('U3'))$$, '42501', null, 'PD B cannot validate a batch of A');

select * from finish();
rollback;
