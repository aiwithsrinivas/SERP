-- The portal RPC surface (ADR-22): every function returns exactly what RLS allows the caller; the invitation
-- acceptance path is service-only and all-or-nothing; preferences and locale are own-row only; settings resolve.
begin;
select no_plan();
select tests.setup_cast();
-- Two-step verification is optional since 26-Nov-2026 (OPEN_DECISIONS #45). The aal1 checks below need roles that
-- require it, so this rolled-back transaction turns the flag on for the District Admin and PD templates.
update iam.roles set mfa_required = true where district_id is null and key in ('district_admin', 'project_director');

create or replace function tests.token_hash(p_token text)
returns text language sql immutable set search_path = ''
as $$ select encode(sha256(convert_to(p_token, 'UTF8')), 'hex') $$;

create or replace function tests.dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;

-- ===== settings =================================================================================
select ok((core.setting('iam.invitation.ttl_hours', tests.id('A')) #>> '{}')::int > 0, 'core.setting: platform default resolves for a district');
insert into core.settings (key, district_id, value) values ('iam.invitation.ttl_hours', tests.id('A'), '24'::jsonb);
select is((core.setting('iam.invitation.ttl_hours', tests.id('A')) #>> '{}')::int, 24, 'core.setting: the district override wins');
select isnt((core.setting('iam.invitation.ttl_hours', tests.id('B')) #>> '{}')::int, 24, 'core.setting: other districts keep the default');
select tests.authenticate_as('pd_b');
select is((select count(*) from core.settings where district_id = tests.id('A')), 0::bigint, 'PD B: cannot read A''s overrides');
select ok((select count(*) from core.settings where district_id is null) >= 3, 'PD B: reads the platform defaults');
select throws_ok($$insert into core.settings (key, district_id, value) values ('x.y.z', tests.id('B'), '1'::jsonb)$$, '42501', null, 'PD B: cannot write settings');
select tests.authenticate_as('state');
with u as (update core.settings set value = '1'::jsonb where key = 'iam.invitation.ttl_hours' and district_id is null returning 1)
select is(count(*)::int, 0, 'State Admin: cannot change platform settings') from u;
select tests.authenticate_as('super');
with u as (update core.settings set value = value where key = 'iam.invitation.ttl_hours' and district_id is null returning 1)
select is(count(*)::int, 1, 'Super Admin: changes platform settings') from u;

-- ===== my_context ===============================================================================
select tests.authenticate_as('pd_a');
select is(portal.my_context() #>> '{user,id}', tests.uid('pd_a')::text, 'my_context: own profile');
select is(jsonb_array_length(portal.my_context() -> 'districts'), 1, 'my_context: PD A has one district');
select is(portal.my_context() #>> '{districts,0,code}', tests.dcode(tests.id('A')), 'my_context: it is A');
select ok((portal.my_context() #> '{districts,0,permissions}') ? 'geo.unit.read', 'my_context: PD A permissions include geo.unit.read');
select ok(not ((portal.my_context() #> '{districts,0,permissions}') ? 'iam.user.invite'), 'my_context: PD A cannot invite');
select tests.authenticate_as('da_a');
select ok((portal.my_context() #> '{districts,0,permissions}') ? 'iam.user.invite', 'my_context: DA A can invite');
select tests.authenticate_as('super');
select is(jsonb_array_length(portal.my_context() -> 'districts'), (select count(*)::int from core.districts), 'my_context: Super Admin sees every district');
select ok((portal.my_context() #> '{districts,0,permissions}') ? 'platform.full_control', 'my_context: Super Admin holds every permission');
select tests.authenticate_as('ended_a');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, false, 'my_context: ended assignment = no active assignment');
select is(jsonb_array_length(portal.my_context() -> 'districts'), 0, 'my_context: ended assignment = no districts');
select is(portal.my_context() #>> '{assignments,0,state}', 'ended', 'my_context: the ended assignment is reported as ended');
select tests.authenticate_as('future_a');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, false, 'my_context: future assignment is not active yet');
select tests.authenticate_as('suspended_a');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, false, 'my_context: suspended user has no active assignment');
select tests.authenticate_as('nobody');
select is(jsonb_array_length(portal.my_context() -> 'assignments'), 0, 'my_context: user without assignments');

-- ===== district_geo / geo_unit ==================================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), null)),
  (select count(*) from geo.geo_units where parent_id = tests.id('DA')), 'district_geo: PD A sees every mandal of A');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('B')), null)), 0::bigint, 'district_geo: PD A sees no mandal of B');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), tests.id('M1'))),
  (select count(*) from geo.geo_units where parent_id = tests.id('M1')), 'district_geo: PD A sees every village of M1');
select is((select child_count from portal.district_geo(tests.dcode(tests.id('A')), null) where id = tests.id('M1')),
  (select count(*) from geo.geo_units where parent_id = tests.id('M1')), 'district_geo: child counts are returned');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), null)), 1::bigint, 'district_geo: APM A sees only own mandal');
