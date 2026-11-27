-- Who may write which setting in which district (DATABASE_DESIGN §7.1; ADR-11; OPEN_DECISIONS #300-#319): the
-- authz.can_write_setting matrix (role × district × key), the portal.settings_* functions (list, save, reset to default,
-- history), optimistic locking and the audit trail. Seeded delegation: settings.write:inst.completeness.low_threshold for
-- the State Admin (all districts) and the District Admin (own district); settings.write:mkt.buyer.reveal_level for the PD
-- and the District Admin. Pilots come from configuration (tests.setup_cast); no district literal.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.sw_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== structure =================================================================================
select has_function('portal', 'settings_list', array['text'], 'portal.settings_list(text) exists');
select has_function('portal', 'settings_save', array['text', 'text', 'text', 'text', 'integer'], 'portal.settings_save exists');
select has_function('portal', 'settings_reset', array['text', 'text', 'integer'], 'portal.settings_reset exists');
select has_function('portal', 'settings_history', array['text', 'text'], 'portal.settings_history exists');
select is((select prosecdef from pg_proc where oid = 'portal.settings_save(text, text, text, text, integer)'::regprocedure), false,
          'portal.settings_save is security invoker');
select is((select prosecdef from pg_proc where oid = 'portal.settings_list(text)'::regprocedure), false, 'portal.settings_list is security invoker');
select ok(not has_function_privilege('anon', 'portal.settings_save(text, text, text, text, integer)', 'execute'), 'anon may not save settings');

-- ===== the write matrix ==========================================================================
-- Super Admin: platform rows and any district, except keys not editable in the portal and district rows of platform-wide keys.
select tests.authenticate_as('super');
select ok(authz.can_write_setting('inst.completeness.low_threshold', null), 'Super Admin: platform default');
select ok(authz.can_write_setting('inst.completeness.low_threshold', tests.id('B')), 'Super Admin: any district');
select ok(authz.can_write_setting('public_site.enabled', tests.id('A')), 'Super Admin: a district switch nobody else holds');
select ok(not authz.can_write_setting('exchange.import.max_rows', tests.id('A')), 'Super Admin: no district row for a platform-wide key');
select ok(authz.can_write_setting('exchange.import.max_rows', null), 'Super Admin: the platform-wide key itself');
select ok(not authz.can_write_setting('demo.data.present', tests.id('A')), 'Super Admin: demo.data.present is never written through RLS');
select ok(not authz.can_write_setting('auth.signin.backoff', null), 'Super Admin: a json setting not editable in the portal');
select ok(authz.can_write_setting('no.such.key', null), 'Super Admin: a key without a definition stays Super Admin only (unchanged)');
select tests.clear_authentication();

select tests.authenticate_as('state');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', null), 'State Admin: never a platform default');
select ok(authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'State Admin: delegated threshold in A');
select ok(authz.can_write_setting('inst.completeness.low_threshold', tests.id('B')), 'State Admin: delegated threshold in B');
select ok(not authz.can_write_setting('mkt.buyer.reveal_level', tests.id('A')), 'State Admin: reveal level not delegated to the State Admin');
select ok(not authz.can_write_setting('no.such.key', tests.id('A')), 'State Admin: a key without a definition');
select tests.clear_authentication();

select tests.authenticate_as('da_a');
select ok(authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'DA A: delegated threshold in A');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', tests.id('B')), 'DA A: not in B');
select ok(authz.can_write_setting('mkt.buyer.reveal_level', tests.id('A')), 'DA A: delegated reveal level in A');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', null), 'DA A: never a platform default');
select ok(not authz.can_write_setting('exchange.import.max_rows', tests.id('A')), 'DA A: refused a platform-wide key');
select ok(not authz.can_write_setting('public_site.enabled', tests.id('A')), 'DA A: the site switch is not delegated (Super Admin)');
select ok(not authz.can_write_setting('public_site.helpline', tests.id('A')), 'DA A: the helpline is not delegated (OPEN_DECISIONS #56 stays open)');
select ok(not authz.can_write_setting('dashboard.register_counts.enabled', tests.id('A')), 'DA A: register counts switch is not delegated (#94)');
select ok(not authz.can_write_setting('demo.data.present', tests.id('A')), 'DA A: demo.data.present');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select ok(authz.can_write_setting('mkt.buyer.reveal_level', tests.id('A')), 'PD A: delegated reveal level in A (mkt.cfg)');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'PD A: threshold not delegated to the PD');
select ok(not authz.can_write_setting('mkt.buyer.reveal_level', tests.id('B')), 'PD A: not in B');
select tests.clear_authentication();

