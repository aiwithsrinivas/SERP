-- Data Exchange slice 1 (DATABASE_DESIGN §9.1) with the Institution Registry as target: structure, value parsing, the
-- upload -> map -> validate -> match -> decide -> commit -> rollback flow, never silently overwriting, stale matches,
-- separation of duties, rollback only while untouched, and the RLS matrix role x own/other district x action.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.gname(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.name_en from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.glgd(p_unit uuid)
returns text language sql stable security definer set search_path = ''
as $$ select g.lgd_code from geo.geo_units g where g.id = p_unit $$;
create or replace function tests.isave(p_district uuid, p_type text, p_unit uuid, p_name text, p_code text default null,
                                       p_parent uuid default null, p_details text default null, p_formed date default null)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.inst_save(tests.dcode(p_district), null, null, p_type, p_unit, p_code, p_name, null, p_formed, 'active',
                                        p_parent, p_details)
$$;
create or replace function tests.xupload(p_district uuid, p_template text, p_headers jsonb, p_rows jsonb, p_source text default 'district_register')
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, p_source, 'register.xlsx', 'xlsx', repeat('ab', 32), 2048, 'Sheet1',
                                p_headers::text, p_rows::text)
$$;
create or replace function tests.xmap(p_district uuid, p_batch uuid, p_mapping jsonb)
returns jsonb language sql volatile set search_path = ''
as $$ select portal.exchange_map(tests.dcode(p_district), p_batch, p_mapping::text) $$;
create or replace function tests.xaction(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select r.action from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.xrowid(p_district uuid, p_batch uuid, p_row_no integer)
returns uuid language sql stable set search_path = ''
as $$ select r.id from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r where r.row_no = p_row_no $$;
create or replace function tests.xerrors(p_district uuid, p_batch uuid, p_row_no integer)
returns text language sql stable set search_path = ''
as $$ select string_agg(e ->> 'column' || ':' || (e ->> 'code'), ',' order by e ->> 'column')
        from portal.exchange_rows(tests.dcode(p_district), p_batch, null, 5000, 0) r, jsonb_array_elements(r.errors) e where r.row_no = p_row_no $$;
create or replace function tests.xstatus(p_batch uuid)
returns text language sql stable security definer set search_path = ''
as $$ select b.status from exchange.import_batches b where b.id = p_batch $$;
create or replace function tests.shg_by_code(p_district uuid, p_code text)
returns uuid language sql stable security definer set search_path = ''
as $$ select i.id from inst.institutions i where i.district_id = p_district and i.type_code = 'shg' and lower(i.official_code) = lower(p_code) and i.deleted_at is null $$;
create or replace function tests.touch_sources()
returns integer language plpgsql volatile set search_path = ''
as $$ declare n integer; begin update exchange.external_systems set name_en = 'Changed'; get diagnostics n = row_count; return n; end $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table t_ctx (k text primary key, v jsonb) on commit drop;
grant select, insert, update on t_ctx to authenticated;

-- ===== structure ================================================================================
select tables_are('exchange', array['external_systems', 'templates', 'import_batches', 'import_rows'], 'exchange tables');
select policies_are('exchange', 'external_systems', array['external_systems_select', 'external_systems_insert', 'external_systems_update']);
select policies_are('exchange', 'templates', array['templates_select', 'templates_insert', 'templates_update']);
select policies_are('exchange', 'import_batches', array['import_batches_select', 'import_batches_insert', 'import_batches_update']);
select policies_are('exchange', 'import_rows', array['import_rows_select', 'import_rows_insert', 'import_rows_update']);
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'exchange' and c.relkind = 'r' and not c.relrowsecurity), 0::bigint, 'RLS is enabled on every exchange table');
select has_trigger('exchange', 'import_batches', 'import_batches_90_audit', 'batches are audited');
select hasnt_trigger('exchange', 'import_rows', 'import_rows_90_audit', 'staged rows are work data (exempt in rls-lint; registry changes are audited)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'exchange\_%'),
  11::bigint, 'eleven portal.exchange_* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'exchange\_%' and p.prosecdef), 0::bigint, 'every portal.exchange_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'exchange' or (n.nspname = 'portal' and p.proname like 'exchange\_%'))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every exchange function pins search_path');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'exchange\_%' and has_function_privilege('anon', p.oid, 'execute')), 0::bigint,
  'anon cannot call any portal.exchange_* function');
