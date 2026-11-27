-- SHG product catalogue slice 1 (DATABASE_DESIGN §10.3): structure. The table, its standard and workflow columns, RLS
-- and policies, the trigger chain (geo path, producer link, rules, workflow guard, housekeeping, audit), comments, anon
-- column grants (never the producer link, the consent record or staff columns), the functions (security invoker, pinned
-- search_path, who may call them), the configuration (category list, link role) and the mkt.lots.product_id foreign key.
begin;
select no_plan();

select has_table('content', 'products', 'content.products exists');
select columns_are('content', 'products', array[
  'id', 'district_id', 'geo_unit_id', 'geo_path', 'slug', 'category', 'name_en', 'name_te', 'te_working_translation',
  'description_en', 'description_te', 'unit_en', 'unit_te', 'price_inr', 'min_order_en', 'min_order_te', 'availability_en',
  'availability_te', 'producer_type', 'producer_institution_id', 'producer_consent_recorded_at', 'note_en', 'note_te',
  'image_media_id', 'sort_order', 'status', 'approved_by', 'approved_at', 'published_by', 'published_at', 'record_status',
  'trust_level', 'data_class', 'source_system', 'source_record_id', 'import_batch_id', 'created_at', 'created_by',
  'updated_at', 'updated_by', 'row_version', 'deleted_at'], 'content.products columns (DATABASE_DESIGN §10.3)');
select col_not_null('content', 'products', 'district_id', 'district_id is required (tenant)');
select col_is_null('content', 'products', 'price_inr', 'price is optional (null = price on request)');
select col_hasnt_default('content', 'products', 'price_inr', 'price has no default (never pre-filled)');
select col_hasnt_default('content', 'products', 'min_order_en', 'minimum order has no default (never pre-filled)');
select col_type_is('content', 'products', 'price_inr', 'numeric(12,2)', 'price is numeric(12,2) rupees');
select col_default_is('content', 'products', 'status', 'draft', 'a product starts as a draft');
select col_default_is('content', 'products', 'trust_level', 'reported'::core.trust_level, 'trust starts at reported');
select ok((select c.relrowsecurity from pg_class c where c.oid = 'content.products'::regclass), 'RLS is enabled on content.products');
select policies_are('content', 'products', array['products_select', 'products_insert', 'products_update', 'products_public_select']);
select is((select count(*) from pg_policies where schemaname = 'content' and tablename = 'products' and cmd in ('DELETE', 'ALL')),
  0::bigint, 'no delete policy (soft delete)');
select is((select count(*) from pg_policies where schemaname = 'content' and tablename = 'products' and 'authenticated' = any (roles)
            and coalesce(qual, with_check, '') not like '%authz.can(%'), 0::bigint, 'every staff policy goes through authz.can');
select is((select qual from pg_policies where schemaname = 'content' and tablename = 'products' and policyname = 'products_public_select'),
  '((status = ''published''::text) AND (deleted_at IS NULL) AND authz.public_site_enabled(district_id))',
  'anon policy: published, not deleted, site switched on');
select triggers_are('content', 'products', array['products_05_geo_path', 'products_07_producer', 'products_08_rules',
  'products_10_workflow', 'products_20_housekeeping', 'products_90_audit'], 'trigger chain of content.products');
select is((select p.proname from pg_trigger t join pg_proc p on p.oid = t.tgfoid
            where t.tgrelid = 'content.products'::regclass and t.tgname = 'products_10_workflow'),
  'tg_workflow_guard', 'the shared content workflow guard is reused');
select is((select p.proname from pg_trigger t join pg_proc p on p.oid = t.tgfoid
            where t.tgrelid = 'content.products'::regclass and t.tgname = 'products_90_audit'),
  'tg_row_change', 'audit trigger');
select is((select p.proname from pg_trigger t join pg_proc p on p.oid = t.tgfoid
            where t.tgrelid = 'content.products'::regclass and t.tgname = 'products_05_geo_path'),
  'tg_set_geo_path', 'geo path trigger');
select has_index('content', 'products', 'products_slug_idx', 'slug is unique per district among live rows');
select has_index('content', 'products', 'products_source_idx', 'source record id is unique per source');

-- Comments on the table and every column.
select isnt(obj_description('content.products'::regclass, 'pg_class'), null, 'table comment');
select is((select count(*) from information_schema.columns c
            where c.table_schema = 'content' and c.table_name = 'products'
              and col_description('content.products'::regclass, c.ordinal_position::int) is null),
  0::bigint, 'every column has a comment');

