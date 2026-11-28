-- Buyer hub slice 1 (DATABASE_DESIGN §14.6.1; ADR-19): structure, grants, seeds and the ADR-19 surface rules.
--  * every mkt table: RLS on, select / insert / update policies through authz, no delete policy or grant, comments;
--  * anon has no access to schema mkt at all (base tables, helpers);
--  * the contact columns have no select grant for signed-in users (column grants) and are redacted in the audit log;
--  * the public functions (public_site.buyer_lots / buyer_lot, authz.public_buyer_lots) return no producer, institution,
--    mandal, village or geography column; public_site stays anon-only and security invoker;
--  * permission codes, the module row, the reveal-level setting and the mkt_producer link role are seeded.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

-- ===== tables, RLS, policies ======================================================================
select tables_are('mkt', array['commodities', 'lots', 'lot_producers', 'buyers', 'enquiries', 'lot_matches'],
  'mkt holds the six slice-1 tables');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'mkt' and c.relkind = 'r' and not c.relrowsecurity), 0::bigint, 'RLS is enabled on every mkt table');
select is((select count(*) from pg_policies where schemaname = 'mkt' and cmd in ('DELETE', 'ALL')), 0::bigint, 'no delete policy in mkt');
select is((select count(*) from pg_policies where schemaname = 'mkt' and permissive = 'PERMISSIVE'), 18::bigint, 'select, insert and update policy on each of the six tables (plus the restrictive module policies, pgTAP 332)');
select is((select count(*) from pg_policies where schemaname = 'mkt' and coalesce(qual, '') || coalesce(with_check, '') not like '%authz.%'),
  0::bigint, 'every mkt policy goes through authz');
select is((select count(*) from pg_policies where schemaname = 'mkt' and 'anon' = any (roles)), 0::bigint, 'no mkt policy applies to anon');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'mkt' and grantee in ('anon', 'authenticated')
            and privilege_type in ('DELETE', 'TRUNCATE')), 0::bigint, 'no delete or truncate grant on mkt tables');
select is((select count(*) from information_schema.role_table_grants where table_schema = 'mkt' and grantee = 'anon'), 0::bigint,
  'anon has no table grant in mkt');
select is((select count(*) from information_schema.column_privileges where table_schema = 'mkt' and grantee = 'anon'), 0::bigint,
  'anon has no column grant in mkt');
select ok(not has_schema_privilege('anon', 'mkt', 'usage'), 'anon has no usage on schema mkt');
select ok(has_schema_privilege('authenticated', 'mkt', 'usage'), 'signed-in users reach mkt (RLS decides)');
select is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'mkt' and c.relkind = 'r' and obj_description(c.oid, 'pg_class') is null), 0::bigint, 'every mkt table has a comment');
select is((select count(*) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'mkt' and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped and col_description(c.oid, a.attnum) is null),
  0::bigint, 'every mkt column has a comment');
select is((select count(*) from information_schema.columns where table_schema = 'mkt'
            and column_name ~ '(aadhaar|aadhar|bank|account_no|ifsc|pan_no)'), 0::bigint, 'no Aadhaar, bank or PAN column in mkt');

-- Standard district columns and triggers on the five district tables.
select is((select count(*) from (values ('lots'), ('lot_producers'), ('buyers'), ('enquiries'), ('lot_matches')) t(name)
            cross join (values ('id'), ('district_id'), ('geo_unit_id'), ('geo_path'), ('record_status'), ('trust_level'), ('data_class'),
                               ('source_system'), ('source_record_id'), ('import_batch_id'), ('created_at'), ('created_by'),
                               ('updated_at'), ('updated_by'), ('row_version'), ('deleted_at')) c(col)
            where not exists (select 1 from information_schema.columns x
                               where x.table_schema = 'mkt' and x.table_name = t.name and x.column_name = c.col)), 0::bigint,
  'the five district tables carry every standard column');
select is((select count(*) from (values ('lots'), ('lot_producers'), ('buyers'), ('enquiries'), ('lot_matches'), ('commodities')) t(name)
            where not exists (select 1 from pg_trigger g join pg_class c on c.oid = g.tgrelid join pg_namespace n on n.oid = c.relnamespace
                                join pg_proc p on p.oid = g.tgfoid
                               where n.nspname = 'mkt' and c.relname = t.name and p.proname = 'tg_row_change')), 0::bigint,
  'every mkt table has the audit trigger');