select tests.authenticate_as('dpm_a');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'DPM A: no core.setting.update');
select ok(not authz.can_write_setting('mkt.buyer.reveal_level', tests.id('A')), 'DPM A: no core.setting.update');
select tests.clear_authentication();

select tests.authenticate_as('apm_a');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'APM A (mandal): nothing');
select tests.clear_authentication();

select tests.authenticate_as('ended_a');
select ok(not authz.can_write_setting('mkt.buyer.reveal_level', tests.id('A')), 'ended PD assignment: nothing');
select tests.clear_authentication();

-- A district deny exception (Super Admin) takes the power away in that district only.
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('settings.write:inst.completeness.low_threshold', tests.role_id('district_admin'), tests.id('B'), 'deny', 'test: the State sets it here');
select tests.authenticate_as('da_b');
select ok(not authz.can_write_setting('inst.completeness.low_threshold', tests.id('B')), 'DA B: denied by the district exception');
select ok(authz.can_write_setting('mkt.buyer.reveal_level', tests.id('B')), 'DA B: other keys unaffected');
select tests.clear_authentication();
select tests.authenticate_as('da_a');
select ok(authz.can_write_setting('inst.completeness.low_threshold', tests.id('A')), 'DA A: the exception of B does not leak to A');
select tests.clear_authentication();

-- ===== portal.settings_list ======================================================================
select tests.authenticate_as('da_a');
select ok((select count(*) from portal.settings_list(tests.sw_code(tests.id('A')))) >= 14, 'DA A: lists every setting');
select is((select can_write_district from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'inst.completeness.low_threshold'),
          true, 'list: DA A may write the threshold here');
select is((select can_write_platform from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'inst.completeness.low_threshold'),
          false, 'list: DA A may not write the platform default');
select is((select can_write_district from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'exchange.import.max_rows'),
          false, 'list: platform-wide key has no district editor');
select is((select effective_value from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'inst.completeness.low_threshold'),
          '70'::jsonb, 'list: effective value is the platform default');
select ok((select delegated_roles @> '[{"key": "district_admin"}]'::jsonb from portal.settings_list(tests.sw_code(tests.id('A')))
            where key = 'inst.completeness.low_threshold'), 'list: names the roles holding settings.write:<key> here');
select throws_ok($$select * from portal.settings_list(tests.sw_code(tests.id('B')))$$, '42501', null, 'DA A: B''s settings are refused');
select tests.clear_authentication();

select tests.authenticate_as('dpm_a');
select throws_ok($$select * from portal.settings_list(tests.sw_code(tests.id('A')))$$, '42501', null, 'DPM A: no core.setting.read');
select tests.clear_authentication();

-- ===== save, reset, refusals =====================================================================
select tests.authenticate_as('da_a');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '80', null), 1,
          'DA A: sets A''s own threshold (version 1)');
select is(core.setting('inst.completeness.low_threshold', tests.id('A')), '80'::jsonb, 'A reads its own value');
select is(core.setting('inst.completeness.low_threshold', tests.id('B')), '70'::jsonb, 'B keeps the platform default');
select is((select district_overridden from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'inst.completeness.low_threshold'),
          true, 'list: A now has its own value');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '90', null)$$,
                 '40001', null, 'stale: a second "new" value when one exists');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '90', 7)$$,
                 '40001', null, 'stale: wrong row version');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '85', 1), 2,
          'DA A: changes it with the version read');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '150', 2)$$,
                 '22023', null, 'out of range: refused');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', 'eighty', 2)$$,
                 '22023', null, 'not JSON: refused');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'platform', '60', 1)$$,
                 '42501', null, 'DA A: refused the platform default');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'exchange.import.max_rows', 'district', '100', null)$$,
                 '42501', null, 'DA A: refused a platform-only setting');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'public_site.enabled', 'district', 'false', null)$$,
                 '42501', null, 'DA A: refused a setting not delegated to it');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'demo.data.present', 'district', 'true', null)$$,
                 '42501', null, 'DA A: demo.data.present is never written from a screen');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('B')), 'inst.completeness.low_threshold', 'district', '80', null)$$,
                 '42501', null, 'DA A: refused in B');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'no.such.key', 'district', '1', null)$$,
                 '22023', null, 'an undescribed key cannot be saved');
