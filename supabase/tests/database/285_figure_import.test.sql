-- Import of figures (DATABASE_DESIGN §9.1.1, §14.1.1): the DRDA mandal-wise "target & achievement" layout with fixed
-- values (indicators, programme, as-of date, source) and ₹ lakh, the Total row, and the long layout; indicator shape,
-- breakdown and unit checks; matching with the district's own figures (reference never conflicts); "use the file"
-- corrects a reported figure and adds a new one next to a verified one; rollback withdraws (figures are never deleted).
begin;
select no_plan();
select tests.setup_cast();

create temporary table t_ctx (k text primary key, v text) on commit drop;
grant select on t_ctx to authenticated;
create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.gname(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.name_en from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.xupload(p_district uuid, p_template text, p_headers jsonb, p_rows jsonb)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'figures.xlsx', 'xlsx', repeat('56', 32), 4096, 'BANKLINKAGE',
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
create or replace function tests.ind(p_key text)
returns text language sql stable security definer set search_path = ''
as $$ select v from t_ctx where k = p_key $$;
create or replace function tests.fig(p_indicator text, p_place uuid, p_trust text default 'reported')
returns proj.aggregate_reports language sql stable security definer set search_path = ''
as $$ select a.* from proj.aggregate_reports a where a.district_id = tests.id('A') and a.indicator_code = p_indicator
         and a.geo_unit_id is not distinct from p_place and a.trust_level::text = p_trust and a.source_system = 'district_register'
       order by a.created_at desc, a.id limit 1 $$;
create or replace function tests.figs(p_batch uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from proj.aggregate_reports a where a.import_batch_id = p_batch and a.record_status = 'active' $$;
create or replace function tests.d(p_days integer)
returns text language sql stable set search_path = ''
as $$ select to_char(current_date + p_days, 'DD/MM/YYYY') $$;

grant execute on all functions in schema tests to authenticated, anon;
-- Indicators and a programme from configuration (no literal): a members pair, an amount pair (₹ crore), a plain count.
insert into t_ctx select 'pair_m', i.code from config.indicators i where i.shape = 'pair' and i.dimension = 'programme' and i.unit = 'count' and i.deleted_at is null order by i.code limit 1;
insert into t_ctx select 'pair_a', i.code from config.indicators i where i.shape = 'pair' and i.dimension = 'programme' and i.unit = 'inr_crore' and i.deleted_at is null order by i.code limit 1;
insert into t_ctx select 'value', i.code from config.indicators i where i.shape = 'value' and i.dimension = 'none' and i.unit = 'count' and i.deleted_at is null order by i.code limit 1;
insert into t_ctx select 'prog', p.code from proj.programmes p where p.deleted_at is null order by p.code limit 1;
select tests.remember('M3', tests.child(tests.id('DA'), 'mandal', 3));
select is((select count(*) from t_ctx), 4::bigint, 'configuration has a members pair, an amount pair, a count indicator and a programme');

-- ===== the DRDA layout ==========================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('F1', tests.xupload(tests.id('A'), 'proj.figure_pair',
  '["Sl. No","Name of the Mandal","Target members","Target amount","Achievement members","Achievement amount"]',
  jsonb_build_array(
    jsonb_build_array('1', tests.gname(tests.id('M1')), '1,200', '1550.50', '800', '1025.25'),
    jsonb_build_array('2', tests.gname(tests.id('M2')), '300', '', '200', ''),
    jsonb_build_array('3', 'Nowhere', '1', '1', '1', '1'),
    jsonb_build_array('', 'TOTAL', '1500', '1550.50', '1000', '1025.25'),
    jsonb_build_array('5', tests.gname(tests.id('M1')), '1', '1', '1', '1'),
    jsonb_build_array('6', tests.gname(tests.id('M3')), '50', '', '', ''))));
select is(tests.xmap(tests.id('A'), tests.id('F1'), jsonb_build_object('mandal', 'Name of the Mandal', 'target_members', 'Target members',
            'target_amount', 'Target amount', 'achieved_members', 'Achievement members', 'achieved_amount', 'Achievement amount',
            'members_indicator', jsonb_build_object('value', tests.ind('pair_m')), 'amount_indicator', jsonb_build_object('value', tests.ind('pair_a')),
            'programme', jsonb_build_object('value', tests.ind('prog')), 'unit', jsonb_build_object('value', 'inr lakh'),
            'as_of', jsonb_build_object('value', tests.d(-1)), 'source_note', jsonb_build_object('value', 'Test target and achievement report'))) ->> 'insert',
  '3', 'the sheet as it is: three rows to add (mandal, mandal, total)');
select is((select jsonb_array_length(x.mapped -> '_figures') from exchange.import_rows x where x.batch_id = tests.id('F1') and x.row_no = 1), 2,
  'a mandal row gives two figures: members and amount');
select is((select jsonb_array_length(x.mapped -> '_figures') from exchange.import_rows x where x.batch_id = tests.id('F1') and x.row_no = 2), 1,
  'a row with members only gives one');
select is(tests.xerrors(tests.id('A'), tests.id('F1'), 3), 'mandal:mandal_not_found', 'an unknown mandal is an error');
select is(tests.xaction(tests.id('A'), tests.id('F1'), 4), 'insert', 'the Total row is the district figure');
select is(tests.xerrors(tests.id('A'), tests.id('F1'), 5), 'target_members:duplicate_in_file', 'the same mandal twice');
select is(tests.xerrors(tests.id('A'), tests.id('F1'), 6), 'achieved_members:pair_shape', 'a pair needs both target and achievement');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('F1'))$$, '42501', null,
  'PD A cannot commit figures (no proj.aggregate.create)');
