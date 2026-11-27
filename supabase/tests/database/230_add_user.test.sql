-- Admin "Add user" (DATABASE_DESIGN §3.4): role x district x action matrix for portal.add_user_begin (decided by the
-- invitation RLS), the service-only completion with its forced password change, reset password, deactivate /
-- reactivate, the profile guard on the temporary-password columns, the reads for the screens and the audit events.
begin;
select no_plan();
select tests.setup_cast();
-- The cast's profiles start as invited (created directly); accounts that are set up are active.
update iam.profiles set status = 'active' where status = 'invited';

create or replace function tests.dcode(p_key text)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = tests.id(p_key) $$;

create or replace function tests.scope_count(p_user_key text)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from authz.user_scopes s where s.user_id = tests.uid(p_user_key) $$;

create or replace function tests.profile(p_user_key text)
returns iam.profiles language sql stable security definer set search_path = ''
as $$ select p from iam.profiles p where p.id = tests.uid(p_user_key) $$;

create or replace function tests.request(p_key text)
returns iam.invitations language sql stable security definer set search_path = ''
as $$ select i from iam.invitations i where i.id = tests.id('req:' || p_key) $$;

-- ===== structure ================================================================================
select has_column('iam', 'profiles', 'must_change_password', 'profiles.must_change_password exists');
select has_column('iam', 'profiles', 'temporary_password_at', 'profiles.temporary_password_at exists');
select has_column('iam', 'profiles', 'office_phone', 'profiles.office_phone exists');
select ok(not has_function_privilege('authenticated', 'portal.add_user_complete(uuid, uuid, text, text)', 'execute'),
  'authenticated cannot execute add_user_complete (service only)');
select ok(not has_function_privilege('authenticated', 'portal.password_changed(uuid)', 'execute'),
  'authenticated cannot execute password_changed (service only)');
select ok(not has_function_privilege('anon', 'portal.add_user_begin(text, text, text, uuid, uuid)', 'execute'),
  'anon cannot execute add_user_begin');

-- ===== add_user_begin: who may add whom where =====================================================
select tests.authenticate_as('da_a');
select lives_ok($$select tests.remember('req:new1', portal.add_user_begin(tests.dcode('A'), 'New1@Test.Invalid', 'New One', tests.role_id('dpm'), null))$$,
  'DA A: adds a DPM to A (district-wide)');
select lives_ok($$select tests.remember('req:new2', portal.add_user_begin(tests.dcode('A'), 'new2@test.invalid', 'New Two', tests.role_id('crp'), tests.id('M1')))$$,
  'DA A: adds a CRP scoped to a mandal of A');
select tests.clear_authentication();
select is((tests.request('new1')).email, 'new1@test.invalid', 'the request stores the email in lower case');
select is((tests.request('new1')).invited_by, tests.uid('da_a'), 'the administrator comes from the session');
select is((tests.request('new1')).source_system, 'portal_add_user', 'the request is marked as an add-user request');
select is((tests.request('new1')).status, 'pending', 'the request is pending until the account exists');

select tests.authenticate_as('da_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'pd.x@test.invalid', 'X', tests.role_id('project_director'), null)$$,
  '42501', null, 'DA A: cannot add a PD (higher level)');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'da.x@test.invalid', 'X', tests.role_id('district_admin'), null)$$,
  '42501', null, 'DA A: cannot add a District Admin (same level)');
select throws_ok($$select portal.add_user_begin(tests.dcode('B'), 'b.x@test.invalid', 'X', tests.role_id('crp'), null)$$,
  '42501', null, 'DA A: cannot add users to B');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'mb.x@test.invalid', 'X', tests.role_id('crp'), tests.id('MB1'))$$,
  '23514', null, 'DA A: a scope from another district is rejected');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'super.x@test.invalid', 'X', tests.role_id('platform_super_admin'), null)$$,
  '42501', null, 'DA A: nobody adds a platform role');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'noname@test.invalid', '  ', tests.role_id('crp'), null)$$,
  '22023', null, 'the full name is required');