select ok((select bool_and(p.prosecdef) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'inst' and p.proname in ('exchange_stage', 'exchange_commit', 'exchange_rollback')),
  'the institution target functions are security definer (and check their own permission)');
select is((select count(*) from exchange.templates where module_key = 'institutions'), 7::bigint, 'one institution template per type');
select is((select count(*) from exchange.templates t where t.module_key = 'institutions' and not exists (select 1 from inst.institution_types i where i.code = t.params ->> 'type_code')),
  0::bigint, 'every institution template names a configured type');
select ok(not exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c where t.code = 'inst.zs' and c ->> 'key' = 'mandal'),
  'the ZS template has no mandal column (district level)');
select ok(exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c
                   where t.code = 'inst.shg' and c ->> 'key' = 'mandal' and (c ->> 'required')::boolean),
  'the SHG template requires the mandal');
select ok(not exists (select 1 from exchange.templates t, jsonb_array_elements(t.columns) c where c ->> 'key' ~ '(account|ifsc|aadhaar|phone)'),
  'no template asks for bank accounts, Aadhaar or phone numbers');
select is((select count(*) from exchange.external_systems), 2::bigint, 'two sources are configured');

-- ===== value parsing ============================================================================
select is(exchange.norm_name('Sri Lakshmi S.H.G.'), exchange.norm_name('  sri  lakshmi shg'), 'names match without case, spaces and dots');
select is(exchange.norm_name('శ్రీ లక్ష్మి'), 'శ్రీలక్ష్మి', 'Telugu letters are kept by the name key');
select is(exchange.parse_date('05/04/2020'), '2020-04-05'::date, 'DD/MM/YYYY is day first');
select is(exchange.parse_date('2020-04-05'), '2020-04-05'::date, 'ISO dates');
select is(exchange.parse_date('5.4.2020'), '2020-04-05'::date, 'DD.MM.YYYY');
select is(exchange.parse_date('31/02/2020'), null, 'an impossible date is not a date');
select is(exchange.parse_date('April 2020'), null, 'free text is not a date');
select is(exchange.parse_int('1,234'), 1234::bigint, 'thousands separators are ignored');
select is(exchange.parse_int('12.5'), null, 'a decimal is not a whole number');
select is(exchange.parse_int('-3'), null, 'negative counts are refused');
select is(exchange.parse_decimal('1,23,456.50'), 123456.50, 'Indian grouping and decimals');
select is(exchange.clean(E'  a\tb  '), 'a b', 'control characters become spaces and cells are trimmed');