-- Grants: staff select/insert/update; no delete; anon public columns only.
select ok(has_table_privilege('authenticated', 'content.products', 'select'), 'authenticated may select (RLS decides)');
select ok(has_table_privilege('authenticated', 'content.products', 'insert'), 'authenticated may insert (RLS decides)');
select ok(not has_table_privilege('authenticated', 'content.products', 'delete'), 'no delete grant to staff');
select ok(not has_table_privilege('anon', 'content.products', 'delete'), 'no delete grant to anon');
select ok(not has_table_privilege('anon', 'content.products', 'insert'), 'anon cannot insert');
select ok(not has_table_privilege('anon', 'content.products', 'update'), 'anon cannot update');
select ok(has_column_privilege('anon', 'content.products', 'name_en', 'select'), 'anon reads the name');
select ok(has_column_privilege('anon', 'content.products', 'price_inr', 'select'), 'anon reads the price');
select ok(has_column_privilege('anon', 'content.products', 'producer_type', 'select'), 'anon reads the producer type');
select ok(not has_column_privilege('anon', 'content.products', 'producer_institution_id', 'select'), 'anon NEVER reads the producer link (ADR-19)');
select ok(not has_column_privilege('anon', 'content.products', 'producer_consent_recorded_at', 'select'), 'anon never reads the consent record');
select ok(not has_column_privilege('anon', 'content.products', 'te_working_translation', 'select'), 'anon does not read the translation flag');
select ok(not has_column_privilege('anon', 'content.products', 'created_by', 'select'), 'anon cannot read who created a product');
select ok(not has_column_privilege('anon', 'content.products', 'approved_by', 'select'), 'anon cannot read who approved a product');
select ok(not has_column_privilege('anon', 'content.products', 'source_record_id', 'select'), 'anon cannot read the source record');

-- Functions.
select has_function('portal', 'product_save', 'portal.product_save exists');
select has_function('portal', 'product_transition', array['text', 'uuid', 'text', 'text'], 'portal.product_transition exists');
select has_function('portal', 'products', array['text', 'uuid'], 'portal.products exists');
select has_function('public_site', 'products', array['text'], 'public_site.products exists');
select has_function('public_site', 'product', array['text', 'text'], 'public_site.product exists');
select has_function('public_site', 'product_categories', array['text'], 'public_site.product_categories exists');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname in ('product_categories', 'product_counts', 'products', 'product_save',
                                                           'product_transition', 'product_queue', 'product_history')),
  7::bigint, 'seven portal.product* functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('portal', 'public_site') and (p.proname like 'product%') and p.prosecdef),
  0::bigint, 'every portal and public_site product function is SECURITY INVOKER (RLS decides every row)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where ((n.nspname in ('portal', 'public_site') and p.proname like 'product%')
                   or (n.nspname = 'content' and p.proname in ('product_history', 'product_category_keys', 'tg_product_rules', 'slugify')))
              and not coalesce(p.proconfig, '{}') @> array['search_path=""']),
  0::bigint, 'every new function pins search_path');
select ok((select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'content' and p.proname = 'product_history'), 'content.product_history is security definer (reads audit.events)');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'portal' and p.proname like 'product%' and has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon cannot call any portal.product* function');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public_site' and p.proname like 'product%' and has_function_privilege('authenticated', p.oid, 'execute')),
  0::bigint, 'signed-in users do not call the public product functions');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public_site' and p.proname like 'product%' and not has_function_privilege('anon', p.oid, 'execute')),
  0::bigint, 'anon can call every public product function');
select ok(not has_function_privilege('anon', 'content.product_history(uuid, uuid)', 'execute'), 'anon cannot read product history');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public_site' and p.proname like 'product%'
              and pg_get_function_result(p.oid) ~ '(producer_institution|consent|_by\M|source_)'),
  0::bigint, 'no public product function returns the producer link, consent, staff stamps or source columns');

-- Configuration.
select is(jsonb_typeof(core.setting('public_site.product_categories', null)), 'array', 'the category list is seeded (platform default)');
select is(jsonb_array_length(core.setting('public_site.product_categories', null)), 16, '16 seeded categories (from the DRDA list)');
select is((select count(*) from jsonb_array_elements(core.setting('public_site.product_categories', null)) e
            where (e ->> 'key') !~ '^[a-z][a-z0-9_]{0,39}$' or e ->> 'name_en' is null or e ->> 'name_te' is null),
  0::bigint, 'every seeded category has a key and English and Telugu names');
select ok(starts_with('public_site.product_categories', 'public_site.'), 'the category list is a public_site.* setting (authz.public_setting)');
select set_eq($$select code from inst.institution_types where 'product_producer' = any (link_roles)$$,
  array['shg', 'fpo', 'vo'], 'SHG, FPO and VO records may be linked as producers (link role product_producer)');
select fk_ok('mkt', 'lots', 'product_id', 'content', 'products', 'id');

select * from finish();
rollback;