select lives_ok($$select tests.remember('req:dup1', portal.add_user_begin(tests.dcode('A'), 'dup@test.invalid', 'Dup', tests.role_id('crp'), null))$$,
  'DA A: a request for dup@');
select lives_ok($$select tests.remember('req:dup2', portal.add_user_begin(tests.dcode('A'), 'dup@test.invalid', 'Dup', tests.role_id('crp'), null))$$,
  'DA A: a second request for the same email');
select tests.clear_authentication();
select is((tests.request('dup1')).status, 'revoked', 'the newer request supersedes the older one (one open request per email)');
select is((tests.request('dup2')).status, 'pending', 'the newer request is open');
select tests.authenticate_as('da_a');

select tests.authenticate_as('pd_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'pd.add@test.invalid', 'X', tests.role_id('crp'), null)$$,
  '42501', null, 'PD A: cannot add users (no iam.user.invite)');
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'dpm.add@test.invalid', 'X', tests.role_id('crp'), null)$$,
  '42501', null, 'DPM A: cannot add users');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'apm.add@test.invalid', 'X', tests.role_id('crp'), tests.id('M1'))$$,
  '42501', null, 'APM A: cannot add users, not even in own mandal');
select tests.authenticate_as('crp_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'crp.add@test.invalid', 'X', tests.role_id('viewer'), null)$$,
  '42501', null, 'CRP A: cannot add users');
select tests.authenticate_as('suspended_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'susp.add@test.invalid', 'X', tests.role_id('viewer'), null)$$,
  '42501', null, 'suspended user: cannot add users');

select tests.authenticate_as('state');
select lives_ok($$select tests.remember('req:dab2', portal.add_user_begin(tests.dcode('B'), 'dab2@test.invalid', 'DA B Two', tests.role_id('district_admin'), null))$$,
  'State Admin: adds a District Admin to B');
select throws_ok($$select portal.add_user_begin(tests.dcode('B'), 'sa2@test.invalid', 'X', tests.role_id('state_admin'), null)$$,
  '42501', null, 'State Admin: cannot add a State Admin (same level)');
select tests.authenticate_as('super');
select lives_ok($$select tests.remember('req:pdn', portal.add_user_begin(tests.dcode('A'), 'pdn@test.invalid', 'PD New', tests.role_id('project_director'), null))$$,
  'Super Admin: adds a PD to A');

-- A direct add replaces a pending invitation link for the same address; add-user requests are not listed as invitations.
select tests.authenticate_as('da_a');
select lives_ok($$select portal.create_invitation(tests.dcode('A'), 'linked@test.invalid', 'Linked', tests.role_id('crp'), null,
                                                  encode(sha256(convert_to('linked-token', 'UTF8')), 'hex'))$$, 'DA A: invites by link');
select lives_ok($$select tests.remember('req:linked', portal.add_user_begin(tests.dcode('A'), 'linked@test.invalid', 'Linked', tests.role_id('crp'), null))$$,
  'DA A: then adds the same person directly');
select is((select status from portal.district_invitations(tests.dcode('A')) where email = 'linked@test.invalid'), 'revoked',
  'the pending link was withdrawn');
select is((select count(*) from portal.district_invitations(tests.dcode('A')) where email in ('new1@test.invalid', 'new2@test.invalid')),
  0::bigint, 'add-user requests are not listed as invitations');

-- Delegation is configuration: deny user.manage for District Admins in A and DA A can no longer add users there.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('user.manage', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: district exception');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.add_user_begin(tests.dcode('A'), 'deleg@test.invalid', 'X', tests.role_id('crp'), null)$$,
  '42501', null, 'DA A: no adding once user.manage is denied for A (ADR-21)');
select tests.clear_authentication();
update core.delegation_policies set deleted_at = now() where district_id = tests.id('A') and capability = 'user.manage';

