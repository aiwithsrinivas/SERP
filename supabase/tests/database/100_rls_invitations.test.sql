-- RLS matrix for iam.invitations: role x district x {select, insert, update} x {own district, other district,
-- out-of-scope geography}, plus the guard rules (fixed identity, status moves, no platform roles, token hash).
begin;
select no_plan();
select tests.setup_cast();
-- Two-step verification is optional since 26-Nov-2026 (OPEN_DECISIONS #45). The aal1 checks below need roles that
-- require it, so this rolled-back transaction turns the flag on for the District Admin and PD templates.
update iam.roles set mfa_required = true where district_id is null and key in ('district_admin', 'project_director');

create or replace function tests.token_hash(p_token text)
returns text language sql immutable set search_path = ''
as $$ select encode(sha256(convert_to(p_token, 'UTF8')), 'hex') $$;

-- Fixtures inserted by the table owner (as an import or the system would). invited_by is supplied because no
-- session user exists here.
create or replace function tests.invite(p_key text, p_inviter text, p_district uuid, p_role text, p_scope uuid,
                                        p_expires timestamptz default now() + interval '3 days')
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_id uuid;
begin
  insert into iam.invitations (district_id, geo_unit_id, email, full_name, role_id, token_hash, expires_at, invited_by)
  values (p_district, p_scope, p_key || '@example.invalid', p_key, tests.role_id(p_role), tests.token_hash(p_key), p_expires,
          tests.uid(p_inviter))
  returning id into v_id;
  return tests.remember('inv:' || p_key, v_id);
end;
$$;

select tests.invite('inv_a', 'da_a', tests.id('A'), 'dpm', null);
select tests.invite('inv_a_m1', 'da_a', tests.id('A'), 'crp', tests.id('M1'));
select tests.invite('inv_a_m2', 'da_a', tests.id('A'), 'crp', tests.id('M2'));
select tests.invite('inv_b', 'da_b', tests.id('B'), 'dpm', null);

-- ===== select ===================================================================================
select tests.authenticate_anon();
select throws_ok($$select count(*) from iam.invitations$$, '42501', null, 'anon: no access to invitations');

select tests.authenticate_as('super');
select is((select count(*) from iam.invitations), 4::bigint, 'Super Admin: every invitation');
select tests.authenticate_as('state');
select is((select count(*) from iam.invitations), 4::bigint, 'State Admin: every district');
select tests.authenticate_as('da_a');
select is((select count(*) from iam.invitations where district_id = tests.id('A')), 3::bigint, 'DA A: A''s invitations');
select is((select count(*) from iam.invitations where district_id = tests.id('B')), 0::bigint, 'DA A: none of B');
select tests.authenticate_as('da_b');
select is((select count(*) from iam.invitations), 1::bigint, 'DA B: only B''s invitation');
select tests.authenticate_as('pd_a');
select is((select count(*) from iam.invitations), 3::bigint, 'PD A: A''s invitations (iam.user.read)');
select tests.authenticate_as('dpm_a');
select is((select count(*) from iam.invitations), 3::bigint, 'DPM A: A''s invitations (iam.user.read)');
select tests.authenticate_as('apm_a');
select is((select count(*) from iam.invitations), 1::bigint, 'APM A: only the invitation scoped to own mandal');
select is((select id from iam.invitations), tests.id('inv:inv_a_m1'), 'APM A: it is the M1 invitation');
select tests.authenticate_as('crp_a');
select is((select count(*) from iam.invitations), 0::bigint, 'CRP A: none (no iam.user.read)');
select tests.authenticate_as('ended_a');
select is((select count(*) from iam.invitations), 0::bigint, 'ended assignment: none');
select tests.authenticate_as('suspended_a');
select is((select count(*) from iam.invitations), 0::bigint, 'suspended user: none');
select tests.authenticate_as('nobody');
select is((select count(*) from iam.invitations), 0::bigint, 'user without assignment: none');
select tests.authenticate_as('da_a', 'aal1');
select is((select count(*) from iam.invitations), 0::bigint, 'DA A at aal1: none (two-step verification required)');

select tests.authenticate_as('da_a');
select throws_ok($$select token_hash from iam.invitations$$, '42501', null, 'DA A: cannot read token hashes');

-- ===== insert ===================================================================================
select tests.authenticate_as('da_a');
select lives_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                  values (tests.id('A'), 'New.Person@Example.Invalid', tests.role_id('apm'), tests.token_hash('n1'), now() + interval '1 day')$$,
  'DA A: invites an APM into A');