-- ===== registry data the import will meet ========================================================
select tests.create_user('mod_a'); select tests.assign('mod_a', 'module_admin', tests.id('A')); -- uploads but cannot commit (the DPM may commit since OPEN_DECISIONS #281)
select tests.authenticate_as('mod_a');
select tests.remember('ZS', tests.isave(tests.id('A'), 'zs', tests.id('DA'), 'Import ZS', 'ZS-1'));
select tests.remember('MS1', tests.isave(tests.id('A'), 'ms', tests.id('M1'), 'Import MS', 'MS-1', tests.id('ZS')));
select tests.remember('VO1', tests.isave(tests.id('A'), 'vo', tests.id('V1'), 'Import VO', 'VO-1', tests.id('MS1')));
select tests.remember('E1', tests.isave(tests.id('A'), 'shg', tests.id('V1'), 'Existing SHG', 'SHG-100', tests.id('VO1')));
select tests.remember('E2', tests.isave(tests.id('A'), 'shg', tests.id('V1'), 'Sri Lakshmi SHG', null, tests.id('VO1'),
  json_build_object('members_count', 10, 'members_as_of', current_date - 300)::text, '2019-01-01'));
select tests.remember('E3', tests.isave(tests.id('A'), 'shg', tests.id('V1'), 'Same Group', 'SHG-300', tests.id('VO1')));
select tests.remember('T1', tests.isave(tests.id('A'), 'shg', tests.id('V1'), 'Twin Group'));
select tests.remember('T2', tests.isave(tests.id('A'), 'shg', tests.id('V1'), 'Twin  group.'));

insert into t_ctx values ('headers', '["SHG Code","SHG Name","Telugu name","Mandal","Village","Date of formation","Status","VO code","No of members","As on"]');
insert into t_ctx values ('mapping', '{"official_code":"SHG Code","name_en":"SHG Name","name_te":"Telugu name","mandal":"Mandal","village":"Village","formed_on":"Date of formation","status":"Status","parent_code":"VO code","members_count":"No of members","members_as_of":"As on"}');
insert into t_ctx select 'rows', jsonb_build_array(
  jsonb_build_array('SHG-201', 'New Group', '', tests.gname(tests.id('M1')), tests.glgd(tests.id('V1')), '01/02/2020', 'Active', 'VO-1', '11', to_char(current_date - 30, 'DD/MM/YYYY')),
  jsonb_build_array('SHG-100', 'EXISTING  shg', 'పాత సంఘం', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', 'VO-1', '', ''),
  jsonb_build_array('shg-100', 'Existing SHG again', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', '', '', ''),
  jsonb_build_array('', 'Sri Lakshmi S.H.G.', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '05/05/2018', '', 'VO-1', '', ''),
  jsonb_build_array('SHG-500', '', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '31/02/2020', 'closed', '', '1.5', ''),
  jsonb_build_array('SHG-600', 'Lost Group', '', 'No such mandal', '', '', '', '', '', ''),
  jsonb_build_array('SHG-700', 'Orphan Group', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', 'VO-999', '', ''),
  jsonb_build_array('SHG-300', 'Same Group', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', 'VO-1', '', ''),
  jsonb_build_array('', 'twin group', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', '', '', ''),
  jsonb_build_array('SHG-800', 'Elsewhere Group', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V2')), '', '', '', '', ''));

-- ===== upload and the permissions around it =====================================================
select tests.remember('B1', tests.xupload(tests.id('A'), 'inst.shg', (select v from t_ctx where k = 'headers'), (select v from t_ctx where k = 'rows')));
select is(tests.xstatus(tests.id('B1')), 'uploaded', 'Module Admin A uploads a file: the batch is uploaded');
select is((select row_count from portal.exchange_batches(tests.dcode(tests.id('A')), tests.id('B1'))), 10, 'ten data rows staged');
select is((select raw ->> 'SHG Name' from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) where row_no = 1), 'New Group',
  'raw cells are kept by header');
select ok(not ((select raw from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) where row_no = 1) ? 'Telugu name'),
  'empty cells are not stored');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A","a"]', '[["1","2"]]')$$, '22023', null, 'duplicate headers are refused');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', '[["1","2"]]')$$, '22023', null, 'a row longer than the header is refused');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', '[]')$$, '22023', null, 'a file without data rows is refused');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.nope', '["A"]', '[["1"]]')$$, '22023', null, 'an unknown template is refused');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', '[["1"]]', 'nowhere')$$, '22023', null, 'an unknown source is refused');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', jsonb_build_array(jsonb_build_array(repeat('x', 1001))))$$, '22023', null,
  'a cell longer than 1000 characters is refused');

select tests.authenticate_as('pd_a');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', '[["1"]]')$$, '42501', null, 'PD A cannot upload (no exchange.import.run)');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)), 1::bigint, 'PD A reads the batch history (exchange.import.read)');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["A"]', '[["1"]]')$$, '42501', null, 'APM A cannot upload');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)), 0::bigint, 'APM A sees no batches');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{}')$$, 'P0002', null, 'APM A cannot reach the batch');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)), 0::bigint, 'District Admin B sees no batch of A');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{}')$$, 'P0002', null, 'District Admin B cannot reach the batch of A');
select is((select count(*) from exchange.import_rows where batch_id = tests.id('B1')), 0::bigint, 'District Admin B reads no staged rows of A');
select tests.authenticate_as('ce_a');
select is((select count(*) from portal.exchange_templates(tests.dcode(tests.id('A'))) where usable), 0::bigint,
  'website editor A: templates listed but not usable (no inst.institution.read)');