select tests.authenticate_as('da_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('F1')) ->> 'inserted', '3', 'District Admin A commits');
select is(tests.figs(tests.id('F1')), 5::bigint, 'five figures recorded');
select is((tests.fig(tests.ind('pair_a'), tests.id('M1'))).target_value, 15.5050::numeric(20, 4), '₹1,550.50 lakh = ₹15.505 crore');
select is((tests.fig(tests.ind('pair_a'), tests.id('M1'))).achieved_value, 10.2525::numeric(20, 4), '... and the achievement');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).target_value, 1200::numeric(20, 4), 'members are not scaled');
select ok((tests.fig(tests.ind('pair_a'), tests.id('M1'))).source_note_en like '%1550.50 / 1025.25%lakh%', 'the source keeps the ₹ lakh values');
select is((tests.fig(tests.ind('pair_m'), null)).target_value, 1500::numeric(20, 4), 'the district total');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).trust_level, 'reported'::core.trust_level, 'figures enter as reported');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).captured_on, (now() at time zone 'Asia/Kolkata')::date, '... captured today (IST)');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).as_of, current_date - 1, '... as of the fixed date');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).created_by, tests.uid('da_a'), '... recorded by the committer');

-- ===== the long layout, matching and decisions ==================================================
select tests.clear_authentication();
update proj.aggregate_reports set trust_level = 'verified', verified_at = now() where id = (tests.fig(tests.ind('pair_m'), tests.id('M1'))).id;
select tests.authenticate_as('dpm_a');
select tests.remember('F2', tests.xupload(tests.id('A'), 'proj.figure', '["Indicator","Programme","Mandal","Value","Target","Achieved","As of"]',
  jsonb_build_array(
    jsonb_build_array(tests.ind('pair_m'), tests.ind('prog'), tests.gname(tests.id('M1')), '', '1300', '900', tests.d(-1)),
    jsonb_build_array(tests.ind('pair_a'), tests.ind('prog'), tests.gname(tests.id('M1')), '', '15.505', '10.2525', tests.d(-1)),
    jsonb_build_array(tests.ind('pair_a'), tests.ind('prog'), 'Total', '', '16', '11', tests.d(-1)),
    jsonb_build_array(tests.ind('value'), '', tests.gname(tests.id('M1')), '25', '', '', tests.d(-1)),
    jsonb_build_array(tests.ind('value'), tests.ind('prog'), tests.gname(tests.id('M2')), '25', '', '', tests.d(-1)),
    jsonb_build_array(tests.ind('pair_m'), '', tests.gname(tests.id('M2')), '', '1', '1', tests.d(-1)),
    jsonb_build_array(tests.ind('value'), '', tests.gname(tests.id('M3')), '', '5', '', tests.d(-1)),
    jsonb_build_array(tests.ind('value'), '', tests.gname(tests.id('M2')), '2.5', '', '', tests.d(-1)),
    jsonb_build_array('no.such_indicator', '', '', '1', '', '', tests.d(-1)),
    jsonb_build_array(tests.ind('value'), '', '', '1', '', '', tests.d(3)))));
select isnt(tests.xmap(tests.id('A'), tests.id('F2'), '{"indicator":"Indicator","programme":"Programme","mandal":"Mandal","value":"Value","target":"Target","achieved":"Achieved","as_of":"As of","source_note":{"value":"Test monthly report"}}'),
  null, 'validated');