select is((select id from portal.district_geo(tests.dcode(tests.id('A')), null)), tests.id('M1'), 'district_geo: it is M1');
select ok((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), tests.id('M1'))) > 0, 'district_geo: APM A sees the villages of M1');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), tests.id('M2'))), 0::bigint, 'district_geo: APM A sees no village of M2');
select is((select count(*) from portal.geo_unit(tests.dcode(tests.id('A')), tests.id('M2'))), 0::bigint, 'geo_unit: M2 is out of APM A''s scope');
select is((select count(*) from portal.geo_unit(tests.dcode(tests.id('A')), tests.id('M1'))), 1::bigint, 'geo_unit: M1 is in scope');
select tests.authenticate_as('pd_a', 'aal1');
select is((select count(*) from portal.district_geo(tests.dcode(tests.id('A')), null)), 0::bigint, 'district_geo: PD A at aal1 sees nothing');

-- ===== district_staff ===========================================================================
select tests.authenticate_as('pd_a');
select ok((select count(*) from portal.district_staff(tests.dcode(tests.id('A')))) >= 8, 'district_staff: PD A sees A''s staff');
select is((select count(*) from portal.district_staff(tests.dcode(tests.id('B')))), 0::bigint, 'district_staff: PD A sees none of B');
select is((select state from portal.district_staff(tests.dcode(tests.id('A'))) where user_id = tests.uid('ended_a')), 'ended', 'district_staff: ended assignments are marked');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.district_staff(tests.dcode(tests.id('A')))), 2::bigint, 'district_staff: APM A sees own + the CRP of M1');
select is((select full_name from portal.district_staff(tests.dcode(tests.id('A'))) where user_id = tests.uid('crp_a')), 'crp_a', 'district_staff: APM A reads the CRP''s name');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.district_staff(tests.dcode(tests.id('A')))), 1::bigint, 'district_staff: CRP A sees only own assignment');

-- ===== invite_roles / create / list / revoke ====================================================
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.invite_roles(tests.dcode(tests.id('A')))), 0::bigint, 'invite_roles: PD A may not invite');
select tests.authenticate_as('da_a');
select ok((select count(*) from portal.invite_roles(tests.dcode(tests.id('A')))) > 0, 'invite_roles: DA A gets roles');
select is((select max(level) from portal.invite_roles(tests.dcode(tests.id('A')))), 60, 'invite_roles: only roles below DA (highest = DPM, 60)');
select is((select count(*) from portal.invite_roles(tests.dcode(tests.id('B')))), 0::bigint, 'invite_roles: none in B');
select tests.authenticate_as('super');
select is((select count(*) from portal.invite_roles(tests.dcode(tests.id('A'))) where key like 'platform%'), 0::bigint, 'invite_roles: never platform roles');

select tests.authenticate_as('da_a');
select is((select count(*) from portal.create_invitation(tests.dcode(tests.id('A')), ' Invitee.One@Example.Invalid ', 'Invitee One',
            tests.role_id('apm'), tests.id('M2'), tests.token_hash('tok-1'))), 1::bigint, 'create_invitation: DA A invites an APM for M2');
select ok((select expires_at from portal.district_invitations(tests.dcode(tests.id('A'))) where email = 'invitee.one@example.invalid')
          between now() + interval '23 hours' and now() + interval '25 hours', 'create_invitation: expiry from the district setting (24 h)');
select throws_ok($$select * from portal.create_invitation(tests.dcode(tests.id('B')), 'b@example.invalid', null, tests.role_id('crp'), null, tests.token_hash('tok-b'))$$,
  '42501', null, 'create_invitation: DA A cannot invite into B');