select tests.authenticate_as('partner_a');
select is(portal.exchange_overview(tests.dcode(tests.id('A'))), null, 'partner: no Data Exchange overview');

-- ===== map, validate and match ===================================================================
select tests.authenticate_as('mod_a');
select is(portal.exchange_overview(tests.dcode(tests.id('A'))) #>> '{can,commit}', 'false', 'Module Admin A: may run, not commit');
select is((select count(*) from portal.exchange_templates(tests.dcode(tests.id('A'))) where usable and module_key = 'institutions'), 7::bigint, 'Module Admin A: every institution template usable');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{"name_en": "SHG Name"}')$$, '22023', null, 'the required mandal must be mapped');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{"name_en": "Nope", "mandal": "Mandal"}')$$, '22023', null,
  'a header the file does not have is refused');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{"name_en": "SHG Name", "mandal": "SHG Name"}')$$, '22023', null,
  'one file column cannot feed two template columns');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), '{"name_en": "SHG Name", "mandal": "Mandal", "bank": "Village"}')$$, '22023', null,
  'a column the template does not have is refused');
select isnt(tests.xmap(tests.id('A'), tests.id('B1'), (select v from t_ctx where k = 'mapping')), null, 'Module Admin A maps, validates and matches');
select is(tests.xstatus(tests.id('B1')), 'validated', 'the batch is validated');
select is(tests.xaction(tests.id('A'), tests.id('B1'), 1), 'insert', 'row 1: a new SHG');
select is(tests.xaction(tests.id('A'), tests.id('B1'), 2), 'update', 'row 2: matched by code; only fills an empty Telugu name');
select is((select r.changes from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) r where r.row_no = 2),
  '[{"to": "పాత సంఘం", "from": null, "kind": "fill", "field": "name_te"}]'::jsonb,
  'row 2: a spelling difference of the name is not a change; the Telugu name is a fill');
select is(tests.xerrors(tests.id('A'), tests.id('B1'), 3), 'official_code:duplicate_in_file', 'row 3: the same code twice in the file (case-insensitive)');
select is(tests.xaction(tests.id('A'), tests.id('B1'), 4), 'conflict', 'row 4: matched by name and place; replacing the formation date is a conflict');
select is((select r.match_kind from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) r where r.row_no = 4), 'name_geo',
  'row 4: matched by name and place');
select is(tests.xerrors(tests.id('A'), tests.id('B1'), 5), 'formed_on:date,members_count:integer,name_en:required,status:choice',
  'row 5: required, date, choice and number errors');
select is(tests.xerrors(tests.id('A'), tests.id('B1'), 6), 'mandal:mandal_not_found', 'row 6: unknown mandal');
select is(tests.xerrors(tests.id('A'), tests.id('B1'), 7), 'parent_code:parent_not_found', 'row 7: unknown parent code');
select is(tests.xaction(tests.id('A'), tests.id('B1'), 8), 'unchanged', 'row 8: nothing new');
select is(tests.xaction(tests.id('A'), tests.id('B1'), 9), 'conflict', 'row 9: two possible matches');
select is((select r.match_kind from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) r where r.row_no = 9), 'ambiguous',
  'row 9: ambiguous, with candidates');
