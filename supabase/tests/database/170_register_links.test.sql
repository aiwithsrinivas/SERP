-- Wave 1 links (DATABASE_DESIGN §4.5.1, §14.1.1, §14.4.1, §14.5.1; OPEN_DECISIONS #70, #82, #90-#94):
--  * the foreign keys chc.centres.managed_by_institution_id / ifc.clusters.linked_fpo_institution_id -> inst.institutions;
--  * the rule trigger inst.tg_institution_ref (same district, live, a type with the link role from configuration,
--    not dissolved / merged, readable by the user) as a role x district matrix through the portal save functions;
--  * the picker portal.inst_link_options (role filter from configuration, search, limit, RLS scope);
--  * the read functions returning the linked institution;
--  * proj.register_indicator_values: off by default (reference figures still shown), on per district, counts and members,
--    and the district-wide guard (a mandal-scoped reader never gets a mandal count as the district figure).
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast); indicator codes come
-- from inst.institution_types (configuration), never typed in an assertion except where the seed is the subject.
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('dpm_b');    select tests.assign('dpm_b', 'dpm', tests.id('B'));
select tests.create_user('anchor_a'); select tests.assign('anchor_a', 'ifc_anchor', tests.id('A'), tests.id('M1'));
select tests.create_user('apm2_a');   select tests.assign('apm2_a', 'apm', tests.id('A'), tests.id('M2'));

create or replace function tests.lk_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.lk_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.lk_rv(p_table text, p_id uuid)
returns integer language plpgsql stable security definer set search_path = ''
as $$
declare v integer;
begin
  if p_table = 'centre' then select row_version into v from chc.centres where id = p_id;
  else select row_version into v from ifc.clusters where id = p_id; end if;
  return v;
end $$;
create or replace function tests.lk_indicator(p_type text)
returns text language sql stable security definer set search_path = ''
as $$ select count_indicator_code from inst.institution_types where code = p_type $$;
create or replace function tests.lk_members_indicator()
returns text language sql stable security definer set search_path = ''
as $$ select members_indicator_code from inst.institution_types where details_kind = 'shg' and members_indicator_code is not null limit 1 $$;
create or replace function tests.lk_switch(p_district uuid, p_on boolean)
returns void language sql volatile security definer set search_path = ''
as $$
  insert into core.settings (key, district_id, value, description)
  values ('dashboard.register_counts.enabled', p_district, to_jsonb(p_on), 'test override')
  on conflict on constraint settings_key_district_uniq do update set value = excluded.value, deleted_at = null
$$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.lk_inst(p_district uuid, p_type text, p_unit uuid, p_name text, p_code text,
                                         p_details text default null, p_status text default 'active')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.inst_save(tests.lk_dcode(p_district), null, null, p_type, p_unit, p_code, p_name, null, null,
                                            p_status, null, p_details) $$;
