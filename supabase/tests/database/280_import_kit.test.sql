-- Import templates for CHC, IFC, project units, targets and figures (DATABASE_DESIGN §9.1.1): the shared kit. Structure of
-- the eight templates, the helpers, fixed values in the mapping (one value for every row), and that API roles cannot call
-- the internal helpers (session switch, batch prologues). No district, mandal, role or programme literal.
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
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'sheet.xlsx', 'xlsx', repeat('cd', 32), 2048, 'Sheet1',
                                p_headers::text, p_rows::text)
$$;
create or replace function tests.xmap(p_district uuid, p_batch uuid, p_mapping jsonb)
returns jsonb language sql volatile set search_path = ''
as $$ select portal.exchange_map(tests.dcode(p_district), p_batch, p_mapping::text) $$;
create or replace function tests.xrow(p_district uuid, p_batch uuid, p_row_no integer)
returns jsonb language sql stable set search_path = ''
as $$ select to_jsonb(r) from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table t_ctx (k text primary key, v text) on commit drop;
grant select on t_ctx to authenticated;
insert into t_ctx select 'prog', p.code from proj.programmes p where p.measure_indicator_code is not null and p.deleted_at is null order by p.code limit 1;
insert into proj.programme_districts (district_id, programme_id)
select tests.id('A'), p.id from proj.programmes p where p.code = (select v from t_ctx where k = 'prog')
on conflict (district_id, programme_id) do nothing;

-- ===== structure ================================================================================
select is((select count(*) from exchange.templates where code in ('chc.centre', 'chc.equipment', 'ifc.cluster', 'ifc.cluster_area',
            'proj.women_entrepreneur', 'proj.target', 'proj.figure', 'proj.figure_pair')), 8::bigint, 'eight new import templates');
select is((select count(*) from exchange.templates t where t.code in ('chc.centre', 'chc.equipment', 'ifc.cluster', 'ifc.cluster_area',
            'proj.women_entrepreneur', 'proj.target', 'proj.figure', 'proj.figure_pair')
              and not exists (select 1 from pg_proc p where p.oid = t.stage_function and p.prosecdef)
               or t.code in ('chc.centre', 'proj.target') and not exists (select 1 from pg_proc p where p.oid = t.commit_function and p.prosecdef)),
  0::bigint, 'the target functions are security definer');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('chc', 'ifc', 'proj', 'exchange') and p.proname like '%exchange%'
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every import function pins search_path');
select ok(not exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c
                       where c ->> 'key' ~ '(account|ifsc|aadhaar|phone|mobile|member_name|beneficiary|husband|father|caste)'),
  'no template asks for personal data (no member name, phone, Aadhaar, bank or caste column)');
select is((select count(*) from exchange.templates t, jsonb_array_elements(t.columns) c
            where t.module_key in ('chc', 'ifc', 'projects', 'schemes', 'programmes') and not (c ? 'example')), 0::bigint,
  'every column of the new templates has an example value for the sample file');
select ok(not exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c
                       where t.module_key in ('chc', 'ifc', 'projects', 'schemes', 'programmes') and c ->> 'type' in ('geo_mandal', 'text')
                         and c ->> 'key' in ('mandal', 'name_en', 'centre_name') and coalesce(c ->> 'example', '') <> ''
                         and c ->> 'example' !~ 'EXAMPLE'),
  'example names and places are marked EXAMPLE (an example row can never match real data)');
select ok((select bool_and(exchange.valid_columns(t.columns)) from exchange.templates t), 'every dictionary is valid');
select ok(exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c where t.code = 'proj.women_entrepreneur' and c ->> 'key' = 'grounded_on'),
  'the entrepreneur template has a date column per stage step, built from the published project type');
select is((select string_agg(c ->> 'key', ',' order by o) from exchange.templates t, jsonb_array_elements(t.columns) with ordinality as x(c, o)
            where t.code = 'proj.figure_pair' and o <= 5), 'mandal,target_members,target_amount,achieved_members,achieved_amount',
  'the DRDA template starts with the sheet''s columns: Mandal | Target members | Target amount | Achievement members | Achievement amount');
select is((select t.params -> 'write_permissions' from exchange.templates t where t.code = 'proj.target'), '["proj.target.set"]'::jsonb,
  'committing targets needs proj.target.set');
select is((select t.params ->> 'delegation' from exchange.templates t where t.code = 'proj.target'), 'target.set', '... and the delegated target.set');

-- ===== helpers ==================================================================================
select ok(exchange.is_total('{"total_labels": ["Total"]}', ' TOTAL '), 'a total row is recognised without case and spaces');
select ok(not exchange.is_total('{"total_labels": ["Total"]}', 'Totalpalli'), 'a mandal name is not a total');
select is(proj.exchange_financial_year('2026-2027'), '2026-27', '2026-2027 is 2026-27');
select is(proj.exchange_financial_year('2026/27'), '2026-27', '2026/27 is 2026-27');
select is(proj.exchange_financial_year('2026-28'), null, 'non-consecutive years are refused');
select is(proj.exchange_scale(922.55, 'inr_lakh', 'inr_crore'), 9.2255, '₹ lakh becomes ₹ crore (÷ 100)');
select is(proj.exchange_unit_problem('count', 'inr_crore'), 'unit_mismatch', 'another unit is refused');
select is(proj.exchange_value_problem(1.5, 'count'), 'whole_number', 'a count is whole');
select is((select g.unit_id from exchange.geo_match(tests.id('A'), 'mandal', null, upper(tests.gname(tests.id('M1')))) g), tests.id('M1'),
  'a mandal is found by its LGD name, case-insensitive');