select is((select jsonb_array_length(r.candidates) from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) r where r.row_no = 9), 2,
  'row 9: both candidates listed');
select is(tests.xerrors(tests.id('A'), tests.id('B1'), 10), 'village:village_not_found', 'row 10: a village is looked up inside the mandal given');
select is((portal.exchange_batches(tests.dcode(tests.id('A')), tests.id('B1'))).counts ->> 'error', '5', 'batch counts: five rows with errors');

-- ===== decisions and commit ======================================================================
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B1'))$$, '42501', null, 'Module Admin A cannot commit');
select throws_ok($$update exchange.import_batches set status = 'committed' where id = tests.id('B1')$$, '42501', null,
  'a direct status change to committed needs exchange.import.commit');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B1'))$$, '22023', null, 'PD A: every conflict needs a decision first');
select throws_ok($$select portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), tests.xrowid(tests.id('A'), tests.id('B1'), 9), 'update')$$,
  '22023', null, 'an ambiguous match cannot be "update"');
select throws_ok($$select portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), tests.xrowid(tests.id('A'), tests.id('B1'), 1), 'skip')$$,
  '22023', null, 'decisions are only for conflicts');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), tests.xrowid(tests.id('A'), tests.id('B1'), 4), 'update'), 1,
  'PD A decides: use the file value for row 4');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), null, 'skip'), 1, 'PD A skips the remaining conflict');

-- A record changed after validation: the commit refuses instead of overwriting.
select tests.authenticate_as('mod_a');
select portal.inst_save(tests.dcode(tests.id('A')), tests.id('E2'), null, 'shg', tests.id('V1'), null, 'Sri Lakshmi SHG', 'శ్రీ లక్ష్మి', '2019-01-01',
  'active', tests.id('VO1'), json_build_object('members_count', 10, 'members_as_of', current_date - 300)::text);
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B1'))$$, '40001', null,
  'a record changed after validation: validate again (never overwritten silently)');
select tests.authenticate_as('mod_a');
select isnt(tests.xmap(tests.id('A'), tests.id('B1'), (select v from t_ctx where k = 'mapping')), null, 'Module Admin A validates again');
select is((select decision from portal.exchange_rows(tests.dcode(tests.id('A')), tests.id('B1'), null, 10, 0) where row_no = 4), null,
  're-validation clears earlier decisions');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), tests.xrowid(tests.id('A'), tests.id('B1'), 4), 'update'), 1,
  'Module Admin A (exchange.import.run) may decide conflicts too');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B1'), tests.xrowid(tests.id('A'), tests.id('B1'), 9), 'skip'), 1, 'and skips the ambiguous row');
select tests.authenticate_as('pd_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B1')), '{"skipped": 7, "updated": 2, "inserted": 1}'::jsonb,
  'PD A commits: one inserted, two updated, the rest skipped');
select is(tests.xstatus(tests.id('B1')), 'committed', 'the batch is committed');
select is((select committed_by_name from portal.exchange_batches(tests.dcode(tests.id('A')), tests.id('B1'))), 'pd_a', 'who committed it');
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where action = 'import_commit' and entity_id = tests.id('B1')::text), 'the commit is in the audit log');
select tests.remember('N1', tests.shg_by_code(tests.id('A'), 'SHG-201'));
select is((select source_system from inst.institutions where id = tests.id('N1')), 'district_register', 'the new SHG records its source');
select is((select import_batch_id from inst.institutions where id = tests.id('N1')), tests.id('B1'), 'and its batch');
select is((select trust_level::text from inst.institutions where id = tests.id('N1')), 'reported', 'imported records start as reported');
select is((select formed_on from inst.institutions where id = tests.id('N1')), '2020-02-01'::date, 'DD/MM/YYYY was read day first');
select is((select parent_id from inst.institution_links where child_id = tests.id('N1') and valid_to is null), tests.id('VO1'), 'the new SHG is linked to its VO');
select is((select members_count from inst.shg_details where institution_id = tests.id('N1')), 11, 'with its member count');
select is((select name_te from inst.institutions where id = tests.id('E1')), 'పాత సంఘం', 'row 2 filled the empty Telugu name');
select is((select name_en from inst.institutions where id = tests.id('E1')), 'Existing SHG', 'and did not touch the English name');
select is((select formed_on from inst.institutions where id = tests.id('E2')), '2018-05-05'::date, 'row 4 replaced the date after the explicit decision');
select is((select name_te from inst.institutions where id = tests.id('E2')), 'శ్రీ లక్ష్మి', 'row 4 kept the Telugu name added meanwhile');
select is((select count(*) from inst.institutions where name_en in ('Lost Group', 'Orphan Group', 'Elsewhere Group')), 0::bigint,
  'rows with errors were not written');

