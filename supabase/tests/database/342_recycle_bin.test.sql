-- Recycle bin: the registry and who may see and restore what (DATABASE_DESIGN §11.2; OPEN_DECISIONS #387-#393; migration
-- 20261201300100_core_recycle_bin.sql). config.recycle_bin_tables is configuration (structure, RLS, catalogue checks);
-- portal.recycle_items lists soft-deleted rows under each table's own RLS; portal.recycle_restore needs core.recycle.restore
-- with the delegated recycle_bin.restore AND the registry's restore permission over the row. The matrix role x district x
-- action, the delegation deny exception, and "Delete" of a product draft into the bin. Pilots come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.rb_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.rb_category()
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> 0 ->> 'key' $$;
-- A product written as the table owner (a system load), optionally soft-deleted.
create or replace function tests.rb_product(p_district uuid, p_slug text, p_status text, p_deleted boolean)
returns uuid language plpgsql volatile security definer set search_path = ''
as $$
declare v uuid;
begin
  insert into content.products (district_id, slug, category, name_en, producer_type, producer_consent_recorded_at, status, source_system)
  values (p_district, p_slug, tests.rb_category(), 'Bin ' || p_slug, 'shg', now(), p_status, 'test') returning id into v;
  if p_deleted then update content.products set deleted_at = now() - interval '1 day' where id = v; end if;
  return v;
end;
$$;
create or replace function tests.rb_seen(p_district uuid)
returns text[] language sql volatile set search_path = ''
as $$
  select coalesce(array_agg(f.key order by f.key), '{}'::text[])
    from portal.recycle_items(tests.rb_code(p_district), null, null, null, 100) i
    join tests.fixture f on f.id = i.id and f.key like 'rb%'