select throws_ok($$select * from portal.create_invitation('no-such-district', 'z@example.invalid', null, tests.role_id('crp'), null, tests.token_hash('tok-z'))$$,
  '42501', null, 'create_invitation: unknown district');
select tests.authenticate_as('pd_a');
select throws_ok($$select * from portal.create_invitation(tests.dcode(tests.id('A')), 'p@example.invalid', null, tests.role_id('crp'), null, tests.token_hash('tok-p'))$$,
  '42501', null, 'create_invitation: PD A cannot invite');
select is((select count(*) from portal.district_invitations(tests.dcode(tests.id('A')))), 1::bigint, 'district_invitations: PD A reads A''s invitations');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.district_invitations(tests.dcode(tests.id('A')))), 0::bigint, 'district_invitations: APM A does not see an M2 invitation');
select tests.authenticate_as('pd_b');
select is((select count(*) from portal.district_invitations(tests.dcode(tests.id('A')))), 0::bigint, 'district_invitations: PD B sees none of A');

select tests.authenticate_as('da_a');
select is(portal.create_invitation(tests.dcode(tests.id('A')), 'revoke.me@example.invalid', null, tests.role_id('crp'), null, tests.token_hash('tok-r')) is not null, true, 'create_invitation: a second invitation');
select tests.clear_authentication();
select tests.remember('inv:tok-r', (select id from iam.invitations where token_hash = tests.token_hash('tok-r')));
select tests.authenticate_as('da_b');
select is(portal.revoke_invitation(tests.id('inv:tok-r')), false, 'revoke_invitation: DA B cannot revoke A''s');
select tests.authenticate_as('da_a');
select is(portal.revoke_invitation((select id from portal.district_invitations(tests.dcode(tests.id('A'))) where email = 'revoke.me@example.invalid')), true, 'revoke_invitation: DA A revokes');

-- ===== service-only preview and acceptance ======================================================
select tests.authenticate_as('da_a');
select throws_ok($$select * from portal.invitation_preview(tests.token_hash('tok-1'))$$, '42501', null, 'invitation_preview: not callable by users');
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-1'), tests.uid('nobody'), null)$$, '42501', null, 'accept_invitation: not callable by users');
select tests.authenticate_anon();
select throws_ok($$select * from portal.invitation_preview(tests.token_hash('tok-1'))$$, '42501', null, 'invitation_preview: not callable by anon');

select tests.authenticate_service();
select is((select status from portal.invitation_preview(tests.token_hash('tok-1'))), 'pending', 'invitation_preview: pending');
select is((select district_code from portal.invitation_preview(tests.token_hash('tok-1'))), tests.dcode(tests.id('A')), 'invitation_preview: district');
select is((select count(*) from portal.invitation_preview(tests.token_hash('unknown'))), 0::bigint, 'invitation_preview: unknown token = no row');
select is((select status from portal.invitation_preview(tests.token_hash('tok-r'))), 'revoked', 'invitation_preview: revoked');

-- The account is created by Supabase Auth (here: a row in auth.users), then accepted in one call.
select tests.clear_authentication();
insert into auth.users (id, email, aud, role) values (gen_random_uuid(), 'invitee.one@example.invalid', 'authenticated', 'authenticated');
select tests.remember('user:invitee', (select id from auth.users where email = 'invitee.one@example.invalid'));
insert into auth.users (id, email, aud, role) values (gen_random_uuid(), 'someone.else@example.invalid', 'authenticated', 'authenticated');
select tests.remember('user:else', (select id from auth.users where email = 'someone.else@example.invalid'));
select is((select status from iam.profiles where id = tests.uid('invitee')), 'invited', 'a new account starts as invited');

select tests.authenticate_service();
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-1'), tests.uid('else'), null)$$, '22023', null, 'accept_invitation: the account email must match');
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-r'), tests.uid('invitee'), null)$$, '22023', null, 'accept_invitation: a revoked invitation is refused');
select throws_ok($$select portal.accept_invitation(tests.token_hash('nope'), tests.uid('invitee'), null)$$, 'P0002', null, 'accept_invitation: unknown token');
select lives_ok($$select portal.accept_invitation(tests.token_hash('tok-1'), tests.uid('invitee'), 'Invitee One (corrected)')$$, 'accept_invitation: accepts');
select tests.clear_authentication();
select is((select status from iam.profiles where id = tests.uid('invitee')), 'active', 'acceptance activates the profile');
select is((select full_name from iam.profiles where id = tests.uid('invitee')), 'Invitee One (corrected)', 'acceptance stores the corrected name');
select is((select count(*) from iam.user_assignments where user_id = tests.uid('invitee') and role_id = tests.role_id('apm')
            and district_id = tests.id('A') and scope_geo_unit_id = tests.id('M2')), 1::bigint, 'acceptance creates the assignment with role, district and scope');