select tests.authenticate_as('mod_a');
select throws_ok($$update exchange.import_rows set decision = 'skip' where batch_id = tests.id('B1') and row_no = 1$$, '42501', null,
  'the rows of a committed batch are fixed');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B1'), (select v from t_ctx where k = 'mapping'))$$, '22023', null,
  'a committed batch cannot be mapped again');

-- ===== rollback while untouched ==================================================================
select tests.authenticate_as('mod_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('B1'), 'Wrong file')$$, '42501', null, 'Module Admin A cannot roll back');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('B1'), ' ')$$, '22023', null, 'a rollback needs a reason');
select is(portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('B1'), 'Wrong file') ->> 'reverted', '3', 'PD A rolls the untouched batch back');
select is(tests.xstatus(tests.id('B1')), 'rolled_back', 'the batch is rolled back');
select tests.clear_authentication();
select isnt((select deleted_at from inst.institutions where id = tests.id('N1')), null, 'the inserted SHG is soft-deleted');
select isnt((select deleted_at from inst.institution_links where child_id = tests.id('N1')), null, 'with its link');
select is((select name_te from inst.institutions where id = tests.id('E1')), null, 'the filled Telugu name is removed again');
select is((select formed_on from inst.institutions where id = tests.id('E2')), '2019-01-01'::date, 'the replaced date is restored');
select ok(exists (select 1 from audit.events where action = 'import_rollback' and entity_id = tests.id('B1')::text), 'the rollback is in the audit log');

-- The same file again; then a later edit blocks the rollback.
select tests.authenticate_as('mod_a');
select tests.remember('B2', tests.xupload(tests.id('A'), 'inst.shg', (select v from t_ctx where k = 'headers'), (select v from t_ctx where k = 'rows')));
select isnt(tests.xmap(tests.id('A'), tests.id('B2'), (select v from t_ctx where k = 'mapping')), null, 'the same file can be imported again');
select is(tests.xaction(tests.id('A'), tests.id('B2'), 1), 'insert', 'the rolled-back SHG is new again (its code is free)');
select is(portal.exchange_decide(tests.dcode(tests.id('A')), tests.id('B2'), null, 'skip'), 2, 'Module Admin A skips both conflicts');
select tests.authenticate_as('pd_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B2')) ->> 'inserted', '1', 'PD A commits the second batch');
select tests.authenticate_as('mod_a');
select portal.inst_save(tests.dcode(tests.id('A')), tests.shg_by_code(tests.id('A'), 'SHG-201'), null, 'shg', tests.id('V1'), 'SHG-201', 'New Group renamed',
  null, '2020-02-01', 'active', tests.id('VO1'), null);
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.exchange_rollback(tests.dcode(tests.id('A')), tests.id('B2'), 'Too late')$$, '55000', null,
  'a record changed after the import: the batch can no longer be rolled back');
select is(tests.xstatus(tests.id('B2')), 'committed', 'and stays committed');