create or replace function tests.lk_centre(p_district uuid, p_id uuid, p_unit uuid, p_inst uuid, p_kind text default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.chc_save_centre(tests.lk_dcode(p_district), p_id,
        case when p_id is null then null else tests.lk_rv('centre', p_id) end, 'Linked centre', null, p_unit, p_kind,
        null, null, null, null, 'operational', null, p_inst) $$;
create or replace function tests.lk_cluster(p_district uuid, p_id uuid, p_code text, p_mandal uuid, p_fpo uuid)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.ifc_save_cluster(tests.lk_dcode(p_district), p_id,
        case when p_id is null then null else tests.lk_rv('cluster', p_id) end, p_code, 'Cluster ' || p_code, null, 'I',
        p_mandal, 300, null, null, null, null, p_fpo) $$;
create or replace function tests.lk_options(p_district uuid, p_role text, p_search text default null, p_limit integer default null)
returns setof uuid language sql stable set search_path = ''
as $$ select id from portal.inst_link_options(tests.lk_dcode(p_district), p_role, p_search, p_limit) $$;
create or replace function tests.lk_value(p_district uuid, p_indicator text)
returns numeric language sql stable set search_path = ''
as $$ select value from proj.register_indicator_values(p_district) where indicator_code = p_indicator $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select col_is_fk('chc', 'centres', 'managed_by_institution_id', 'chc.centres.managed_by_institution_id is a foreign key');
select fk_ok('chc', 'centres', 'managed_by_institution_id', 'inst', 'institutions', 'id', 'and it references inst.institutions(id)');
select col_is_fk('ifc', 'clusters', 'linked_fpo_institution_id', 'ifc.clusters.linked_fpo_institution_id is a foreign key');
select fk_ok('ifc', 'clusters', 'linked_fpo_institution_id', 'inst', 'institutions', 'id', 'and it references inst.institutions(id)');
select is((select count(*) from pg_constraint where conname in ('centres_managed_by_institution_fk', 'clusters_linked_fpo_institution_fk')
            and convalidated), 2::bigint, 'both foreign keys are validated');
select has_trigger('chc', 'centres', 'centres_04_institution', 'chc.centres has the institution link rule');
select has_trigger('ifc', 'clusters', 'clusters_04_institution', 'ifc.clusters has the institution link rule');
select has_column('inst', 'institution_types', 'link_roles', 'institution types carry link roles (configuration)');
select has_column('inst', 'institution_types', 'count_indicator_code', 'institution types name the indicator that counts them');
select has_column('inst', 'institution_types', 'members_indicator_code', 'and the indicator that sums their members');
select ok((select p.prosecdef from pg_proc p where p.oid = 'inst.tg_institution_ref()'::regprocedure),
  'the link rule is security definer (the rules do not depend on what the caller sees)');
select ok(not has_function_privilege('anon', 'portal.inst_link_options(text, text, text, integer)', 'execute'), 'anon cannot list pickable institutions');
select ok(has_function_privilege('authenticated', 'portal.inst_link_options(text, text, text, integer)', 'execute'), 'signed-in users can (RLS decides)');
select ok(not (select p.prosecdef from pg_proc p where p.oid = 'portal.inst_link_options(text, text, text, integer)'::regprocedure),
  'the picker is security invoker');
select ok(not (select p.prosecdef from pg_proc p where p.oid = 'proj.register_indicator_values(uuid)'::regprocedure),
  'register_indicator_values stays security invoker (register RLS applies)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname in ('chc_centres', 'chc_save_centre', 'ifc_clusters', 'ifc_save_cluster')),
  4::bigint, 'the replaced portal functions exist once each (no overload left behind)');
select is((select array_agg(code order by sort_order) from inst.institution_types where 'chc_manager' = any (link_roles)),
  array['ms', 'vo', 'fpo'], 'configuration: CHC managers are MS, VO and FPO');
select is((select array_agg(code order by sort_order) from inst.institution_types where 'ifc_fpo' = any (link_roles)),
  array['fpo'], 'configuration: the IFC link is an FPO');
select is((select count(*) from inst.institution_types t where t.count_indicator_code is not null
            and not exists (select 1 from config.indicators i where i.code = t.count_indicator_code and i.method = 'register')), 0::bigint,
  'every configured count indicator exists in the registry with method register');
select is((select count(*) from inst.institution_types t where t.members_indicator_code is not null
            and not exists (select 1 from config.indicators i where i.code = t.members_indicator_code and i.method = 'register')), 0::bigint,
  'the members indicator exists in the registry with method register');
select is((select count(*) from config.indicators where method = 'register'), 6::bigint, 'six cbo indicators are register-backed (seed)');
select is((select value from core.settings where key = 'dashboard.register_counts.enabled' and district_id is null), 'false'::jsonb,
  'platform default: register counts are off');

-- ===== institutions to link (district A by its DPM, district B by its DPM) =======================
select tests.authenticate_as('dpm_a');
select tests.remember('FPO1', tests.lk_inst(tests.id('A'), 'fpo', tests.id('M1'), 'Link FPO one', 'LK-FPO-1'));
select tests.remember('FPO2', tests.lk_inst(tests.id('A'), 'fpo', tests.id('M2'), 'Link FPO two', 'LK-FPO-2'));
select tests.remember('FPOX', tests.lk_inst(tests.id('A'), 'fpo', tests.id('M1'), 'Link FPO dissolved', 'LK-FPO-X', null, 'dissolved'));
select tests.remember('VO1', tests.lk_inst(tests.id('A'), 'vo', tests.id('V1'), 'Link VO one', 'LK-VO-1'));
select tests.remember('MS1', tests.lk_inst(tests.id('A'), 'ms', tests.id('M1'), 'Link MS one', 'LK-MS-1'));
select tests.remember('FPG1', tests.lk_inst(tests.id('A'), 'fpg', tests.id('V1'), 'Link FPG one', null));
select tests.remember('SHG1', tests.lk_inst(tests.id('A'), 'shg', tests.id('V1'), 'Link SHG one', 'LK-SHG-1',
  json_build_object('members_count', 12, 'members_as_of', tests.lk_today() - 10)::text));
select tests.remember('SHG2', tests.lk_inst(tests.id('A'), 'shg', tests.id('V1'), 'Link SHG two', 'LK-SHG-2',
  json_build_object('members_count', 10, 'members_as_of', tests.lk_today() - 3)::text));
select tests.remember('SHG3', tests.lk_inst(tests.id('A'), 'shg', tests.id('V2'), 'Link SHG three', 'LK-SHG-3'));
select tests.remember('SHGD', tests.lk_inst(tests.id('A'), 'shg', tests.id('V2'), 'Link SHG dormant', 'LK-SHG-D',
  json_build_object('members_count', 99, 'members_as_of', tests.lk_today())::text, 'dormant'));
select tests.authenticate_as('dpm_b');
select tests.remember('FPOB', tests.lk_inst(tests.id('B'), 'fpo', tests.id('MB1'), 'Link FPO of B', 'LK-FPO-B'));

-- ===== the picker =================================================================================
select tests.authenticate_as('dpm_a');
select set_eq($$select tests.lk_options(tests.id('A'), 'ifc_fpo')$$, array[tests.id('FPO1'), tests.id('FPO2')],
  'DPM A, ifc_fpo: the live FPOs of A (not the dissolved one, not B''s, no other type)');
select set_eq($$select tests.lk_options(tests.id('A'), 'chc_manager')$$, array[tests.id('MS1'), tests.id('VO1'), tests.id('FPO1'), tests.id('FPO2')],
  'DPM A, chc_manager: MS, VO and FPOs (types from configuration; no FPG or SHG)');
select set_eq($$select tests.lk_options(tests.id('A'), 'chc_manager', 'fpo-2')$$, array[tests.id('FPO2')], 'search by official code');
select set_eq($$select tests.lk_options(tests.id('A'), 'chc_manager', 'vo one')$$, array[tests.id('VO1')], 'search by name');
select is((select count(*) from tests.lk_options(tests.id('A'), 'chc_manager', '%')), 0::bigint, 'a LIKE wildcard is searched as text');
select is((select count(*) from tests.lk_options(tests.id('A'), 'chc_manager', null, 1)), 1::bigint, 'the limit is applied');
select is((select count(*) from tests.lk_options(tests.id('A'), 'no_such_role')), 0::bigint, 'an unknown role offers nothing');
select is((select count(*) from tests.lk_options(tests.id('B'), 'ifc_fpo')), 0::bigint, 'DPM A: nothing of B');
select tests.authenticate_as('apm_a');
select set_eq($$select tests.lk_options(tests.id('A'), 'chc_manager')$$, array[tests.id('MS1'), tests.id('VO1'), tests.id('FPO1')],
  'APM A (mandal M1): only what their scope reads (not the FPO of M2)');
select tests.authenticate_as('pd_b');
select set_eq($$select tests.lk_options(tests.id('B'), 'ifc_fpo')$$, array[tests.id('FPOB')], 'PD B: the FPO of B');
select is((select count(*) from tests.lk_options(tests.id('A'), 'ifc_fpo')), 0::bigint, 'PD B: nothing of A');
select tests.authenticate_as('ce_a');
select is((select count(*) from tests.lk_options(tests.id('A'), 'ifc_fpo')), 0::bigint, 'Content editor A (no institution read): nothing');

-- ===== CHC: link rules, role x district ===========================================================
select tests.authenticate_as('dpm_a');
select tests.remember('C1', tests.lk_centre(tests.id('A'), null, tests.id('V1'), tests.id('FPO1'), 'other'));
select is((select managed_by_institution_id from chc.centres where id = tests.id('C1')), tests.id('FPO1'), 'DPM A: a centre is registered with its FPO');
select is((select managed_by_kind from chc.centres where id = tests.id('C1')), 'fpo', 'the linked institution''s type sets the kind');
select is((select managed_by_name_en from portal.chc_centres(tests.lk_dcode(tests.id('A')), tests.id('C1'))), 'Link FPO one',
  'chc_centres returns the linked institution''s name');
select is((select managed_by_type from portal.chc_centres(tests.lk_dcode(tests.id('A')), tests.id('C1'))), 'fpo', 'and its type');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('VO1'))$$, 'DPM A: relinks it to a VO');
select is((select managed_by_kind from chc.centres where id = tests.id('C1')), 'vo', 'the kind follows the VO');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('MS1'))$$, 'DPM A: or to an MS');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('FPG1'))$$, '23514', null,
  'an FPG cannot run a CHC (type without the chc_manager role)');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('SHG1'))$$, '23514', null,
  'an SHG cannot run a CHC');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('FPOB'))$$, '23514', null,
  'an institution of another district is refused');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('FPOX'))$$, '23514', null,
  'a dissolved institution cannot be linked');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), gen_random_uuid())$$, '23514', null,
  'an unknown id is refused');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), null)$$, 'unlinking is allowed');