select is((select assigned_by from iam.user_assignments where user_id = tests.uid('invitee')), tests.uid('da_a'), 'the assignment records the inviter');
select is((select status from iam.invitations where token_hash = tests.token_hash('tok-1')), 'accepted', 'the invitation is accepted');
select tests.authenticate_service();
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-1'), tests.uid('invitee'), null)$$, '22023', null, 'accept_invitation: a link works once');
select tests.authenticate_as('invitee', 'aal1');
select ok(authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('M2'))), 'the new APM reaches M2 at once');
select ok(not authz.can_reach('geo.unit.read', tests.id('A'), tests.path(tests.id('V1'))), 'the new APM does not reach M1 villages');

-- Expired invitation.
select tests.clear_authentication();
insert into auth.users (id, email, aud, role) values (gen_random_uuid(), 'late@example.invalid', 'authenticated', 'authenticated');
select tests.remember('user:late', (select id from auth.users where email = 'late@example.invalid'));
insert into iam.invitations (district_id, email, role_id, token_hash, expires_at, invited_by)
values (tests.id('A'), 'late@example.invalid', tests.role_id('crp'), tests.token_hash('tok-late'), now() + interval '1 minute', tests.uid('da_a'));
update iam.invitations set expires_at = now() - interval '1 minute' where token_hash = tests.token_hash('tok-late');
select tests.authenticate_service();
select is((select status from portal.invitation_preview(tests.token_hash('tok-late'))), 'expired', 'invitation_preview: past expiry = expired');
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-late'), tests.uid('late'), null)$$, '22023', null, 'accept_invitation: an expired invitation is refused');
select tests.clear_authentication();
select is((select count(*) from iam.user_assignments where user_id = tests.uid('late')), 0::bigint, 'no assignment from an expired invitation');

-- Inviter who lost the right to invite.
insert into auth.users (id, email, aud, role) values (gen_random_uuid(), 'orphan@example.invalid', 'authenticated', 'authenticated');
select tests.remember('user:orphan', (select id from auth.users where email = 'orphan@example.invalid'));
insert into iam.invitations (district_id, email, role_id, token_hash, expires_at, invited_by)
values (tests.id('A'), 'orphan@example.invalid', tests.role_id('crp'), tests.token_hash('tok-orphan'), now() + interval '1 day', tests.uid('da_a'));
update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:da_a');
select tests.authenticate_service();
select throws_ok($$select portal.accept_invitation(tests.token_hash('tok-orphan'), tests.uid('orphan'), null)$$, '42501', null,
  'accept_invitation: refused when the inviter is no longer authorised');

-- ===== preferences and locale ===================================================================
select tests.authenticate_as('crp_a');
select lives_ok($$select portal.set_my_preferences('rail')$$, 'set_my_preferences: saves the rail state');
select is(portal.my_context() #>> '{preferences,sidebar_state}', 'rail', 'my_context: returns the saved sidebar state');
select lives_ok($$select portal.set_my_preferences('expanded')$$, 'set_my_preferences: updates it');
select throws_ok($$select portal.set_my_preferences('sideways')$$, '23514', null, 'set_my_preferences: unknown state rejected');
select throws_ok($$insert into iam.user_preferences (user_id, sidebar_state) values (tests.uid('pd_a'), 'rail')$$, '42501', null,
  'user_preferences: cannot write another user''s row');
select is((select count(*) from iam.user_preferences), 1::bigint, 'user_preferences: reads only own row');
select lives_ok($$select portal.set_my_locale('en')$$, 'set_my_locale: saves the language');
select is(portal.my_context() #>> '{user,preferred_locale}', 'en', 'my_context: returns the saved language');
select throws_ok($$select portal.set_my_locale('hi')$$, '23514', null, 'set_my_locale: unsupported language rejected');
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.user_preferences), 0::bigint, 'user_preferences: PD A cannot read the CRP''s row');

select tests.clear_authentication();
select * from finish();
rollback;