-- ===== separation of duties: the uploader commits alone only up to N written rows ==================
select tests.clear_authentication();
insert into core.settings (key, district_id, value, description)
values ('exchange.commit.self_max_rows', tests.id('A'), '0'::jsonb, 'test override');
select tests.authenticate_as('da_a');
select tests.remember('B3', tests.xupload(tests.id('A'), 'inst.shg', (select v from t_ctx where k = 'headers'),
  jsonb_build_array(jsonb_build_array('SHG-901', 'Self Group', '', tests.gname(tests.id('M1')), tests.gname(tests.id('V1')), '', '', 'VO-1', '', ''))));
select isnt(tests.xmap(tests.id('A'), tests.id('B3'), (select v from t_ctx where k = 'mapping')), null, 'District Admin A validates their own upload');
select throws_ok($$select portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B3'))$$, '42501', null,
  'District Admin A cannot commit their own batch above the limit');
select tests.authenticate_as('pd_a');
select is(portal.exchange_commit(tests.dcode(tests.id('A')), tests.id('B3')) ->> 'inserted', '1', 'a second person (PD A) commits it');

-- ===== discard and the limits ======================================================================
select tests.authenticate_as('mod_a');
select tests.remember('B4', tests.xupload(tests.id('A'), 'inst.shg', '["Name","Mandal"]', '[["Discard me","x"]]'));
select is(portal.exchange_discard(tests.dcode(tests.id('A')), tests.id('B4')), 'discarded', 'Module Admin A discards a batch');
select throws_ok($$select tests.xmap(tests.id('A'), tests.id('B4'), '{"name_en": "Name", "mandal": "Mandal"}')$$, '22023', null,
  'a discarded batch cannot be mapped');
select tests.clear_authentication();
insert into core.settings (key, district_id, value, description) values ('exchange.import.max_rows', tests.id('A'), '1'::jsonb, 'test override');
select tests.authenticate_as('mod_a');
select throws_ok($$select tests.xupload(tests.id('A'), 'inst.shg', '["Name"]', '[["a"],["b"]]')$$, '22023', null,
  'more rows than exchange.import.max_rows are refused');
select tests.clear_authentication();
delete from core.settings where key = 'exchange.import.max_rows' and district_id = tests.id('A');

-- ===== other types: ZS at district level, FPO with shareholders ===================================
select tests.authenticate_as('da_b');
select tests.remember('B5', tests.xupload(tests.id('B'), 'inst.zs', '["Code","Name"]', '[["ZS-B","Import ZS of B"]]'));
select isnt(tests.xmap(tests.id('B'), tests.id('B5'), '{"official_code": "Code", "name_en": "Name"}'), null, 'District Admin B validates a ZS file');
select is(tests.xaction(tests.id('B'), tests.id('B5'), 1), 'insert', 'a ZS needs no mandal (district level)');
select tests.clear_authentication();
insert into core.settings (key, district_id, value, description) values ('exchange.commit.self_max_rows', tests.id('B'), '5'::jsonb, 'test override');
select tests.authenticate_as('da_b');
select is(portal.exchange_commit(tests.dcode(tests.id('B')), tests.id('B5')) ->> 'inserted', '1', 'District Admin B commits a small batch alone');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('B')), 'zs', null, null, null, null, null, 10, 0)), 1::bigint, 'the ZS of B exists');
select tests.authenticate_as('mod_a');
select is((select count(*) from portal.inst_list(tests.dcode(tests.id('A')), 'zs', null, null, null, null, 'Import ZS of B', 10, 0)), 0::bigint,
  'and is invisible in district A');
select tests.remember('B6', tests.xupload(tests.id('A'), 'inst.fpo', '["Code","Name","Mandal","Shareholders","Women","As on","Form","Promoter"]',
  jsonb_build_array(jsonb_build_array('FPO-1', 'Import FPO', tests.glgd(tests.id('M1')), '600', '700', to_char(current_date - 10, 'YYYY-MM-DD'), 'producer company', 'MS-1'),
                    jsonb_build_array('FPO-2', 'District FPO', '', '', '', '', '', ''))));