select is((select managed_by_institution_id from chc.centres where id = tests.id('C1')), null, 'the centre is not linked any more');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('FPO1'))$$, 'linked again to FPO one');

select tests.authenticate_as('dpm_b');
select throws_ok($$select tests.lk_centre(tests.id('B'), null, tests.id('MB1'), tests.id('FPO1'))$$, '23514', null,
  'DPM B: cannot link a centre of B to an FPO of A');
select lives_ok($$select tests.remember('CB', tests.lk_centre(tests.id('B'), null, tests.id('MB1'), tests.id('FPOB')))$$,
  'DPM B: links a centre of B to the FPO of B');

select tests.authenticate_as('apm_a');
select throws_ok($$select tests.lk_centre(tests.id('A'), null, tests.id('M1'), tests.id('FPO1'))$$, '42501', null,
  'APM A: cannot register a centre (no chc.centre.create), linked or not');
select tests.authenticate_as('anchor_a');
select lives_ok($$select tests.remember('C2', tests.lk_centre(tests.id('A'), null, tests.id('M1'), tests.id('FPO1')))$$,
  'IFC Anchor A (M1): registers a centre in own mandal linked to an FPO they read');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C2'), tests.id('M1'), tests.id('FPO2'))$$, '23514', null,
  'IFC Anchor A (M1): cannot link the FPO of M2 (not readable in their scope)');
