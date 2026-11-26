-- Buyer hub slice 1 (DATABASE_DESIGN §14.6.1; ADR-19 §4; OPEN_DECISIONS #33, #142, #147): the buyer registry, staff-entered
-- enquiries, restricted contacts (no column grant, masked lists, audited reveal), the call-back check, matching (several
-- producers = a combined order) and the stage pipeline. ADR-19: no introduction without mkt.enquiry.reveal, without a
-- match or without the buyer check. RLS matrix role x own / other district x action.
-- No district, mandal or role literal: pilots and units come from configuration (tests.setup_cast).
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('ma_a');   select tests.assign('ma_a', 'module_admin', tests.id('A'));
select tests.create_user('dpm_b');  select tests.assign('dpm_b', 'dpm', tests.id('B'));

create or replace function tests.me_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.me_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function tests.me_stage(p_id uuid)
returns text language sql stable security definer set search_path = ''
as $$ select stage from mkt.enquiries where id = p_id $$;
create or replace function tests.me_audit(p_action text, p_id uuid)
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from audit.events where action = p_action and entity_id = p_id::text $$;
create or replace function tests.me_audit_text(p_id uuid)
returns text language sql stable security definer set search_path = ''
as $$ select coalesce(string_agg(coalesce(before::text, '') || coalesce(after::text, ''), ' '), '') from audit.events where entity_id = p_id::text $$;

-- Security invoker wrappers: they run as the role under test.
create or replace function tests.me_buyer(p_district uuid, p_name text, p_phone text, p_email text)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_buyer(tests.me_dcode(p_district), null, null, p_name, 'processor', 'Visakhapatnam',
        p_phone, p_email, null, null, true) $$;
create or replace function tests.me_enquiry(p_district uuid, p_lot uuid, p_commodity uuid, p_org text, p_phone text, p_email text,
                                            p_consent boolean default true, p_received date default null)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_save_enquiry(tests.me_dcode(p_district), null, null, p_lot, p_commodity, null, p_org, 'trader',
        'Ravi Kumar', p_phone, p_email, 'phone', coalesce(p_received, tests.me_today()), 20, 'Vijayawada', null, null, 'FAQ', p_consent, null) $$;
create or replace function tests.me_match(p_district uuid, p_enquiry uuid, p_inst uuid, p_qty numeric default 10)
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.mkt_add_match(tests.me_dcode(p_district), p_enquiry, p_inst, null, p_qty, 'agreed') $$;
grant execute on all functions in schema tests to authenticated, anon;

-- Fixtures: a commodity (state), an institution of each producer type and a lot.
select tests.authenticate_as('state');
select tests.remember('CR', (select saved_id from portal.mkt_save_commodity(null, null, 'test_millet', 'produce', 'Test millet', null, null, 10, true)));
select tests.authenticate_as('dpm_a');
select tests.remember('FPO1', (select saved_id from portal.inst_save(tests.me_dcode(tests.id('A')), null, null, 'fpo', tests.id('M1'), 'ME-FPO-1',
  'Matched FPO one', null, null, 'active', null, null)));
select tests.remember('FPO2', (select saved_id from portal.inst_save(tests.me_dcode(tests.id('A')), null, null, 'fpo', tests.id('M2'), 'ME-FPO-2',
  'Matched FPO two', null, null, 'active', null, null)));
select tests.remember('L1', (select saved_id from portal.mkt_save_lot(tests.me_dcode(tests.id('A')), null, null, 'produce', tests.id('CR'),
  tests.id('M1'), null, 'stock', null, null, 30, null, null, '[1, 2]'::jsonb, 2026, null, null, null, null, null)));

-- ===== buyers =======================================================================================
select tests.remember('B1', tests.me_buyer(tests.id('A'), 'Coastal Foods Pvt Ltd', '+91 98480 12345', 'Buying@Coastal.example'));
select throws_ok($$select tests.me_buyer(tests.id('A'), 'coastal foods pvt ltd', null, null)$$, '23505', null, 'a buyer name is unique per district');
select throws_ok($$select tests.me_buyer(tests.id('A'), 'Bad phone', '12', null)$$, '22023', null, 'a phone number is validated');
select throws_ok($$select tests.me_buyer(tests.id('A'), 'Bad mail', null, 'not-an-email')$$, '22023', null, 'an e-mail address is validated');
select is((select contact_phone_masked from portal.mkt_buyers(tests.me_dcode(tests.id('A')), tests.id('B1'))), '••••••••2345', 'DPM A: the buyer phone is masked in the list');
select is((select contact_email_masked from portal.mkt_buyers(tests.me_dcode(tests.id('A')), tests.id('B1'))), 'b•••@coastal.example', 'the e-mail is stored in lower case and masked');
select throws_ok($$select contact_phone from mkt.buyers$$, '42501', null, 'DPM A: the buyer phone column is not selectable');
select is(portal.mkt_reveal_contact(tests.me_dcode(tests.id('A')), 'buyer', tests.id('B1')) ->> 'phone', '+91 98480 12345', 'DPM A: the record reveals the full phone');
select is(tests.me_audit('mkt_contact_viewed', tests.id('B1')), 1::bigint, 'revealing a contact writes an audit event');
select ok(position('98480' in tests.me_audit_text(tests.id('B1'))) = 0, 'the audit log never holds the buyer phone');
select lives_ok($$select saved_id from portal.mkt_save_buyer(tests.me_dcode(tests.id('A')), tests.id('B1'), null, 'Coastal Foods Pvt Ltd', 'exporter',
  'Kakinada', null, null, 'https://coastal.example', 'Exports to the Gulf', true)$$, 'DPM A: changes a buyer without retyping the contact');
select is(portal.mkt_reveal_contact(tests.me_dcode(tests.id('A')), 'buyer', tests.id('B1')) ->> 'email', 'buying@coastal.example', 'an empty contact on change keeps the stored one');
select tests.authenticate_as('ma_a');
select is((select count(*) from portal.mkt_buyers(tests.me_dcode(tests.id('A')), null)), 1::bigint, 'Module Admin A: reads the buyer registry');
select throws_ok($$select tests.me_buyer(tests.id('A'), 'Module admin buyer', null, null)$$, '42501', null, 'Module Admin A: cannot add a buyer');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.mkt_buyers(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'APM A: no buyer registry');
select throws_ok($$select portal.mkt_reveal_contact(tests.me_dcode(tests.id('A')), 'buyer', tests.id('B1'))$$, 'P0002', null, 'APM A: cannot reveal a buyer contact');
select throws_ok($$select mkt.reveal_contact('buyer', tests.id('B1'))$$, '42501', null, 'APM A: not even through the helper');
select tests.authenticate_as('da_a');
select is((select count(*) from portal.mkt_buyers(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'District Admin A: no buyer registry');
select tests.authenticate_as('da_b');
select throws_ok($$select mkt.reveal_contact('buyer', tests.id('B1'))$$, '42501', null, 'District Admin B: cannot reveal a contact of A');
select tests.authenticate_as('dpm_b');
select is((select count(*) from portal.mkt_buyers(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'DPM B: no buyer of A');

-- ===== enquiries =====================================================================================
select tests.authenticate_as('dpm_a');
select tests.remember('E1', tests.me_enquiry(tests.id('A'), tests.id('L1'), null, 'Coastal Foods', '9848012345', null));
select tests.remember('E2', tests.me_enquiry(tests.id('A'), null, tests.id('CR'), 'Hill Traders', null, 'hill@traders.example'));
select is(tests.me_stage(tests.id('E1')), 'enquiry', 'a new enquiry is at stage enquiry');
select is((select commodity_id from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), tests.id('CR'), 'the lot sets the commodity');
select is((select lot_code from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))),
  (select code from portal.mkt_lots(tests.me_dcode(tests.id('A')), tests.id('L1'))), 'the list shows the lot code');
select is((select contact_phone_masked from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), '••••••2345', 'the enquiry phone is masked');
select is((select contact_name_masked from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), 'R•••', 'the contact name is masked');
select throws_ok($$select contact_name from mkt.enquiries$$, '42501', null, 'the contact name column is not selectable');
select throws_ok($$select contact_phone from mkt.enquiries$$, '42501', null, 'the enquiry phone column is not selectable');
select throws_ok($$select tests.me_enquiry(tests.id('A'), null, tests.id('CR'), 'No contact', null, null)$$, '22023', null, 'phone or e-mail is required');
select throws_ok($$select tests.me_enquiry(tests.id('A'), null, tests.id('CR'), 'No consent', '9848012345', null, false)$$, '22023', null,
  'the buyer''s consent must be recorded');
select throws_ok($$select tests.me_enquiry(tests.id('A'), null, tests.id('CR'), 'Future', '9848012345', null, true, tests.me_today() + 2)$$, '22023', null,
  'a date received in the future is refused');
select throws_ok($$select tests.me_enquiry(tests.id('A'), null, null, 'Nothing asked', '9848012345', null)$$, '22023', null, 'a lot or a commodity is required');
select throws_ok($$insert into mkt.enquiries (district_id, commodity_id, organisation, buyer_type, contact_phone, channel, received_on, consent_at, stage)
  values (tests.id('A'), tests.id('CR'), 'x', 'trader', '9848012345', 'phone', tests.me_today(), now(), 'introduced')$$, '42501', null,
  'a user cannot insert an introduced enquiry');
select ok(position('9848012345' in tests.me_audit_text(tests.id('E1'))) = 0 and position('Ravi' in tests.me_audit_text(tests.id('E1'))) = 0,
  'the audit log never holds the enquiry contact');

select tests.authenticate_as('pd_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 2::bigint, 'PD A: sees the enquiries');
select tests.authenticate_as('ma_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 2::bigint, 'Module Admin A: sees the enquiries');
select throws_ok($$select tests.me_enquiry(tests.id('A'), null, tests.id('CR'), 'MA enquiry', '9848012345', null)$$, '42501', null,
  'Module Admin A: cannot enter an enquiry');
select is(portal.mkt_reveal_contact(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1')) ->> 'name', 'Ravi Kumar', 'Module Admin A: reveals the contact on the record');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'APM A: enquiries are district level, none visible');
select is(portal.mkt_overview(tests.me_dcode(tests.id('A'))) #>> '{enquiries,total}', '0', 'APM A: the overview counts no enquiry');
select tests.authenticate_as('da_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'District Admin A: no enquiry');
select tests.authenticate_as('state');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'State Admin: no enquiry');
select tests.authenticate_as('crp_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'CRP A: no enquiry');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'partner: no enquiry');
select tests.authenticate_as('pd_b');
select is((select count(*) from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), null)), 0::bigint, 'PD B: no enquiry of A');
select throws_ok($$select portal.mkt_reveal_contact(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1'))$$, '42501', null, 'PD B: not a district in scope');
select tests.authenticate_anon();
select throws_ok($$select count(*) from mkt.enquiries$$, '42501', null, 'anon: no access to mkt.enquiries');
select throws_ok($$select count(*) from mkt.buyers$$, '42501', null, 'anon: no access to mkt.buyers');
select throws_ok($$select count(*) from mkt.lot_matches$$, '42501', null, 'anon: no access to mkt.lot_matches');

-- ===== the buyer check, then matching ================================================================
select tests.authenticate_as('ma_a');
select throws_ok($$select tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'))$$, '22023', null, 'matching before the buyer check is refused');
select throws_ok($$select portal.mkt_check_buyer(tests.me_dcode(tests.id('A')), tests.id('E1'), 'called')$$, '42501', null,
  'Module Admin A: cannot record the buyer check (no mkt.enquiry.update)');
select tests.authenticate_as('dpm_a');
select ok(portal.mkt_check_buyer(tests.me_dcode(tests.id('A')), tests.id('E1'), 'Called back; GST confirmed'), 'DPM A: records the call-back check');
select is((select buyer_checked_by_name from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), 'dpm_a', 'checked by, from the session');
select throws_ok($$select portal.mkt_check_buyer(tests.me_dcode(tests.id('A')), tests.id('E1'), 'again')$$, '22023', null, 'the buyer check is recorded once');

select tests.authenticate_as('ma_a');
select tests.remember('X1', tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'), 12));
select is(tests.me_stage(tests.id('E1')), 'matched', 'Module Admin A: the first match moves the enquiry to matched');
select tests.remember('X2', tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO2'), 8));
select is((select matches || '/' || matched_t from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), '2/20.00',
  'two producers combined fill 20 t');
select throws_ok($$select tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'))$$, '23505', null, 'a producer is matched once');
select is((select lot_id from portal.mkt_matches(tests.me_dcode(tests.id('A')), tests.id('E1')) where id = tests.id('X1')), tests.id('L1'),
  'a match takes the enquiry''s lot by default');
select tests.authenticate_as('apm_a');
select throws_ok($$select tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'))$$, 'P0002', null, 'APM A: cannot match (the enquiry is not visible)');
select tests.authenticate_as('dpm_b');
select throws_ok($$select tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'))$$, '42501', null, 'DPM B: cannot match an enquiry of A');

-- ===== the introduction (ADR-19: reveal permission, at least one match, buyer checked) ================
select tests.authenticate_as('ma_a');
select throws_ok($$select portal.mkt_introduce(tests.me_dcode(tests.id('A')), tests.id('E1'), null)$$, '42501', null,
  'Module Admin A: cannot introduce (no mkt.enquiry.reveal)');
select throws_ok($$update mkt.enquiries set stage = 'introduced' where id = tests.id('E1')$$, '42501', null,
  'Module Admin A: not even by a direct update');
select is(tests.me_stage(tests.id('E1')), 'matched', 'the enquiry is still matched');
select tests.authenticate_as('pd_a');
select throws_ok($$select portal.mkt_introduce(tests.me_dcode(tests.id('A')), tests.id('E2'), null)$$, '22023', null,
  'PD A: an enquiry without a match cannot be introduced');
select throws_ok($$update mkt.enquiries set stage = 'introduced' where id = tests.id('E2')$$, '22023', null, 'not even by a direct update');
select tests.authenticate_as('dpm_a');
select is(portal.mkt_introduce(tests.me_dcode(tests.id('A')), tests.id('E1'), 'Shared contacts by phone'), 'introduced', 'DPM A: introduces the buyer');
select is((select introduced_by_name from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), 'dpm_a', 'introduced by, from the session');
select is(tests.me_audit('mkt_enquiry_introduced', tests.id('E1')), 1::bigint, 'the introduction is written to the audit log');
select throws_ok($$select portal.mkt_remove_match(tests.me_dcode(tests.id('A')), tests.id('X2'), 'changed mind')$$, '22023', null,
  'a match cannot be removed after the introduction');
select throws_ok($$select tests.me_match(tests.id('A'), tests.id('E1'), tests.id('FPO1'))$$, '22023', null, 'no new match after the introduction');
select lives_ok($$update mkt.enquiries set introduced_at = now() - interval '5 days' where id = tests.id('E1')$$, 'a direct write of the introduction stamp is ignored');
select is((select introduced_at from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E1'))), now(), 'the introduction stamp is unchanged');

-- ===== later stages and closing ======================================================================
select tests.authenticate_as('ma_a');
select throws_ok($$select portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E1'), 'delivered', null)$$, '22023', null,
  'stages move forward only (introduced -> delivered skips the order)');
select is(portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E1'), 'sample', null), 'sample', 'Module Admin A: sample sent');
select is(portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E1'), 'order', null), 'order', 'order placed');
select is(portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E1'), 'delivered', null), 'delivered', 'delivered');
select throws_ok($$select portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E2'), 'closed', 'no response')$$, '42501', null,
  'Module Admin A: cannot close (no mkt.enquiry.update)');
select tests.authenticate_as('dpm_a');
select throws_ok($$select portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E2'), 'closed', null)$$, '22023', null, 'closing needs a reason');
select is(portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E2'), 'closed', 'Buyer bought elsewhere'), 'closed', 'DPM A: closes with a reason');
select throws_ok($$select portal.mkt_set_stage(tests.me_dcode(tests.id('A')), tests.id('E2'), 'closed', 'again')$$, '22023', null, 'a closed enquiry stays closed');
select is((select (portal.mkt_overview(tests.me_dcode(tests.id('A'))) #>> '{enquiries,delivered}')::int), 1, 'the overview counts a delivered enquiry');

-- A contact change clears the buyer check; removing the last match goes back to enquiry.
select tests.remember('E3', tests.me_enquiry(tests.id('A'), tests.id('L1'), null, 'Delta Mills', '9000012345', null));
select ok(portal.mkt_check_buyer(tests.me_dcode(tests.id('A')), tests.id('E3'), 'called'), 'DPM A: checks the third buyer');
select tests.remember('X3', tests.me_match(tests.id('A'), tests.id('E3'), tests.id('FPO1'), 5));
select lives_ok($$select saved_id from portal.mkt_save_enquiry(tests.me_dcode(tests.id('A')), tests.id('E3'), null, tests.id('L1'), null, null,
  'Delta Mills', 'processor', null, '9111112345', null, 'phone', tests.me_today(), 5, null, null, null, null, null, null)$$, 'DPM A: changes the phone');
select is((select buyer_checked_at from portal.mkt_enquiries(tests.me_dcode(tests.id('A')), tests.id('E3'))), null, 'a contact change clears the buyer check');
select throws_ok($$select portal.mkt_introduce(tests.me_dcode(tests.id('A')), tests.id('E3'), null)$$, '22023', null,
  'no introduction until the new contact is checked');
select ok(portal.mkt_remove_match(tests.me_dcode(tests.id('A')), tests.id('X3'), 'Producer sold the stock'), 'DPM A: removes the only match with a reason');
select is(tests.me_stage(tests.id('E3')), 'enquiry', 'with no match left the enquiry is back at enquiry');
select throws_ok($$select saved_id from portal.mkt_save_enquiry(tests.me_dcode(tests.id('A')), tests.id('E1'), null, null, tests.id('CR'), null,
  'Coastal Foods', 'trader', null, null, null, 'phone', tests.me_today(), 20, null, null, null, null, null, null)$$, '22023', null,
  'the lot of an enquiry cannot change after matching');

-- ===== history ======================================================================================
select tests.authenticate_as('pd_a');
select ok(exists (select 1 from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1')) where event = 'buyer_checked'),
  'history: the buyer check');
select is((select array_agg(note order by note) from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1')) where event = 'stage'),
  array['delivered', 'introduced', 'matched', 'order', 'sample'], 'history: every stage move');
select is((select count(*) from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1')) where event = 'match_added'), 2::bigint,
  'history: both matches');
select ok(exists (select 1 from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1')) where event = 'contact_viewed'),
  'history: the contact was viewed');
select ok(exists (select 1 from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E3'))
                   where event = 'edited' and 'contact_phone' = any (fields)), 'history: a contact edit names the field, not the value');
select ok(exists (select 1 from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E3'))
                   where event = 'match_removed' and note = 'Producer sold the stock'), 'history: the removed match with its reason');
select ok(position('9111112345' in (select string_agg(coalesce(note, '') || array_to_string(fields, ','), ' ')
                                      from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E3')))) = 0,
  'history: no contact value');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.mkt_history(tests.me_dcode(tests.id('A')), 'enquiry', tests.id('E1'))), 0::bigint, 'APM A: no enquiry history');

select tests.clear_authentication();
select * from finish();
rollback;