select is(tests.xaction(tests.id('A'), tests.id('F2'), 1), 'conflict', 'another value for a verified figure is a conflict');
select is(tests.xaction(tests.id('A'), tests.id('F2'), 2), 'unchanged', 'the same values are unchanged');
select is(tests.xaction(tests.id('A'), tests.id('F2'), 3), 'conflict', 'another value for a reported figure is a conflict');
select is(tests.xaction(tests.id('A'), tests.id('F2'), 4), 'insert', 'a new figure');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 5), 'programme:no_breakdown', 'a programme for an indicator without breakdown is an error');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 6), 'programme:programme_required', 'a programme indicator needs its programme');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 7), 'value:value_shape', 'a one-value indicator takes no target');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 8), 'value:whole_number', 'a count is whole');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 9), 'indicator:indicator_not_found', 'an unknown indicator is an error');
select is(tests.xerrors(tests.id('A'), tests.id('F2'), 10), 'as_of:future', 'an as-of date in the future is an error');
select tests.authenticate_as('da_a');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('F2'), tests.xrowid(tests.id('A'), tests.id('F2'), 1), 'update'), 1, 'use the file (verified)');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('F2'), tests.xrowid(tests.id('A'), tests.id('F2'), 3), 'update'), 1, 'use the file (reported)');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('F2')), '{"inserted": 2, "updated": 1, "skipped": 7}'::jsonb,
  'one correction, two new figures');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'), 'verified')).target_value, 1200::numeric(20, 4), 'a verified figure is never changed');
select is((tests.fig(tests.ind('pair_m'), tests.id('M1'))).target_value, 1300::numeric(20, 4), '... a new reported figure stands next to it');
select is((tests.fig(tests.ind('pair_a'), null)).target_value, 16::numeric(20, 4), 'the reported district figure is corrected in place');
select is((tests.fig(tests.ind('pair_a'), null)).corrected_by, tests.uid('da_a'), '... by the committer');
select is((tests.fig(tests.ind('pair_a'), null)).import_batch_id, tests.id('F1'), '... and keeps the batch that recorded it');

-- ===== rollback =================================================================================
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('F1'), 'Wrong file')$$, '55000', null,
  'figures of the first batch changed since (corrected, verified): no rollback');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('F2'), 'Wrong file')$$, '42501', null,
  'PD A cannot roll back figures');
select tests.authenticate_as('da_a');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('F2'), 'Wrong file') ->> 'reverted', '3', 'the second batch rolls back');
select is((tests.fig(tests.ind('pair_a'), null)).target_value, 15.5050::numeric(20, 4), 'the corrected figure is back');
select is(tests.figs(tests.id('F2')), 0::bigint, 'the new figures are withdrawn');
select is((select a.withdrawn_reason from proj.aggregate_reports a where a.import_batch_id = tests.id('F2') limit 1), 'Import rolled back (figures.xlsx)',
  '... with the reason (never deleted)');
select tests.authenticate_as('dpm_a');
select tests.remember('F3', tests.xupload(tests.id('A'), 'proj.figure', '["Indicator","Mandal","Value","As of","Source"]',
  jsonb_build_array(jsonb_build_array(tests.ind('value'), tests.gname(tests.id('M2')), '7', tests.d(-2), 'Test note'))));
select is(tests.xmap(tests.id('A'), tests.id('F3'), '{"indicator":"Indicator","mandal":"Mandal","value":"Value","as_of":"As of","source_note":"Source"}') ->> 'insert',
  '1', 'one more figure');
select tests.authenticate_as('da_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('F3')) ->> 'inserted', '1', 'committed');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('F3'), 'Test') ->> 'reverted', '1', 'an untouched batch rolls back');
select is(tests.figs(tests.id('F3')), 0::bigint, 'its figure is withdrawn');
select tests.authenticate_as('apm_a');
select throws_ok($$select proj.exchange_figure_commit(tests.id('F3'))$$, '42501', null, 'APM A cannot run the commit function');
select tests.authenticate_as('da_a');
select throws_ok(format($$insert into proj.aggregate_reports (district_id, indicator_code, value, unit, as_of, captured_on, source_note_en, source_system, import_batch_id)
                          values (%L, %L, 1, 'count', current_date - 1, current_date, 'x', 'district_register', %L)$$, tests.id('A'), tests.ind('value'), tests.id('F3')),
  '42501', null, 'outside a commit, a figure with an import stamp is refused by the guard');

select * from finish();
rollback;