select tests.authenticate_as('apm_a');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C2'), tests.id('M1'), tests.id('FPO1'))$$,
  'APM A: edits a linked centre of own mandal (link unchanged)');
select tests.authenticate_as('dpm_a');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C2'), tests.id('M1'), tests.id('FPO2'))$$,
  'DPM A (district-wide): links the M1 centre to the FPO placed in M2');
select tests.authenticate_as('apm_a');
select is((select managed_by_institution_id from portal.chc_centres(tests.lk_dcode(tests.id('A')), tests.id('C2'))), tests.id('FPO2'),
  'APM A: sees that the centre is linked');
select is((select managed_by_name_en from portal.chc_centres(tests.lk_dcode(tests.id('A')), tests.id('C2'))), null,
  'but not the name of an institution outside their scope (RLS)');
select lives_ok($$select tests.lk_centre(tests.id('A'), tests.id('C2'), tests.id('M1'), tests.id('FPO2'))$$,
  'APM A: can still save the centre: an unchanged link is not re-checked');
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.lk_centre(tests.id('A'), tests.id('C1'), tests.id('V1'), tests.id('VO1'))$$, '42501', null,
  'PD A: cannot change a centre (no chc.centre.update)');
select tests.authenticate_as('da_a');
select is((select managed_by_name_en from portal.chc_centres(tests.lk_dcode(tests.id('A')), tests.id('C1'))), 'Link FPO one',
  'District Admin A: reads the linked FPO');
select tests.authenticate_as('super');
select throws_ok($$select tests.lk_centre(tests.id('B'), tests.id('CB'), tests.id('MB1'), tests.id('FPO1'))$$, '23514', null,
  'Super Admin: the same-district rule holds for everyone');

-- Direct writes are checked too (the rule is in the database, not only in the portal functions).
select tests.clear_authentication();
select throws_ok($$update chc.centres set managed_by_institution_id = tests.id('FPOB') where id = tests.id('C1')$$, '23514', null,
  'system process: a direct cross-district link is refused');