select is((select count(*) from (values ('lots'), ('lot_producers'), ('buyers'), ('enquiries'), ('lot_matches')) t(name)
            where not exists (select 1 from pg_trigger g join pg_class c on c.oid = g.tgrelid join pg_namespace n on n.oid = c.relnamespace
                                join pg_proc p on p.oid = g.tgfoid
                               where n.nspname = 'mkt' and c.relname = t.name and p.proname = 'tg_set_geo_path')), 0::bigint,
  'every mkt district table has the geo_path trigger');
select col_not_null('mkt', 'lots', 'geo_unit_id', 'a lot has an internal place (drives RLS and the APM check)');
select has_check('mkt', 'lots', 'lots carry check constraints');
select ok(exists (select 1 from pg_constraint where conname = 'lots_quantity_rule'), 'the quantity rule is a check constraint');
select ok(exists (select 1 from pg_constraint where conname = 'lots_published_checked'), 'published-while-unchecked is refused by a constraint');

-- ===== contact columns ============================================================================
select ok(not has_column_privilege('authenticated', 'mkt.enquiries', 'contact_phone', 'select'), 'signed-in users cannot select an enquiry phone');
select ok(not has_column_privilege('authenticated', 'mkt.enquiries', 'contact_email', 'select'), 'signed-in users cannot select an enquiry e-mail');
select ok(not has_column_privilege('authenticated', 'mkt.enquiries', 'contact_name', 'select'), 'signed-in users cannot select an enquiry contact name');
select ok(not has_column_privilege('authenticated', 'mkt.buyers', 'contact_phone', 'select'), 'signed-in users cannot select a buyer phone');
select ok(not has_column_privilege('authenticated', 'mkt.buyers', 'contact_email', 'select'), 'signed-in users cannot select a buyer e-mail');
select ok(has_column_privilege('authenticated', 'mkt.enquiries', 'contact_phone_masked', 'select'), 'the masked phone is selectable');
select is(mkt.mask_phone('+91 98480 12345'), '••••••••2345', 'phone masked to the last four digits');
select is(mkt.mask_email('Rama@Example.com'), 'R•••@Example.com', 'e-mail masked to the first letter and the domain');
select is(mkt.mask_name('Ravi Kumar'), 'R•••', 'name masked to the first letter');
select ok((select pg_get_triggerdef(g.oid) from pg_trigger g where g.tgname = 'enquiries_90_audit') like '%contact_name,contact_phone,contact_email%',
  'the audit trigger redacts the enquiry contact');
select ok((select pg_get_triggerdef(g.oid) from pg_trigger g where g.tgname = 'buyers_90_audit') like '%contact_phone,contact_email%',
  'the audit trigger redacts the buyer contact');

-- ===== functions ==================================================================================
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.proname like 'mkt\_%'),
  23::bigint, 'twenty-three portal.mkt_* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'mkt\_%' and p.prosecdef), 0::bigint, 'every portal.mkt_* function is SECURITY INVOKER');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'mkt\_%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.mkt_* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'mkt\_%' and not has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users can call every portal.mkt_* function (RLS decides)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where (n.nspname = 'mkt' or (n.nspname = 'portal' and p.proname like 'mkt\_%') or p.proname = 'public_buyer_lots'
                   or (n.nspname = 'public_site' and p.proname like 'buyer\_lot%'))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']), 0::bigint, 'every market function pins search_path');
select is((select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'mkt' and p.prosecdef),
  array['record_history', 'reveal_contact', 'tg_enquiry_guard', 'tg_inherit_parent', 'tg_lot_cascade', 'tg_lot_guard'],
  'security definer only for the contact reveal, the history reader and the triggers');
