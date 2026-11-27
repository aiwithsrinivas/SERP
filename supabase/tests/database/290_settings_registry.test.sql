-- Settings registry (migration 20261130500000_config_settings_registry.sql; DATABASE_DESIGN §7.1): structure of
-- config.setting_definitions and config.delegable_capabilities, every seeded key described with a real module and permission,
-- and the database value check (core.setting_value_problem + the core.settings validation trigger). No district literal.
begin;
select no_plan();
select tests.setup_cast();

-- Rows changed by a statement run as the current identity (RLS applies: security invoker).
create or replace function tests.st_rows(p_sql text)
returns bigint language plpgsql set search_path = ''
as $f$ declare n bigint; begin execute p_sql; get diagnostics n = row_count; return n; end $f$;
grant execute on function tests.st_rows(text) to authenticated;

-- ===== structure =================================================================================
select has_table('config', 'setting_definitions', 'config.setting_definitions exists');
select has_table('config', 'delegable_capabilities', 'config.delegable_capabilities exists');
select ok((select relrowsecurity from pg_class where oid = 'config.setting_definitions'::regclass), 'RLS on config.setting_definitions');
select ok((select relrowsecurity from pg_class where oid = 'config.delegable_capabilities'::regclass), 'RLS on config.delegable_capabilities');
select ok(obj_description('config.setting_definitions'::regclass, 'pg_class') is not null, 'setting_definitions has a table comment');
select is((select count(*) from pg_attribute a where a.attrelid = 'config.setting_definitions'::regclass and a.attnum > 0 and not a.attisdropped
             and col_description(a.attrelid, a.attnum) is null), 0::bigint, 'every setting_definitions column has a comment');
select is((select count(*) from pg_attribute a where a.attrelid = 'config.delegable_capabilities'::regclass and a.attnum > 0 and not a.attisdropped
             and col_description(a.attrelid, a.attnum) is null), 0::bigint, 'every delegable_capabilities column has a comment');
select has_trigger('core', 'settings', 'settings_20_validate', 'core.settings has the validation trigger');
select has_trigger('config', 'setting_definitions', 'setting_definitions_90_audit', 'setting_definitions is audited');
select has_trigger('config', 'delegable_capabilities', 'delegable_capabilities_90_audit', 'delegable_capabilities is audited');
select has_column('config', 'designations', 'suggestion_confirmed_by', 'designations record who confirmed');
select has_column('config', 'designations', 'suggestion_confirmed_at', 'designations record when');

-- ===== seeded catalogue ==========================================================================
select is((select count(*) from core.settings s where s.district_id is null
             and not exists (select 1 from config.setting_definitions d where d.key = s.key)), 0::bigint,
          'every seeded platform setting has a definition');
select is((select count(*) from config.setting_definitions d where not exists (select 1 from core.modules m where m.key = d.module_key)),
          0::bigint, 'every definition names a registered module');
select is((select count(*) from config.delegable_capabilities c where not exists (select 1 from core.modules m where m.key = c.module_key)),
          0::bigint, 'every capability names a registered module');
select is((select count(*) from config.setting_definitions d where d.district_permission is not null
             and not exists (select 1 from iam.permissions p where p.code = d.district_permission)), 0::bigint,
          'every district permission of a definition exists in iam.permissions');
select is((select count(*) from core.settings s join config.setting_definitions d on d.key = s.key
            where s.deleted_at is null and core.setting_value_problem(s.key, s.value) is not null), 0::bigint,
          'every seeded value (platform and district) is valid for its definition');
select is((select editable_in_portal from config.setting_definitions where key = 'demo.data.present'), false,
          'demo.data.present is not editable in the portal');
select is((select district_override from config.setting_definitions where key = 'exchange.import.max_rows'), false,
          'exchange.import.max_rows is platform-wide only');
select is((select count(*) from core.delegation_policies d where d.capability like 'settings.write:%' and d.deleted_at is null
             and not exists (select 1 from config.setting_definitions s where 'settings.write:' || s.key = d.capability
                               and s.district_override and s.district_permission is not null)), 0::bigint,
          'every seeded settings.write:<key> delegation names a district-overridable setting');
select is((select count(*) from config.delegable_capabilities where code in
             ('district.create', 'module.enable', 'user.manage', 'role.create', 'programme.enable', 'programme.catalogue.manage', 'target.set', 'designation.confirm')),
          8::bigint, 'the capabilities checked by authz.delegated so far are catalogued');
select is((select count(*) from core.delegation_policies d where d.deleted_at is null and d.capability not like 'settings.write:%'
             and not exists (select 1 from config.delegable_capabilities c where c.code = d.capability)), 0::bigint,
          'every seeded delegation capability is in the catalogue');