select throws_ok($$update chc.centres set district_id = tests.id('B') where id = tests.id('C1')$$, '23514', null,
  'moving a linked centre to another district is refused');
update inst.institutions set deleted_at = now(), record_status = 'deleted' where id = tests.id('MS1');
select throws_ok($$update chc.centres set managed_by_institution_id = tests.id('MS1') where id = tests.id('C1')$$, '23514', null,
  'a deleted institution cannot be linked');
select throws_ok($$insert into chc.centres (district_id, geo_unit_id, name_en, managed_by_institution_id)
                   values (tests.id('A'), tests.id('M1'), 'FK test', '00000000-0000-0000-0000-000000000001')$$, '23514', null,
  'an id that is no institution is refused (rule first, foreign key behind it)');

-- ===== IFC: the linked FPO =========================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('K1', tests.lk_cluster(tests.id('A'), null, 'LK-1', tests.id('M1'), tests.id('FPO1')));
select is((select linked_fpo_name_en from portal.ifc_clusters(tests.lk_dcode(tests.id('A')), tests.id('K1'))), 'Link FPO one',
  'DPM A: a cluster is registered with its FPO; ifc_clusters returns the name');
select is((select linked_fpo_type from portal.ifc_clusters(tests.lk_dcode(tests.id('A')), tests.id('K1'))), 'fpo', 'and the type');
select throws_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M1'), tests.id('VO1'))$$, '23514', null,
  'a VO cannot be the FPO of a cluster (type without the ifc_fpo role)');
select throws_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M1'), tests.id('FPOB'))$$, '23514', null,
  'the FPO of another district is refused');
select throws_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M1'), tests.id('FPOX'))$$, '23514', null,
  'a dissolved FPO is refused');
select lives_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M1'), tests.id('FPO2'))$$,
  'DPM A: changes the linked FPO');
select tests.authenticate_as('anchor_a');
select lives_ok($$select tests.lk_cluster(tests.id('A'), null, 'LK-2', tests.id('M1'), tests.id('FPO1'))$$,
  'IFC Anchor A (M1): registers a cluster of own mandal linked to an FPO they read');
select throws_ok($$select tests.lk_cluster(tests.id('A'), null, 'LK-3', tests.id('M1'), tests.id('FPO2'))$$, '23514', null,
  'IFC Anchor A (M1): not to the FPO of M2 (not readable in their scope)');
select tests.authenticate_as('apm2_a');
select throws_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M2'), tests.id('FPO2'))$$, 'P0002', null,
  'APM of M2: the M1 cluster is not in their scope');
select tests.authenticate_as('dpm_b');
select throws_ok($$select tests.lk_cluster(tests.id('B'), null, 'LK-B', tests.id('MB1'), tests.id('FPO1'))$$, '23514', null,
  'DPM B: cannot link a cluster of B to an FPO of A');
select lives_ok($$select tests.lk_cluster(tests.id('B'), null, 'LK-B', tests.id('MB1'), tests.id('FPOB'))$$, 'DPM B: links to the FPO of B');
select is((select count(*) from portal.ifc_clusters(tests.lk_dcode(tests.id('A')), null)), 0::bigint, 'DPM B: sees no cluster of A');

-- A later change of the institution keeps the link (history), and it is shown with its status.
select tests.clear_authentication();
update inst.institutions set status = 'dormant' where id = tests.id('FPO2');
select tests.authenticate_as('dpm_a');
select is((select linked_fpo_status from portal.ifc_clusters(tests.lk_dcode(tests.id('A')), tests.id('K1'))), 'dormant',
  'the linked FPO''s status is shown');
select lives_ok($$select tests.lk_cluster(tests.id('A'), tests.id('K1'), 'LK-1', tests.id('M1'), tests.id('FPO2'))$$,
  'a dormant FPO stays linkable');