$$;
create or replace function tests.rb_live(p_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select deleted_at is null from content.products where id = p_id $$;
grant execute on all functions in schema tests to authenticated, anon;

select tests.remember('rbA', tests.rb_product(tests.id('A'), 'bin-a', 'draft', true));
select tests.remember('rbA2', tests.rb_product(tests.id('A'), 'bin-a2', 'draft', true));
select tests.remember('rbB', tests.rb_product(tests.id('B'), 'bin-b', 'draft', true));
select tests.remember('liveA', tests.rb_product(tests.id('A'), 'live-a', 'draft', false));
select tests.remember('liveA2', tests.rb_product(tests.id('A'), 'live-a2', 'draft', false));
select tests.remember('pubA', tests.rb_product(tests.id('A'), 'pub-a', 'published', false));

-- ===== structure =================================================================================
select has_table('config', 'recycle_bin_tables', 'config.recycle_bin_tables exists');
select ok((select relrowsecurity from pg_class where oid = 'config.recycle_bin_tables'::regclass), 'RLS on config.recycle_bin_tables');
select is((select count(*) from pg_policies where schemaname = 'config' and tablename = 'recycle_bin_tables' and cmd in ('SELECT', 'INSERT', 'UPDATE')),
  3::bigint, 'select, insert and update policies');
select is((select count(*) from pg_policies where schemaname = 'config' and tablename = 'recycle_bin_tables' and cmd in ('DELETE', 'ALL')), 0::bigint, 'no delete policy');
select has_trigger('config', 'recycle_bin_tables', 'recycle_bin_tables_90_audit', 'the registry is audited');
select ok(obj_description('config.recycle_bin_tables'::regclass, 'pg_class') is not null, 'the registry has a comment');
select is((select count(*) from pg_attribute a where a.attrelid = 'config.recycle_bin_tables'::regclass and a.attnum > 0 and not a.attisdropped
             and col_description(a.attrelid, a.attnum) is null), 0::bigint, 'every registry column has a comment');
select ok(not exists (select 1 from information_schema.tables where table_schema = 'core' and table_name = 'recycle_bin'),
  'core.recycle_bin is not created (registry + functions instead, OPEN_DECISIONS #387)');
select ok((select count(*) from config.recycle_bin_tables where enabled) between 4 and 6, 'four to six tables are registered');
select is((select count(*) from config.recycle_bin_tables r where not exists (select 1 from iam.permissions p where p.code = r.restore_permission)),
  0::bigint, 'every restore permission is a real permission code');
select is((select count(*) from config.recycle_bin_tables r where not exists (select 1 from core.modules m where m.key = r.module_key)),
  0::bigint, 'every registry module is a real module');
select ok(exists (select 1 from iam.permissions where code = 'core.recycle.restore'), 'core.recycle.restore is seeded');
select ok(exists (select 1 from config.delegable_capabilities where code = 'recycle_bin.restore'), 'recycle_bin.restore is a delegable capability');
select ok(exists (select 1 from config.setting_definitions where key = 'recycle_bin.retention_days' and value_type = 'integer'),
  'recycle_bin.retention_days is described');
select is(core.setting('recycle_bin.retention_days'), '30'::jsonb, 'the retention is seeded as 30 days');
select is((select prosecdef from pg_proc where oid = 'portal.recycle_restore(text, text, uuid, text)'::regprocedure), false, 'restore is security invoker');
select is((select prosecdef from pg_proc where oid = 'portal.recycle_items(text, text, timestamptz, uuid, integer)'::regprocedure), false, 'the list is security invoker');
select ok(not has_function_privilege('authenticated', 'core.recycle_purge_row(text, uuid)', 'execute'), 'signed-in users cannot call the internal purge');
select ok(not has_function_privilege('anon', 'portal.recycle_restore(text, text, uuid, text)', 'execute'), 'anon cannot restore');

-- The catalogue check: only real tables and columns.
select throws_ok($$insert into config.recycle_bin_tables (table_name, module_key, name_en, restore_permission, title_column)
  values ('content.no_such_table', 'content', 'X', 'content.page.update', 'name_en')$$, '23514', null, 'registry: a missing table is refused');
select throws_ok($$insert into config.recycle_bin_tables (table_name, module_key, name_en, restore_permission, title_column)
  values ('content.posts', 'content', 'X', 'content.page.update', 'no_such_column')$$, '23514', null, 'registry: a missing column is refused');
select throws_ok($$insert into config.recycle_bin_tables (table_name, module_key, name_en, restore_permission, title_column)
  values ('core.settings', 'core', 'X', 'core.setting.update', 'key')$$, '23514', null, 'registry: a table without geo_path is refused');
select tests.authenticate_as('da_a');
select throws_ok($$insert into config.recycle_bin_tables (table_name, module_key, name_en, restore_permission, title_column)
  values ('content.posts', 'content', 'Post', 'content.page.update', 'title_en')$$, '42501', null, 'DA A: cannot change the registry (Super Admin only)');
select ok((select count(*) from portal.recycle_tables()) >= 4, 'DA A: reads the registered types');
select tests.clear_authentication();

-- ===== who sees the bin ==========================================================================
select tests.authenticate_as('da_a');
select is(tests.rb_seen(tests.id('A')), array['rbA', 'rbA2'], 'DA A: the deleted products of A, not B''s');
select is((select bool_and(can_restore) from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products', null, null, 100) i
             join tests.fixture f on f.id = i.id and f.key like 'rb%'), true, 'DA A: may restore them');
select is((select count(*) from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products', null, null, 100) i where i.id = tests.id('liveA')),
  0::bigint, 'live records are not in the bin');
select ok((select purge_after from portal.recycle_items(tests.rb_code(tests.id('A')), null, null, null, 100) where id = tests.id('rbA'))
          between now() + interval '28 days' and now() + interval '30 days', 'the purge date is deleted_at + 30 days');
select is((portal.recycle_scope(tests.rb_code(tests.id('A'))) ->> 'restore')::boolean, true, 'DA A: scope restore');
select is((portal.recycle_scope(tests.rb_code(tests.id('A'))) ->> 'purge')::boolean, false, 'DA A: no permanent deletion');
select throws_ok($$select * from portal.recycle_items(tests.rb_code(tests.id('B')), null, null, null, 30)$$, '42501', null, 'DA A: the bin of B is refused');
select tests.clear_authentication();

select tests.authenticate_as('da_b');
select is(tests.rb_seen(tests.id('B')), array['rbB'], 'DA B: only B''s deleted product');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select throws_ok($$select * from portal.recycle_items(tests.rb_code(tests.id('A')), null, null, null, 30)$$, '42501', null, 'PD A: no core.recycle.restore');
select is((portal.recycle_scope(tests.rb_code(tests.id('A'))) ->> 'restore')::boolean, false, 'PD A: scope says no');
select tests.clear_authentication();
select tests.authenticate_as('dpm_a');
select throws_ok($$select * from portal.recycle_items(tests.rb_code(tests.id('A')), null, null, null, 30)$$, '42501', null, 'DPM A: refused');
select tests.clear_authentication();
select tests.authenticate_as('crp_a');
select throws_ok($$select * from portal.recycle_items(tests.rb_code(tests.id('A')), null, null, null, 30)$$, '42501', null, 'CRP A: refused');
select tests.clear_authentication();

select tests.authenticate_as('state');
select is(tests.rb_seen(tests.id('A')), array['rbA', 'rbA2'], 'State Admin: sees the bin of A');
select is((select bool_or(can_restore) from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products', null, null, 100)), false,
  'State Admin: may not restore products (no content.page.update)');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('rbA'), null)$$, '42501', null,
  'State Admin: restore refused (the registry''s restore permission)');
select tests.clear_authentication();

select tests.authenticate_as('super');
select is(tests.rb_seen(tests.id('A')), array['rbA', 'rbA2'], 'Super Admin: sees the bin of A');
select is((portal.recycle_scope(tests.rb_code(tests.id('A'))) ->> 'purge')::boolean, true, 'Super Admin: may delete permanently');
select tests.clear_authentication();

-- Keyset: two pages of one, newest deletion first.
select tests.authenticate_as('da_a');
create temporary table rb_pages (n integer, id uuid, at timestamptz) on commit drop;
grant all on rb_pages to authenticated;
insert into rb_pages select 1, i.id, i.deleted_at from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products', null, null, 1) i;
insert into rb_pages select 2, i.id, i.deleted_at from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products',
  (select at from rb_pages where n = 1), (select id from rb_pages where n = 1), 1) i;