-- ===== value check ===============================================================================
select is(core.setting_value_problem('inst.completeness.low_threshold', '70'), null, 'integer in range: valid');
select is(core.setting_value_problem('inst.completeness.low_threshold', '101'), 'range', 'integer above the range: range');
select is(core.setting_value_problem('inst.completeness.low_threshold', '-1'), 'range', 'integer below the range: range');
select is(core.setting_value_problem('inst.completeness.low_threshold', '70.5'), 'type', 'a fraction is not an integer');
select is(core.setting_value_problem('inst.completeness.low_threshold', '"70"'), 'type', 'a string is not an integer');
select is(core.setting_value_problem('inst.completeness.low_threshold', 'null'), 'required', 'null for a not-nullable setting');
select is(core.setting_value_problem('public_site.enabled', 'true'), null, 'boolean: valid');
select is(core.setting_value_problem('public_site.enabled', '"yes"'), 'type', 'boolean: a string is not valid');
select is(core.setting_value_problem('mkt.buyer.reveal_level', '"state"'), null, 'enum: an allowed value');
select is(core.setting_value_problem('mkt.buyer.reveal_level', '"mandal"'), 'allowed', 'enum: a finer level is not allowed (ADR-19)');
select is(core.setting_value_problem('public_site.grievance_url', 'null'), null, 'url: null allowed (nullable)');
select is(core.setting_value_problem('public_site.grievance_url', '"https://example.invalid/pgrs"'), null, 'url: https');
select is(core.setting_value_problem('public_site.grievance_url', '"http://example.invalid"'), 'format', 'url: http refused');
select is(core.setting_value_problem('public_site.helpline', '"1800 000 000"'), null, 'phone: digits and spaces');
select is(core.setting_value_problem('public_site.helpline', '"call us"'), 'format', 'phone: words refused');
select is(core.setting_value_problem('public_site.helpline', '"   "'), 'required', 'phone: blank refused');
select is(core.setting_value_problem('exchange.import.max_bytes', '6000000'), 'range', 'max bytes above 5 MiB refused');
select is(core.setting_value_problem('auth.signin.backoff', '{"free_failures": 5}'), null, 'json: an object');
select is(core.setting_value_problem('auth.signin.backoff', '5'), 'type', 'json: a number is not an object');
select is(core.setting_value_problem('no.such.key', '"anything"'), null, 'a key without a definition is not checked');

-- The trigger refuses invalid values whoever writes them (here the database owner, who bypasses RLS).
select throws_ok($$insert into core.settings (key, district_id, value) values ('inst.completeness.low_threshold', tests.id('A'), '150')$$,
                 '22023', null, 'trigger: an out-of-range district value is refused even for the owner');
select throws_ok($$update core.settings set value = '"mandal"' where key = 'mkt.buyer.reveal_level' and district_id is null$$,
                 '22023', null, 'trigger: an unknown enum value is refused');
select lives_ok($$insert into core.settings (key, district_id, value) values ('inst.completeness.low_threshold', tests.id('A'), '80')$$,
                'trigger: a valid district value is accepted');
select lives_ok($$update core.settings set value = '"x"', deleted_at = now() where key = 'inst.completeness.low_threshold' and district_id = tests.id('A')$$,
                'trigger: a removed (soft-deleted) row is not checked');

-- ===== RLS on the catalogue tables ===============================================================
select tests.authenticate_as('pd_a');
select ok((select count(*) from config.setting_definitions) >= 13, 'PD A (member): reads the settings catalogue');
select ok((select count(*) from config.delegable_capabilities) >= 8, 'PD A (member): reads the capability catalogue');
select is(tests.st_rows($q$update config.setting_definitions set label_en = 'x' where key = 'public_site.enabled'$q$),
          0::bigint, 'PD A: cannot change a definition');
select throws_ok($$insert into config.delegable_capabilities (code, module_key, name_en) values ('x.y', 'core', 'X')$$, '42501', null,
                 'PD A: cannot add a capability');
select tests.clear_authentication();

select tests.authenticate_as('state');
select is(tests.st_rows($q$update config.setting_definitions set label_en = 'x' where key = 'public_site.enabled'$q$),
          0::bigint, 'State Admin: cannot change a definition');
select tests.clear_authentication();

select tests.authenticate_as('nobody');
select is((select count(*) from config.setting_definitions), 0::bigint, 'a user without a role sees no definitions');
select tests.clear_authentication();

select tests.authenticate_as('super');
select is(tests.st_rows($q$update config.setting_definitions set help_en = help_en || ' ' where key = 'public_site.enabled'$q$),
          1::bigint, 'Super Admin: changes a definition');
select tests.clear_authentication();
select ok(exists (select 1 from audit.events e where e.entity_type = 'config.setting_definitions' and e.entity_id = 'public_site.enabled'
                    and e.action = 'update'), 'the definition change is audited');

select * from finish();
rollback;