select tests.clear_authentication();
select is((select email from iam.invitations where token_hash = tests.token_hash('n1')), 'new.person@example.invalid', 'email is stored lower-case');
select is((select invited_by from iam.invitations where token_hash = tests.token_hash('n1')), tests.uid('da_a'), 'invited_by comes from the session');
select tests.authenticate_as('da_a');
select lives_ok($$insert into iam.invitations (district_id, geo_unit_id, email, role_id, token_hash, expires_at)
                  values (tests.id('A'), tests.id('M2'), 'crp.m2@example.invalid', tests.role_id('crp'), tests.token_hash('n2'), now() + interval '1 day')$$,
  'DA A: invites a CRP scoped to a mandal of A');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'pd2@example.invalid', tests.role_id('project_director'), tests.token_hash('n3'), now() + interval '1 day')$$,
  '42501', null, 'DA A: cannot invite a PD (higher level)');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'da2@example.invalid', tests.role_id('district_admin'), tests.token_hash('n4'), now() + interval '1 day')$$,
  '42501', null, 'DA A: cannot invite a District Admin (same level)');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('B'), 'b1@example.invalid', tests.role_id('crp'), tests.token_hash('n5'), now() + interval '1 day')$$,
  '42501', null, 'DA A: cannot invite into B');
select throws_ok($$insert into iam.invitations (district_id, geo_unit_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), tests.id('MB1'), 'x1@example.invalid', tests.role_id('crp'), tests.token_hash('n6'), now() + interval '1 day')$$,
  '23514', null, 'a scope from another district is rejected');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'super2@example.invalid', tests.role_id('platform_super_admin'), tests.token_hash('n7'), now() + interval '1 day')$$,
  '42501', null, 'nobody invites into a platform role');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'new.person@example.invalid', tests.role_id('crp'), tests.token_hash('n8'), now() + interval '1 day')$$,
  '23505', null, 'one pending invitation per email and district');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'late@example.invalid', tests.role_id('crp'), tests.token_hash('n9'), now() - interval '1 minute')$$,
  '22023', null, 'the expiry must be in the future');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at, status)
                   values (tests.id('A'), 'acc@example.invalid', tests.role_id('crp'), tests.token_hash('n10'), now() + interval '1 day', 'accepted')$$,
  '42501', null, 'users cannot insert an accepted invitation');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'bad@example.invalid', tests.role_id('crp'), 'not-a-hash', now() + interval '1 day')$$,
  '23514', null, 'the token hash must be a SHA-256 hex digest');

select tests.authenticate_as('da_a', 'aal1');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'aal1@example.invalid', tests.role_id('crp'), tests.token_hash('n11'), now() + interval '1 day')$$,
  '42501', null, 'DA A at aal1: cannot invite');

select tests.authenticate_as('pd_a');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'pd.inv@example.invalid', tests.role_id('crp'), tests.token_hash('n12'), now() + interval '1 day')$$,
  '42501', null, 'PD A: cannot invite (no iam.user.invite)');
select tests.authenticate_as('apm_a');
select throws_ok($$insert into iam.invitations (district_id, geo_unit_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), tests.id('M1'), 'apm.inv@example.invalid', tests.role_id('crp'), tests.token_hash('n13'), now() + interval '1 day')$$,
  '42501', null, 'APM A: cannot invite');