-- ===== add_user_complete (service only) ===========================================================
select tests.create_user('new1');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.add_user_complete(tests.id('req:new1'), tests.uid('new1'), 'New One', null)$$,
  '42501', null, 'the administrator''s session cannot complete a request (service only)');
select tests.authenticate_service();
select lives_ok($$select tests.remember('asg:new1', portal.add_user_complete(tests.id('req:new1'), tests.uid('new1'), 'New One', '+91 891 2345678'))$$,
  'service: completes the request for the new account');
select tests.clear_authentication();
select is((tests.profile('new1')).status, 'active', 'the profile is active');
select is((tests.profile('new1')).must_change_password, true, 'the account must change its password');
select ok((tests.profile('new1')).temporary_password_at is not null, 'the time of the temporary password is recorded');
select is((tests.profile('new1')).office_phone, '+91 891 2345678', 'the office phone is stored');
select is((tests.request('new1')).status, 'accepted', 'the request is accepted');
select is((select a.role_id from iam.user_assignments a where a.id = tests.id('asg:new1')), tests.role_id('dpm'), 'the assignment has the requested role');
select is((select a.district_id from iam.user_assignments a where a.id = tests.id('asg:new1')), tests.id('A'), 'in the requested district');
select is(tests.scope_count('new1'), 0::bigint, 'no permission while the temporary password is in use');
select tests.authenticate_as('new1', 'aal1');
select is((portal.my_context() #>> '{user,must_change_password}')::boolean, true, 'my_context reports the forced change');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, true, 'my_context: the assignment is active');
select is(jsonb_array_length(portal.my_context() -> 'districts'), 0, 'my_context: no district until the password is changed');
select is((select count(*) from geo.geo_units), 0::bigint, 'RLS: no rows while the temporary password is in use');

select tests.clear_authentication();
select ok(exists (select 1 from audit.events where action = 'user_create' and entity_id = tests.uid('new1')::text
                   and actor_user_id = tests.uid('da_a') and district_id = tests.id('A')), 'audit: user_create with the administrator as actor');

select tests.authenticate_service();
select throws_ok($$select portal.add_user_complete(tests.id('req:new1'), tests.uid('new1'), 'New One', null)$$,
  '22023', null, 'a request completes once');
select throws_ok($$select portal.add_user_complete(gen_random_uuid(), tests.uid('new1'), 'X', null)$$,
  'P0002', null, 'unknown request');
select throws_ok($$select portal.add_user_complete(tests.id('req:new2'), tests.uid('nobody'), 'X', null)$$,
  '22023', null, 'the account email must match the request');
select tests.clear_authentication();
select tests.create_user('new2');
select tests.authenticate_service();
select throws_ok($$select portal.add_user_complete(tests.id('req:new2'), tests.uid('new2'), 'X', 'not a phone')$$,
  '23514', null, 'an invalid office phone is refused (and nothing is half-done)');
select tests.clear_authentication();
select is((tests.request('new2')).status, 'pending', 'the refused completion changed nothing');
select is((select count(*) from iam.user_assignments a where a.user_id = tests.uid('new2')), 0::bigint, 'no assignment was created');

-- Expired request, and an administrator who lost the right in between.
update iam.invitations set expires_at = now() - interval '1 minute' where id = tests.id('req:new2');
select tests.authenticate_service();
select throws_ok($$select portal.add_user_complete(tests.id('req:new2'), tests.uid('new2'), 'X', null)$$,
  '22023', null, 'an expired request cannot be completed');
select tests.clear_authentication();
select tests.create_user('da_x');
select tests.assign('da_x', 'district_admin', tests.id('A'));
select tests.authenticate_as('da_x');
select lives_ok($$select tests.remember('req:late', portal.add_user_begin(tests.dcode('A'), 'late@test.invalid', 'Late', tests.role_id('crp'), null))$$,
  'a second District Admin of A records a request');
select tests.clear_authentication();
update iam.user_assignments set valid_to = current_date where id = tests.id('assignment:da_x');
select tests.create_user('late');
select tests.authenticate_service();
select throws_ok($$select portal.add_user_complete(tests.id('req:late'), tests.uid('late'), 'Late', null)$$,
  '42501', null, 'the completion re-checks that the administrator may still add users');

-- ===== the forced password change ===============================================================
select tests.authenticate_as('new1', 'aal1');
select throws_ok($$update iam.profiles set must_change_password = false where id = tests.uid('new1')$$,
  '42501', null, 'the user cannot clear the forced change themselves');
select tests.authenticate_as('da_a');
select throws_ok($$update iam.profiles set must_change_password = false where id = tests.uid('new1')$$,
  '42501', null, 'an administrator cannot clear it either (only the password-change job)');
select tests.authenticate_service();
select is(portal.password_changed(tests.uid('new1')), true, 'service: the password change ends the forced change');
select is(portal.password_changed(tests.uid('new1')), false, 'service: nothing left to clear');
select tests.clear_authentication();
select is((tests.profile('new1')).must_change_password, false, 'the flag is cleared');
select ok((tests.profile('new1')).temporary_password_at is null, 'the temporary-password time is cleared');
select ok(tests.scope_count('new1') > 0, 'the permissions are derived again');
select ok(exists (select 1 from audit.events where action = 'password_change' and entity_id = tests.uid('new1')::text
                   and actor_user_id = tests.uid('new1')), 'audit: password_change by the user');
select tests.authenticate_as('new1', 'aal1');
select is(portal.my_context() #>> '{districts,0,code}', tests.dcode('A'), 'my_context: the new user now lands in A');
select tests.authenticate_as('new1', 'aal1');
select throws_ok($$update iam.profiles set must_change_password = true where id = tests.uid('new1')$$,
  '42501', null, 'a user cannot issue a temporary password for themselves');

-- ===== reset_user_password ======================================================================
select tests.authenticate_as('da_a');
select is(portal.reset_user_password(tests.dcode('A'), tests.uid('new1')), true, 'DA A: resets the password of a DPM of A');
select tests.clear_authentication();
select is((tests.profile('new1')).must_change_password, true, 'the reset forces a change at the next sign-in');
select is(tests.scope_count('new1'), 0::bigint, 'and withholds every permission until then');
select ok(exists (select 1 from audit.events where action = 'password_reset' and entity_id = tests.uid('new1')::text
                   and actor_user_id = tests.uid('da_a')), 'audit: password_reset by the administrator');
select is((select count(*) from audit.events where entity_id = tests.uid('new1')::text
            and (after::text ~* 'password"\s*:\s*"' or before::text ~* 'password"\s*:\s*"')), 0::bigint,
  'no audit event carries a password value');

select tests.authenticate_as('da_a');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('pd_a'))$$, '42501', null, 'DA A: cannot reset a PD (higher level)');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('da_a'))$$, '42501', null, 'DA A: cannot reset their own password here');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('dpm_b_missing'))$$, '42501', null, 'unknown user');
select tests.authenticate_as('da_b');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('dpm_a'))$$, '42501', null, 'DA B: cannot reset users of A');
select throws_ok($$select portal.reset_user_password(tests.dcode('B'), tests.uid('dpm_a'))$$, '42501', null, 'DA B: a user of A is not in B');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('dpm_a'))$$, '42501', null, 'PD A: cannot reset (no iam.user.update)');
select tests.authenticate_as('apm_a');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('crp_a'))$$, '42501', null, 'APM A: cannot reset');
select tests.authenticate_as('state');
select is(portal.reset_user_password(tests.dcode('A'), tests.uid('dpm_a')), true, 'State Admin: resets a DPM of A');
select tests.authenticate_as('super');
select is(portal.reset_user_password(tests.dcode('A'), tests.uid('pd_a')), true, 'Super Admin: resets a PD of A');
select tests.authenticate_as('da_a');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('suspended_a'))$$, '42501', null,
  'DA A: a suspended PD is above their level');
