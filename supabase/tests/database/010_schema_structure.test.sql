-- Structure: tables exist, RLS is on, the exact policy set per table, no delete path, comments, grants,
-- security-definer functions with a pinned search_path.
begin;
select no_plan();

-- Tables of the Phase 1 foundation (DATABASE_DESIGN §3.2).
select tables_are('core', array['districts', 'district_domains', 'modules', 'district_modules', 'delegation_policies', 'settings', 'feature_flags'], 'core tables');
select tables_are('geo', array['geo_units'], 'geo tables');
select tables_are('iam', array['permissions', 'roles', 'role_permissions', 'profiles', 'user_assignments', 'invitations', 'user_preferences'], 'iam tables');
select tables_are('portal', array[]::name[], 'portal holds functions only (ADR-22)');
select tables_are('authz', array['user_scopes'], 'authz tables');

-- RLS enabled on every table of every platform schema (partitions included).
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('core', 'geo', 'iam', 'authz', 'audit') and c.relkind in ('r', 'p') and not c.relrowsecurity),
  0::bigint, 'RLS is enabled on every table in core, geo, iam, authz and audit');

-- Exact policy sets: select/insert/update for authenticated; anon read only where the public site needs it.
select policies_are('core', 'districts', array['districts_select', 'districts_insert', 'districts_update', 'districts_public_select']);
select policies_are('core', 'district_domains', array['district_domains_select', 'district_domains_insert', 'district_domains_update', 'district_domains_public_select']);
select policies_are('core', 'modules', array['modules_select', 'modules_insert', 'modules_update']);
select policies_are('core', 'district_modules', array['district_modules_select', 'district_modules_insert', 'district_modules_update']);
select policies_are('core', 'delegation_policies', array['delegation_policies_select', 'delegation_policies_insert', 'delegation_policies_update']);
select policies_are('geo', 'geo_units', array['geo_units_select', 'geo_units_insert', 'geo_units_update']);
select policies_are('iam', 'permissions', array['permissions_select', 'permissions_insert', 'permissions_update']);
select policies_are('iam', 'roles', array['roles_select', 'roles_insert', 'roles_update']);
select policies_are('iam', 'role_permissions', array['role_permissions_select', 'role_permissions_insert', 'role_permissions_update']);
select policies_are('iam', 'profiles', array['profiles_select', 'profiles_insert', 'profiles_update']);
select policies_are('iam', 'user_assignments', array['user_assignments_select', 'user_assignments_insert', 'user_assignments_update']);
select policies_are('iam', 'invitations', array['invitations_select', 'invitations_insert', 'invitations_update']);
select policies_are('iam', 'user_preferences', array['user_preferences_select', 'user_preferences_insert', 'user_preferences_update']);
select policies_are('core', 'settings', array['settings_select', 'settings_insert', 'settings_update']);

select is(
  (select count(*) from pg_policies where schemaname in ('core', 'geo', 'iam') and cmd in ('DELETE', 'ALL')),
  0::bigint, 'no DELETE (or ALL) policy anywhere: deletes are soft (SECURITY_DESIGN §2.3)');

select is(
  (select count(*) from pg_policies
    where schemaname in ('core', 'geo', 'iam') and 'authenticated' = any (roles)
      and coalesce(qual, '') || coalesce(with_check, '') not like '%authz.%'),
  0::bigint, 'every authenticated policy goes through an authz.* function');

-- Grants: no DELETE for API roles; anon only on the public-site columns; nothing on audit/authz tables.
select is(
  (select count(*) from information_schema.role_table_grants
    where table_schema in ('core', 'geo', 'iam', 'authz', 'audit') and grantee in ('anon', 'authenticated')
      and privilege_type in ('DELETE', 'TRUNCATE')),
  0::bigint, 'anon and authenticated have no DELETE or TRUNCATE grant');
select ok(not has_table_privilege('anon', 'core.modules', 'select'), 'anon cannot read core.modules');
select ok(not has_schema_privilege('anon', 'iam', 'usage'), 'anon has no access to schema iam');
select ok(not has_schema_privilege('anon', 'geo', 'usage'), 'anon has no access to schema geo');
select ok(not has_table_privilege('authenticated', 'audit.events', 'select'), 'authenticated cannot read audit.events directly');
select ok(not has_table_privilege('authenticated', 'authz.user_scopes', 'select'), 'authenticated cannot read authz.user_scopes');
select ok(has_column_privilege('anon', 'core.districts', 'name_en', 'select'), 'anon may read the district display columns');
select ok(not has_column_privilege('anon', 'core.districts', 'created_by', 'select'), 'anon may not read housekeeping columns');

-- Comments on every table and column (DOCUMENTATION_STRATEGY §4).
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('core', 'geo', 'iam', 'authz', 'audit') and c.relkind in ('r', 'p') and not c.relispartition
      and obj_description(c.oid, 'pg_class') is null),
  0::bigint, 'every table has COMMENT ON');
select is(
  (select count(*) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('core', 'geo', 'iam', 'authz', 'audit') and c.relkind in ('r', 'p') and not c.relispartition
      and a.attnum > 0 and not a.attisdropped and col_description(c.oid, a.attnum) is null),
  0::bigint, 'every column has COMMENT ON');

-- authz functions: security definer with search_path pinned to ''.
select is(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'authz' and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype
      and (not p.prosecdef or not coalesce(p.proconfig, '{}') @> array['search_path=""'])),
  0::bigint, 'every authz function is SECURITY DEFINER with search_path = ''''');
select is_definer('authz', 'can', array['text', 'uuid', 'extensions.ltree'], 'authz.can is SECURITY DEFINER');
select function_returns('authz', 'can', array['text', 'uuid', 'extensions.ltree'], 'boolean', 'authz.can returns boolean');
select ok(not has_function_privilege('authenticated', 'authz.refresh_user_scopes(uuid)', 'execute'),
  'users cannot call authz.refresh_user_scopes');
select ok(not has_function_privilege('authenticated', 'audit.ensure_month_partitions(date, integer)', 'execute'),
  'users cannot create audit partitions');

-- Standard triggers on every table (housekeeping + audit), geo path trigger on geo_units.
select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('core', 'geo', 'iam') and c.relkind = 'r'
      and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                       where t.tgrelid = c.oid and p.proname = 'tg_row_change' and not t.tgisinternal)),
  0::bigint, 'every core/geo/iam table has the audit trigger');
select has_trigger('geo', 'geo_units', 'geo_units_20_path', 'geo_units has the path trigger');
select has_trigger('iam', 'invitations', 'invitations_10_geo_path', 'invitations has the geo_path trigger');
select ok(not has_column_privilege('authenticated', 'iam.invitations', 'token_hash', 'select'), 'authenticated cannot read invitation token hashes');
select ok(not has_schema_privilege('anon', 'portal', 'usage'), 'anon has no access to schema portal');
select ok(not has_function_privilege('authenticated', 'portal.accept_invitation(text, uuid, text)', 'execute'), 'users cannot call the service-only invitation acceptance');
select ok(not has_function_privilege('authenticated', 'portal.invitation_preview(text)', 'execute'), 'users cannot call the service-only invitation preview');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'portal' and p.prosecdef and p.proname not in ('my_context', 'invitation_preview', 'accept_invitation', 'add_user_complete', 'password_changed')), 0::bigint, 'portal functions are security invoker except my_context and the service-only functions');
select has_trigger('audit', 'events', 'events_append_only', 'audit.events has the append-only guard');

select * from finish();
rollback;