select is((select g.matches from exchange.geo_match(tests.id('A'), 'village', tests.path(tests.id('M2')), tests.gname(tests.id('V1'))) g), 0,
  'a village is looked for inside the mandal only (never guessed elsewhere)');
select ok(not has_function_privilege('authenticated', 'exchange.session_suspend()', 'execute'), 'API roles cannot clear the session');
select ok(not has_function_privilege('authenticated', 'exchange.commit_batch(uuid)', 'execute'), 'API roles cannot call the commit prologue');
select ok(not has_function_privilege('authenticated', 'proj.exchange_write_steps(exchange.import_batches, uuid, uuid, jsonb, text, text)', 'execute'),
  'API roles cannot write import events');
select ok(not has_function_privilege('anon', 'proj.exchange_target_stage(uuid)', 'execute'), 'anon cannot call a target function');

-- ===== fixed values in the mapping ==============================================================
select tests.authenticate_as('dpm_a');
select tests.remember('K1', tests.xupload(tests.id('A'), 'proj.target', '["Mandal","Target"]',
  jsonb_build_array(jsonb_build_array(tests.gname(tests.id('M1')), '12'), jsonb_build_array('Total', '30'))));
select throws_ok(format($$select tests.xmap(tests.id('A'), tests.id('K1'), '{"programme": {"value": 5}, "financial_year": {"value": "2026-27"}, "target_value": "Target", "source_note": {"value": "x"}}')$$),
  '22023', null, 'a fixed value is text');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('K1'), '{"programme": {"code": "x"}, "financial_year": {"value": "2026-27"}, "target_value": "Target", "source_note": {"value": "x"}}')$$,
  '22023', null, 'a fixed value is {"value": text}');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('K1'), jsonb_build_object('programme', jsonb_build_object('value', repeat('x', 1001)), 'financial_year', jsonb_build_object('value', '2026-27'), 'target_value', 'Target', 'source_note', jsonb_build_object('value', 'x')))$$,
  '22023', null, 'a fixed value has at most 1000 characters');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('K1'), '{"programme": {"value": "  "}, "financial_year": {"value": "2026-27"}, "target_value": "Target", "source_note": {"value": "x"}}')$$,
  '22023', null, 'an empty fixed value does not satisfy a required column');
select isnt(tests.xmap(tests.id('A'), tests.id('K1'), jsonb_build_object('programme', jsonb_build_object('value', (select v from t_ctx where k = 'prog')),
              'financial_year', jsonb_build_object('value', '2026-2027'), 'mandal', 'Mandal', 'target_value', 'Target',
              'source_note', jsonb_build_object('value', 'Test action plan'))), null,
  'required columns can be fixed values instead of headers');
select is(tests.xrow(tests.id('A'), tests.id('K1'), 1) #>> '{mapped,programme}', (select v from t_ctx where k = 'prog'), 'the fixed value reaches every row');
select is(tests.xrow(tests.id('A'), tests.id('K1'), 2) #>> '{mapped,source_note}', 'Test action plan', '... the second one too');
select is(tests.xrow(tests.id('A'), tests.id('K1'), 2) ->> 'action', 'insert', 'the Total row is the district target');
select ok((select x.geo_unit_id is null and not (x.mapped ? '_geo_unit_id') from exchange.import_rows x where x.batch_id = tests.id('K1') and x.row_no = 2), '... at district level');
select is((select b.mapping -> 'source_note' from exchange.import_batches b where b.id = tests.id('K1')), '{"value": "Test action plan"}'::jsonb,
  'the batch keeps the fixed value in its mapping');
select isnt(tests.xmap(tests.id('A'), tests.id('K1'), jsonb_build_object('programme', jsonb_build_object('value', (select v from t_ctx where k = 'prog')),
              'financial_year', jsonb_build_object('value', 'next year'), 'mandal', 'Mandal', 'target_value', 'Target',
              'source_note', jsonb_build_object('value', 'Test action plan'))), null, 'mapping again with a bad fixed year');
select is(tests.xrow(tests.id('A'), tests.id('K1'), 1) #>> '{errors,0,code}', 'financial_year', 'a bad fixed value is an error on every row');
select is(tests.xrow(tests.id('A'), tests.id('K1'), 2) #>> '{errors,0,code}', 'financial_year', '... the second one too');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('K1'), '{"programme": {"value": "x"}, "financial_year": {"value": "2026-27"}, "target_value": "Target", "mandal": "Target", "source_note": {"value": "x"}}')$$,
  '22023', null, 'a header is still used for one template column only');

select * from finish();
rollback;