select tests.authenticate_as('super');
select throws_ok($$select portal.reset_user_password(tests.dcode('A'), tests.uid('suspended_a'))$$, '22023', null,
  'a suspended account gets no temporary password (reactivate first)');

-- ===== set_user_status ==========================================================================
select tests.clear_authentication();
select ok(tests.scope_count('crp_a') > 0, 'CRP A holds permissions before');
select tests.authenticate_as('da_a');
select is(portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'suspended'), true, 'DA A: deactivates a CRP of A');
select is(portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'suspended'), false, 'DA A: already deactivated');
select tests.clear_authentication();
select is((tests.profile('crp_a')).status, 'suspended', 'the profile is suspended');
select is(tests.scope_count('crp_a'), 0::bigint, 'a deactivated user holds no permission');
select tests.authenticate_as('crp_a');
select is((portal.my_context() ->> 'has_active_assignment')::boolean, false, 'my_context: a deactivated user has no access');
select tests.authenticate_as('da_a');
select is(portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'active'), true, 'DA A: reactivates the CRP');
select tests.clear_authentication();
select ok(tests.scope_count('crp_a') > 0, 'the permissions come back');
select ok(exists (select 1 from audit.events where action = 'user_deactivate' and entity_id = tests.uid('crp_a')::text and actor_user_id = tests.uid('da_a')),
  'audit: user_deactivate');