select isnt(tests.xmap(tests.id('A'), tests.id('B6'), '{"official_code":"Code","name_en":"Name","mandal":"Mandal","shareholders_count":"Shareholders","women_shareholders_count":"Women","shareholders_as_of":"As on","legal_form":"Form","parent_code":"Promoter"}'),
  null, 'Module Admin A validates an FPO file');
select is(tests.xerrors(tests.id('A'), tests.id('B6'), 1), 'women_shareholders_count:range', 'more women shareholders than shareholders is an error');
select is(tests.xaction(tests.id('A'), tests.id('B6'), 2), 'insert', 'an FPO without mandal is placed at district level');

-- ===== RLS matrix on direct access (the target functions check their own permission) ==============
select tests.clear_authentication();
select tests.create_user('mod_x');  select tests.assign('mod_x', 'module_admin', tests.id('A'));
select tests.authenticate_as('apm_a');
select throws_ok($$select inst.exchange_stage(tests.id('B6'))$$, '42501', null, 'APM A cannot run a stage function directly');
select throws_ok($$select inst.exchange_commit(tests.id('B6'))$$, '42501', null, 'APM A cannot run a commit function directly');
select throws_ok($$select inst.exchange_rollback(tests.id('B2'))$$, '42501', null, 'APM A cannot run a rollback function directly');
select is((select count(*) from exchange.import_batches), 0::bigint, 'APM A reads no batch');
select throws_ok($$insert into exchange.import_batches (district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, headers)
                   values (tests.id('A'), 'inst.shg', 'district_register', 'x.csv', 'csv', repeat('ab', 32), 10, '["A"]')$$, '42501', null,
  'APM A cannot insert a batch (RLS)');
select tests.authenticate_as('mod_a');
select throws_ok($$select inst.exchange_commit(tests.id('B6'))$$, '42501', null, 'Module Admin A cannot commit directly either');
select throws_ok($$select inst.exchange_rollback(tests.id('B3'))$$, '42501', null, 'Module Admin A cannot roll back directly');
select throws_ok($$insert into exchange.templates (code, module_key, target, name_en, columns, read_permission, stage_function, commit_function, rollback_function)
                   values ('inst.fake', 'institutions', 'inst.institutions', 'Fake', '[{"key": "a", "type": "text", "label_en": "A"}]', 'inst.institution.read',
                           'inst.exchange_stage(uuid)', 'inst.exchange_commit(uuid)', 'inst.exchange_rollback(uuid)')$$, '42501', null,
  'only the Super Admin registers templates');
select is(tests.touch_sources(), 0,
  'only the Super Admin changes external systems');
select tests.authenticate_as('pd_b');
select throws_ok($$select inst.exchange_commit(tests.id('B6'))$$, '42501', null, 'PD B cannot commit a batch of district A');
select is((select count(*) from exchange.import_rows where batch_id = tests.id('B6')), 0::bigint, 'PD B reads no staged row of A');
select tests.authenticate_as('mod_x');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)) > 0, true, 'Module Admin A reads the batch history');
select is(portal.exchange_overview(tests.dcode(tests.id('A'))) #>> '{can,commit}', 'false', 'Module Admin A runs imports but does not commit');
select tests.authenticate_as('state');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)) > 0, true, 'State Admin reads batches of A');
select is(portal.exchange_overview(tests.dcode(tests.id('B'))) #>> '{can,commit}', 'true', 'State Admin may commit in any district');
select tests.authenticate_as('super');
select is((select count(*) from exchange.import_batches where id in (tests.id('B1'), tests.id('B5'), tests.id('B6'))), 3::bigint, 'Super Admin reads batches of both districts');
select tests.authenticate_as('ended_a');
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)), 0::bigint, 'ended assignment: no batch');

select * from finish();
rollback;
