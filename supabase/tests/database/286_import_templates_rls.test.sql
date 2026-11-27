-- RLS and permission matrix of the new import templates (DATABASE_DESIGN §9.1.1): role x own / other district x action
-- (see the template, upload, read the batch, validate, commit, roll back, call a target function directly). The target
-- functions are security definer and refuse callers without the permission even when called directly. No literals.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.usable(p_district uuid, p_template text)
returns boolean language sql stable set search_path = ''
as $$ select t.usable from portal.exchange_templates(tests.dcode(p_district)) t where t.code = p_template $$;
create or replace function tests.xupload(p_district uuid, p_template text)
returns uuid language sql volatile set search_path = ''
as $$
  select portal.exchange_upload(tests.dcode(p_district), p_template, 'district_register', 'm.csv', 'csv', repeat('78', 32), 100, null,
                                '["A"]', '[["x"]]')
$$;
create or replace function tests.try(p_sql text)
returns text language plpgsql volatile set search_path = ''
as $$ begin execute p_sql; return 'ok'; exception when others then return sqlstate; end $$;
grant execute on all functions in schema tests to authenticated, anon;

create temporary table t_tpl (code text primary key, fn text) on commit drop;
grant select on t_tpl to authenticated, anon;
insert into t_tpl values ('chc.centre', 'chc.exchange'), ('chc.equipment', 'chc.exchange'), ('ifc.cluster', 'ifc.exchange'), ('ifc.cluster_area', 'ifc.exchange'),
  ('proj.women_entrepreneur', 'proj.exchange_unit'), ('proj.target', 'proj.exchange_target'), ('proj.figure', 'proj.exchange_figure'),
  ('proj.figure_pair', 'proj.exchange_figure');

-- One uploaded batch per template in district A (DPM A).
select tests.authenticate_as('dpm_a');
select tests.remember('X:' || code, tests.xupload(tests.id('A'), code)) from t_tpl;
select is((select count(*) from portal.exchange_batches(tests.dcode(tests.id('A')), null)), 8::bigint, 'DPM A uploads a file for each of the eight templates');
select is((select count(*) from t_tpl where tests.usable(tests.id('A'), code)), 8::bigint, 'DPM A can use every new template');

-- ===== who sees and uses the templates (read permission of the target data) ======================
select tests.authenticate_as('ce_a');
select is((select count(*) from t_tpl where tests.usable(tests.id('A'), code)), 0::bigint, 'website editor A: no new template usable');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.exchange_templates(tests.dcode(tests.id('A'))) t where t.usable), 0::bigint, 'partner A: nothing usable');
select tests.authenticate_as('pd_a');
select is((select count(*) from t_tpl where tests.usable(tests.id('A'), code)), 8::bigint, 'PD A sees every template (reads the target data)');

-- ===== upload: exchange.import.run in the district ==============================================
select tests.authenticate_as('pd_a');
select is((select count(*) from t_tpl where tests.try(format('select tests.xupload(%L, %L)', tests.id('A'), code)) = '42501'), 8::bigint,
  'PD A cannot upload (no exchange.import.run)');
select tests.authenticate_as('apm_a');
select is((select count(*) from t_tpl where tests.try(format('select tests.xupload(%L, %L)', tests.id('A'), code)) = '42501'), 8::bigint,
  'APM A cannot upload');
select tests.authenticate_as('crp_a');
select is((select count(*) from t_tpl where tests.try(format('select tests.xupload(%L, %L)', tests.id('A'), code)) = '42501'), 8::bigint,
  'CRP A cannot upload');
select tests.authenticate_as('da_b');
select is((select count(*) from t_tpl where tests.try(format('select tests.xupload(%L, %L)', tests.id('A'), code)) = '42501'), 8::bigint,
  'District Admin B cannot upload into district A');
select is((select count(*) from t_tpl where tests.try(format('select tests.xupload(%L, %L)', tests.id('B'), code)) = 'ok'), 8::bigint,
  'District Admin B uploads into district B');

-- ===== batches of A are invisible outside A ======================================================
select is((select count(*) from exchange.import_batches b where b.district_id = tests.id('A')), 0::bigint, 'District Admin B reads no batch of A');
select tests.authenticate_as('pd_b');
select is((select count(*) from exchange.import_rows r where r.district_id = tests.id('A')), 0::bigint, 'PD B reads no staged row of A');
select tests.authenticate_as('apm_a');
select is((select count(*) from exchange.import_batches), 0::bigint, 'APM A reads no batch');

-- ===== direct calls of the target functions refuse callers without the permission ================
select tests.authenticate_as('apm_a');
select is((select count(*) from t_tpl where tests.try(format('select %s_stage(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'APM A: every stage function refuses (no exchange.import.run)');
select is((select count(*) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'APM A: every commit function refuses');
select is((select count(*) from t_tpl where tests.try(format('select %s_rollback(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'APM A: every rollback function refuses');
select tests.authenticate_as('pd_b');
select is((select count(*) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'PD B: no commit of a batch of A');
select tests.clear_authentication();
select tests.create_user('mod_a'); select tests.assign('mod_a', 'module_admin', tests.id('A')); -- uploads but cannot commit (the DPM may commit since OPEN_DECISIONS #281)
select tests.authenticate_as('mod_a');
select is((select count(*) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'Module Admin A: no commit without exchange.import.commit');
select tests.authenticate_as('pd_a');
select is((select count(*) from t_tpl where tests.try(format('select %s_stage(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'PD A: no validation without exchange.import.run');
-- PD A holds exchange.import.commit but none of the module write rights: every commit refuses on the write right.
select is((select count(*) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'PD A: every commit refuses (exchange.import.commit without the module''s write right)');
select tests.authenticate_as('da_a');
select is((select string_agg(code, ',' order by code) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '42501'),
  'chc.centre,chc.equipment,ifc.cluster,ifc.cluster_area,proj.women_entrepreneur',
  'District Admin A: commit right plus target.set and figures, not CHC / IFC / units (an uploaded batch then stops on its status)');
select is((select count(*) from t_tpl where code in ('proj.target', 'proj.figure', 'proj.figure_pair')
                                         and tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '22023'), 3::bigint,
  '... for targets and figures the refusal is the batch status, not the right');
select tests.authenticate_as('super');
select is((select count(*) from t_tpl where tests.try(format('select %s_commit(%L)', fn, tests.id('X:' || code))) = '22023'), 8::bigint,
  'Super Admin: every right; only the status (not validated) stops the commit');
select tests.authenticate_anon();
select is((select count(*) from t_tpl where tests.try(format('select %s_stage(%L)', fn, tests.id('X:' || code))) = '42501'), 8::bigint,
  'anon cannot call any target function');

select * from finish();
rollback;