-- ===== register counts ============================================================================
-- Off by default: nothing from the registers, and the reference figures still show (district B has them).
select tests.authenticate_as('pd_a');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'off (platform default): no register rows for A');
select tests.authenticate_as('pd_b');
select is((select count(*) from proj.register_indicator_values(tests.id('B'))), 0::bigint, 'off: no register rows for B');
select is((select trust_level from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  'reference', 'off: B''s SHG tile shows the SERP reference figure');

-- On for A only.
select tests.lk_switch(tests.id('A'), true);
select tests.authenticate_as('pd_a');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('shg')), 3::numeric, 'on: PD A counts the active live SHGs of A (dormant left out)');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('vo')), 1::numeric, 'VOs of A');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('ms')), 0::numeric, 'MSs of A (the deleted one is left out; zero is a value)');
select is(tests.lk_value(tests.id('A'), tests.lk_members_indicator()), 22::numeric, 'members: the sum of the counts of active SHGs (12 + 10)');
select is((select as_of from proj.register_indicator_values(tests.id('A')) where indicator_code = tests.lk_members_indicator()),
  tests.lk_today() - 3, 'members as of the latest count date');
select is((select as_of from proj.register_indicator_values(tests.id('A')) where indicator_code = tests.lk_indicator('shg')),
  tests.lk_today(), 'counts as of today');
select ok((select source_note_en from proj.register_indicator_values(tests.id('A')) where indicator_code = tests.lk_indicator('shg'))
  like 'Counted from the Institution Registry%', 'the source note says where the count comes from');
select ok((select source_note_en from proj.register_indicator_values(tests.id('A')) where indicator_code = tests.lk_members_indicator())
  like '%2 of 3 active records%', 'the members note says how many SHGs have a count');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 6::bigint, 'one row per configured indicator');
select is((select trust_level || '/' || source_system || '/' || (report_id is null)::text from portal.dashboard_values(tests.lk_dcode(tests.id('A')))
            where scope = 'district' and indicator_code = tests.lk_indicator('shg')), 'reported/register/true',
  'the tile shows the register value: trust reported, source register, no source row');
select is((select value from portal.dashboard_values(tests.lk_dcode(tests.id('A'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  3::numeric, 'with the live count');
select is((select count(*) from proj.register_indicator_values(tests.id('B'))), 0::bigint, 'PD A: nothing of B');
select tests.authenticate_as('dpm_a');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('shg')), 3::numeric, 'DPM A (district-wide): the same count');
select tests.authenticate_as('da_a');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('shg')), 3::numeric, 'District Admin A: the same count');

-- Partial scope: readers below district level get nothing (never a mandal count as the district figure).
select tests.authenticate_as('apm_a');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'APM A (mandal scope): no register rows');
select tests.authenticate_as('crp_a');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'CRP A (village scope): no register rows');
select tests.authenticate_as('anchor_a');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'IFC Anchor A (mandal scope): no register rows');
select tests.authenticate_as('ce_a');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'Content editor A (no institution read): no rows');
select tests.authenticate_as('pd_b');
select is((select count(*) from proj.register_indicator_values(tests.id('A'))), 0::bigint, 'PD B: no register rows of A');
select is((select trust_level from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  'reference', 'B (still off): the reference figure, untouched by A''s switch');

-- On for B too: the register value comes first and the reference stays as an alternative.
select tests.lk_switch(tests.id('B'), true);
select tests.authenticate_as('pd_b');
select is((select source_system from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  'register', 'B on: the register count is shown');
select is((select value from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  0::numeric, 'B has no SHG records yet: zero (the district switched it on)');
select ok((select alternatives @> '[{"trust_level": "reference"}]'::jsonb from portal.dashboard_values(tests.lk_dcode(tests.id('B')))
            where scope = 'district' and indicator_code = tests.lk_indicator('shg')), 'the SERP reference figure is kept as an alternative');
select is((select count(*) from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_members_indicator()
            and source_system = 'register'), 0::bigint, 'no member counts in B: no register value for members (the reference stays)');

-- Switched off again: back to the reference.
select tests.lk_switch(tests.id('B'), false);
select is((select trust_level from portal.dashboard_values(tests.lk_dcode(tests.id('B'))) where scope = 'district' and indicator_code = tests.lk_indicator('shg')),
  'reference', 'B off again: the reference figure');

-- An indicator whose method is not register is never served from the register.
select tests.clear_authentication();
update config.indicators set method = 'aggregate' where code = tests.lk_indicator('vo');
select tests.authenticate_as('pd_a');
select is(tests.lk_value(tests.id('A'), tests.lk_indicator('vo')), null, 'method aggregate: no register value');

select * from finish();
rollback;