-- Direct table writes go through the same rule (RLS).
select throws_ok($$insert into core.settings (key, district_id, value) values ('exchange.import.max_rows', tests.id('A'), '100')$$,
                 '42501', null, 'DA A: RLS refuses a direct district row of a platform-wide key');
select ok(portal.settings_reset(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 2), 'DA A: reset to default');
select is(core.setting('inst.completeness.low_threshold', tests.id('A')), '70'::jsonb, 'after reset: the platform default again');
select is((select district_overridden from portal.settings_list(tests.sw_code(tests.id('A'))) where key = 'inst.completeness.low_threshold'),
          false, 'list: no own value after reset');
select throws_ok($$select portal.settings_reset(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 3)$$,
                 'P0002', null, 'reset twice: nothing to reset');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 'district', '75', 3), 4,
          'DA A: sets a value again on the removed row (version read after reset)');
select is((select count(*) from portal.settings_history(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold') where scope = 'district'),
          4::bigint, 'history: set, changed, reset, set again');
select is((select event from portal.settings_history(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold')
            where scope = 'district' order by at desc, event limit 1), 'changed', 'history: the latest district event');
select tests.clear_authentication();

select tests.authenticate_as('pd_a');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'mkt.buyer.reveal_level', 'district', '"state"', null), 1, 'PD A: sets the reveal level');
select is(core.setting('mkt.buyer.reveal_level', tests.id('A')), '"state"'::jsonb, 'A shows lots at state level');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'mkt.buyer.reveal_level', 'district', '"mandal"', 1)$$,
                 '22023', null, 'PD A: a finer level than the district is refused (ADR-19)');
select throws_ok($$select portal.settings_reset(tests.sw_code(tests.id('A')), 'inst.completeness.low_threshold', 4)$$,
                 '42501', null, 'PD A: cannot reset the threshold (not delegated)');
select tests.clear_authentication();

select tests.authenticate_as('super');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'exchange.commit.self_max_rows', 'platform',
          '300', (select s.row_version from core.settings s where s.key = 'exchange.commit.self_max_rows' and s.district_id is null)),
          (select s.row_version + 1 from core.settings s where s.key = 'exchange.commit.self_max_rows' and s.district_id is null),
          'Super Admin: changes a platform default');
select is(core.setting('exchange.commit.self_max_rows', tests.id('B')), '300'::jsonb, 'every district reads the new default');
select throws_ok($$select portal.settings_save(tests.sw_code(tests.id('A')), 'auth.signin.backoff', 'platform', '{"free_failures": 1}', 1)$$,
                 '42501', null, 'Super Admin: a setting not editable in the portal is refused');
select is(portal.settings_save(tests.sw_code(tests.id('A')), 'public_site.grievance_url', 'district', 'null', null), 1,
          'Super Admin: "not set" is a value for a nullable setting');
select tests.clear_authentication();

-- Audit (as the owner: audit.events has no user grants).
select ok((select count(*) from audit.events e join core.settings s on e.entity_id = s.id::text
            where e.entity_type = 'core.settings' and s.key = 'inst.completeness.low_threshold' and s.district_id = tests.id('A')) >= 4,
          'every change of A''s threshold is in audit.events');
select ok(exists (select 1 from audit.events e join core.settings s on e.entity_id = s.id::text
                   where e.entity_type = 'core.settings' and s.key = 'inst.completeness.low_threshold' and s.district_id = tests.id('A')
                     and e.actor_user_id = tests.uid('da_a') and e.before ->> 'value' = '80' and e.after ->> 'value' = '85'),
          'the audit row has the actor, the old and the new value');

select * from finish();
rollback;