select ok(not has_function_privilege('anon', 'mkt.reveal_contact(text, uuid)', 'execute'), 'anon cannot reveal a contact');
select ok(not has_function_privilege('anon', 'mkt.record_history(text, uuid)', 'execute'), 'anon cannot read market history');
select ok(not has_function_privilege('anon', 'mkt.public_lot_projection(uuid, text, boolean)', 'execute'), 'anon cannot call the projection directly');
select ok(has_function_privilege('anon', 'public_site.buyer_lots(text)', 'execute'), 'anon can list published lots');
select ok(has_function_privilege('anon', 'public_site.buyer_lot(text, text)', 'execute'), 'anon can read one published lot');
select ok(not has_function_privilege('authenticated', 'public_site.buyer_lots(text)', 'execute'), 'signed-in users do not use public_site');
select ok((select not p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public_site' and p.proname = 'buyer_lots'), 'public_site.buyer_lots is security invoker');
select ok((select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'authz' and p.proname = 'public_buyer_lots'), 'authz.public_buyer_lots is the one definer helper');
select ok(not has_function_privilege('authenticated', 'authz.public_buyer_lots(uuid, text)', 'execute'), 'signed-in users do not call the public helper');

-- ADR-19: no producer column in any public result.
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             cross join lateral unnest(p.proargnames, p.proargmodes::text[]) a(name, mode)
            where ((n.nspname = 'public_site' and p.proname in ('buyer_lots', 'buyer_lot'))
                   or (n.nspname = 'authz' and p.proname = 'public_buyer_lots')
                   or (n.nspname = 'mkt' and p.proname = 'public_lot_projection'))
              and a.mode in ('o', 't') and a.name ~ '(producer|institution|mandal|village|geo|share|match|enquir|note|verified_by|published_by|_by$|district_id|lot_id|^id$)'),
  0::bigint, 'the public functions return no producer, institution, mandal, village, geography, note, staff or id column');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public_site' and p.proname ~ '(enquir|submit)'), 0::bigint,
  'no public enquiry function in this slice (CLAUDE.md principle 10)');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'mkt' and p.proname = 'submit_enquiry'),
  'no mkt.submit_enquiry in this slice');
select ok(not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'mkt' and c.relkind = 'v'),
  'no view in mkt (the public surface is the definer helper, OPEN_DECISIONS #140)');

-- ===== seeds =======================================================================================
select is((select count(*) from iam.permissions where code like 'mkt.%' and module_key = 'market'), 13::bigint, 'thirteen mkt permission codes are seeded');
select ok(exists (select 1 from core.modules where key = 'market'), 'module market is registered');
select is(core.setting('mkt.buyer.reveal_level', null), '"district"'::jsonb, 'platform default reveal level: district');
select is((select count(*) from mkt.commodities), 0::bigint, 'the commodity register is seeded empty (no source lists commodities)');
select is((select count(*) from mkt.lots), 0::bigint, 'no lot is seeded');
select is((select count(*) from mkt.buyers), 0::bigint, 'no buyer is seeded');
select is((select array_agg(code::text order by code) from inst.institution_types where 'mkt_producer' = any (link_roles)),
  array['fpo', 'ms', 'shg', 'vo'], 'FPO, SHG, MS and VO may be lot producers (configuration)');
select is((select count(*) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id join iam.permissions p on p.code = rp.permission_code
            where r.key in ('crp', 'partner_user', 'viewer', 'content_editor') and p.code like 'mkt.%'), 0::bigint,
  'CRP, partner, viewer and website editor hold no mkt permission');
select is((select array_agg(r.key::text order by r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
             join iam.permissions p on p.code = rp.permission_code where p.code = 'mkt.lot.publish' and r.district_id is null),
  array['project_director'], 'only the PD template publishes lots');
select is((select array_agg(r.key::text order by r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
             join iam.permissions p on p.code = rp.permission_code where p.code = 'mkt.lot.check' and r.district_id is null),
  array['apm', 'project_director'], 'the APM and the PD templates check lots');
select is((select array_agg(r.key::text order by r.key) from iam.role_permissions rp join iam.roles r on r.id = rp.role_id
             join iam.permissions p on p.code = rp.permission_code where p.code = 'mkt.enquiry.reveal' and r.district_id is null),
  array['dpm', 'project_director'], 'the PD and DPM templates introduce (reveal)');

select * from finish();
rollback;