select ok(exists (select 1 from audit.events where action = 'user_reactivate' and entity_id = tests.uid('crp_a')::text and actor_user_id = tests.uid('da_a')),
  'audit: user_reactivate');

select tests.authenticate_as('da_a');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('pd_a'), 'suspended')$$, '42501', null, 'DA A: cannot deactivate a PD');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('da_a'), 'suspended')$$, '42501', null, 'DA A: cannot deactivate themselves');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'deleted')$$, '22023', null, 'only active or suspended');
select tests.authenticate_as('da_b');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'suspended')$$, '42501', null, 'DA B: cannot deactivate users of A');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'suspended')$$, '42501', null, 'PD A: cannot deactivate');
select tests.authenticate_as('dpm_b_missing');
select throws_ok($$select portal.set_user_status(tests.dcode('A'), tests.uid('crp_a'), 'suspended')$$, '42501', null, 'no session user: refused');

-- ===== reads for the screens ====================================================================
select tests.authenticate_as('da_a');
select is((select can_manage from portal.district_user(tests.dcode('A'), tests.uid('crp_a'))), true, 'district_user: DA A manages the CRP');
select is((select can_manage from portal.district_user(tests.dcode('A'), tests.uid('pd_a'))), false, 'district_user: not the PD');
select is((select can_manage from portal.district_user(tests.dcode('A'), tests.uid('da_a'))), false, 'district_user: not themselves');
select is((select office_phone from portal.district_user(tests.dcode('A'), tests.uid('new1'))), '+91 891 2345678', 'district_user: office phone');
select is((select must_change_password from portal.district_user(tests.dcode('A'), tests.uid('new1'))), true, 'district_user: temporary password in use');
select is((select array_agg(c.user_id order by c.user_id) from portal.district_user_controls(tests.dcode('A')) c
            where c.can_manage and c.user_id in (tests.uid('dpm_a'), tests.uid('crp_a'), tests.uid('pd_a'), tests.uid('da_a'), tests.uid('future_a'))),
  (select array_agg(u order by u) from unnest(array[tests.uid('dpm_a'), tests.uid('crp_a')]) u),
  'district_user_controls: DA A manages the DPM and CRP, not the PDs or themselves');
select is((select must_change_password from portal.district_user_controls(tests.dcode('A')) where user_id = tests.uid('new1')), true,
  'district_user_controls: shows the temporary password in use');
select tests.authenticate_as('pd_a');
select is((select count(*) from portal.district_user_controls(tests.dcode('A')) where can_manage), 0::bigint, 'district_user_controls: PD A manages nobody');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.district_user(tests.dcode('A'), tests.uid('crp_a'))), 0::bigint, 'district_user: DA B sees nobody of A');

select * from finish();
rollback;