select tests.authenticate_as('state');
select lives_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                  values (tests.id('B'), 'da.b2@example.invalid', tests.role_id('district_admin'), tests.token_hash('n14'), now() + interval '1 day')$$,
  'State Admin: invites a District Admin into B');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('B'), 'sa2@example.invalid', tests.role_id('state_admin'), tests.token_hash('n15'), now() + interval '1 day')$$,
  '42501', null, 'State Admin: cannot invite a State Admin (same level)');
select tests.authenticate_as('super');
select lives_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                  values (tests.id('A'), 'pd.new@example.invalid', tests.role_id('project_director'), tests.token_hash('n16'), now() + interval '1 day')$$,
  'Super Admin: invites a PD into A');

-- Delegation is configuration: deny user.manage for District Admins in A only, and DA A loses the right to invite.
select tests.clear_authentication();
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('user.manage', tests.role_id('district_admin'), tests.id('A'), 'deny', 'test: district exception');
select tests.authenticate_as('da_a');
select throws_ok($$insert into iam.invitations (district_id, email, role_id, token_hash, expires_at)
                   values (tests.id('A'), 'deleg@example.invalid', tests.role_id('crp'), tests.token_hash('n17'), now() + interval '1 day')$$,
  '42501', null, 'DA A: no invitations once user.manage is denied for A (delegation, ADR-21)');
select tests.clear_authentication();
update core.delegation_policies set deleted_at = now() where district_id = tests.id('A') and capability = 'user.manage';

-- ===== update ===================================================================================
select tests.authenticate_as('da_b');
with u as (update iam.invitations set status = 'revoked' where id = tests.id('inv:inv_a') returning 1)
select is(count(*)::int, 0, 'DA B: cannot revoke A''s invitations') from u;
select tests.authenticate_as('pd_a');
with u as (update iam.invitations set status = 'revoked' where id = tests.id('inv:inv_a') returning 1)
select is(count(*)::int, 0, 'PD A: cannot revoke (reads only)') from u;
select tests.authenticate_as('da_a');
select throws_ok($$update iam.invitations set email = 'other@example.invalid' where id = tests.id('inv:inv_a')$$,
  '42501', null, 'DA A: the email of an invitation is fixed');
select throws_ok($$update iam.invitations set role_id = tests.role_id('crp') where id = tests.id('inv:inv_a')$$,
  '42501', null, 'DA A: the role of an invitation is fixed');
select throws_ok($$update iam.invitations set status = 'accepted', accepted_at = now() where id = tests.id('inv:inv_a')$$,
  '42501', null, 'DA A: cannot mark an invitation accepted');
select throws_ok($$update iam.invitations set expires_at = now() + interval '30 days' where id = tests.id('inv:inv_a')$$,
  '42501', null, 'DA A: cannot extend an invitation');
with u as (update iam.invitations set status = 'revoked' where id = tests.id('inv:inv_a') returning 1)
select is(count(*)::int, 1, 'DA A: revokes a pending invitation in A') from u;
select throws_ok($$update iam.invitations set status = 'pending' where id = tests.id('inv:inv_a')$$,
  '42501', null, 'DA A: a revoked invitation cannot be reopened');
select tests.authenticate_as('apm_a');
with u as (update iam.invitations set status = 'revoked' where id = tests.id('inv:inv_a_m1') returning 1)
select is(count(*)::int, 0, 'APM A: cannot revoke even within own mandal') from u;

-- ===== audit ====================================================================================
select tests.clear_authentication();
select ok(exists (select 1 from audit.events where entity_type = 'iam.invitations' and action = 'insert'
                   and after ->> 'token_hash' = '[redacted]'), 'audit events redact the token hash');
select is((select count(*) from audit.events where entity_type = 'iam.invitations'
            and (after::text like '%' || tests.token_hash('n1') || '%' or before::text like '%' || tests.token_hash('n1') || '%')),
  0::bigint, 'no audit event contains a token hash');
select ok(exists (select 1 from audit.events where entity_type = 'iam.invitations' and action = 'update'
                   and entity_id = tests.id('inv:inv_a')::text and after ->> 'status' = 'revoked'
                   and actor_user_id = tests.uid('da_a')), 'the revocation is audited with the actor');

select * from finish();
rollback;