select is((select count(distinct id) from rb_pages), 2::bigint, 'keyset: two different rows on two pages');
select throws_ok($$select * from portal.recycle_items(tests.rb_code(tests.id('A')), null, now(), null, 30)$$, '22023', null, 'a cursor needs both parts');

-- ===== restore: the matrix =======================================================================
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.no_such', tests.id('rbA'), null)$$, '22023', null,
  'an unregistered type cannot be restored');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('rbB'), null)$$, 'P0002', null,
  'DA A: a B record is not found');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('liveA'), null)$$, '22023', null,
  'a live record is not in the bin');
select is(portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('rbA'), 'deleted by mistake'), 'content.products',
  'DA A: restores a deleted product of A');
select tests.clear_authentication();
select ok(tests.rb_live(tests.id('rbA')), 'the product is live again');
select is((select after ->> 'reason' from audit.events where action = 'recycle_restored' and entity_id = tests.id('rbA')::text
             and actor_user_id = tests.uid('da_a')), 'deleted by mistake', 'the restore is in the audit log with its reason');
select ok(exists (select 1 from audit.events where action = 'update' and entity_type = 'content.products' and entity_id = tests.id('rbA')::text
                    and after ? 'deleted_at' and after -> 'deleted_at' = 'null'::jsonb), 'the row change is audited by the trigger too');

select tests.authenticate_as('pd_a');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('rbA2'), null)$$, '42501', null,
  'PD A: restore refused');
select tests.clear_authentication();
select tests.authenticate_as('da_b');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('B')), 'content.products', tests.id('rbA2'), null)$$, 'P0002', null,
  'DA B: an A record through B is not found');
select tests.clear_authentication();
select ok(not tests.rb_live(tests.id('rbA2')), 'refused restores changed nothing');

-- A district deny exception for the District Admin takes the restore away in that district.
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('recycle_bin.restore', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: the State restores here');
select tests.authenticate_as('da_a');
select is((portal.recycle_scope(tests.rb_code(tests.id('A'))) ->> 'restore')::boolean, false, 'DA A with a deny exception: scope says no');
select is((select bool_or(can_restore) from portal.recycle_items(tests.rb_code(tests.id('A')), null, null, null, 100)), false,
  'DA A with a deny exception: no row restorable');
select throws_ok($$select portal.recycle_restore(tests.rb_code(tests.id('A')), 'content.products', tests.id('rbA2'), null)$$, '42501', null,
  'DA A with a deny exception: restore refused');
select tests.clear_authentication();
update core.delegation_policies set deleted_at = now() where capability = 'recycle_bin.restore' and district_id = tests.id('A');

-- ===== Delete a product (Website Manager) ========================================================
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.product_delete(tests.rb_code(tests.id('A')), tests.id('liveA'), '  ')$$, '22023', null, 'delete needs a reason');
select ok(portal.product_delete(tests.rb_code(tests.id('A')), tests.id('liveA'), 'entered twice'), 'DPM A: deletes a draft');
select throws_ok($$select portal.product_delete(tests.rb_code(tests.id('A')), tests.id('pubA'), 'x')$$, '22023', null, 'a published product cannot be deleted');
select throws_ok($$select portal.product_delete(tests.rb_code(tests.id('A')), tests.id('liveA'), 'again')$$, 'P0002', null, 'a deleted product is not found again');
select tests.clear_authentication();
select ok(not tests.rb_live(tests.id('liveA')), 'the draft is soft-deleted');
select is((select after ->> 'reason' from audit.events where action = 'content_deleted' and entity_id = tests.id('liveA')::text), 'entered twice',
  'the delete is in the audit log with its reason');
select tests.authenticate_as('da_a');
select ok(tests.id('liveA') = any (select id from portal.recycle_items(tests.rb_code(tests.id('A')), 'content.products', null, null, 100)),
  'DA A: the deleted draft is in the bin');
select tests.clear_authentication();
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.product_delete(tests.rb_code(tests.id('A')), tests.id('liveA2'), 'x')$$, '42501', null, 'PD A: no content.page.update, no delete');
select tests.clear_authentication();
select tests.authenticate_as('da_b');
select throws_ok($$select portal.product_delete(tests.rb_code(tests.id('B')), tests.id('liveA2'), 'x')$$, 'P0002', null, 'DA B: an A product is not found');
select tests.clear_authentication();
select ok(tests.rb_live(tests.id('liveA2')), 'refused deletes changed nothing');

select * from finish();
rollback;
