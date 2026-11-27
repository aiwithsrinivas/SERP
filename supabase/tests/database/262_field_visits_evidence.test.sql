-- Field visits and evidence (DATABASE_DESIGN §8.2; CORE_FOUNDATION §14.2; SECURITY_DESIGN §4, §6): who records and sees
-- visits, GPS only with consent (coarse points rounded, exact ones restricted), visits changed only by the visitor;
-- evidence rows (MIME allow-list, size limit from core.settings, storage path set by the database, one parent, the
-- visitor / reporter only, never on an accepted report) and the storage rule authz.field_evidence_object that the
-- storage.objects policies use (insert before the bytes arrive, select after; same scope as the row RLS).
-- No district, mandal or role literal: tests.setup_cast.
begin;
select no_plan();
select tests.setup_cast();

select tests.create_user('crp2_a'); select tests.assign('crp2_a', 'crp', tests.id('A'), tests.id('V2'));

create or replace function tests.fv_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.fv_visit(p_id uuid)
returns field.visits language sql stable security definer set search_path = ''
as $$ select * from field.visits where id = p_id $$;
create or replace function tests.fv_ev(p_id uuid)
returns field.evidence language sql stable security definer set search_path = ''
as $$ select * from field.evidence where id = p_id $$;
create or replace function tests.fv_version(p_key text)
returns uuid language sql stable security definer set search_path = ''
as $$ select v.id from config.form_versions v where v.form_key = p_key and v.status = 'published' order by v.version desc limit 1 $$;
create or replace function tests.fv_today()
returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

create or replace function tests.fv_save(p_district uuid, p_geo uuid, p_on date default null, p_consent boolean default false,
                                         p_precision text default null, p_lat numeric default null, p_lon numeric default null,
                                         p_client uuid default null, p_id uuid default null, p_notes text default 'Met the group')
returns uuid language sql volatile set search_path = ''
as $$ select saved_id from portal.field_save_visit(tests.fv_dcode(p_district), p_id, null, p_geo, null, null, p_on, 'monitoring', p_notes,
        p_consent, p_precision, p_lat, p_lon, null, null, null, p_client) $$;
create or replace function tests.fv_seen(p_district uuid, p_id uuid)
returns bigint language sql stable set search_path = ''
as $$ select count(*) from portal.field_visits(tests.fv_dcode(p_district), p_id) $$;
create or replace function tests.fv_add(p_district uuid, p_visit uuid, p_report uuid, p_mime text, p_bytes integer,
                                        p_consent boolean default false, p_lat numeric default null, p_client uuid default null)
returns uuid language sql volatile set search_path = ''
as $$ select evidence_id from portal.field_add_evidence(tests.fv_dcode(p_district), p_visit, p_report, p_mime, p_bytes, repeat('ab', 32), 'Meeting',
        now() - interval '1 hour', p_consent, case when p_lat is null then null else 'exact' end, p_lat, case when p_lat is null then null else p_lat end,
        null, p_client) $$;
create or replace function tests.fv_confirm(p_district uuid, p_id uuid)
returns timestamptz language sql volatile set search_path = ''
as $$ select portal.field_confirm_evidence(tests.fv_dcode(p_district), p_id) $$;
create or replace function tests.fv_obj(p_id uuid, p_action text)
returns boolean language sql stable set search_path = ''
as $$ select authz.field_evidence_object('field-evidence', (tests.fv_ev(p_id)).storage_path, p_action) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== visits ======================================================================================
select tests.authenticate_as('crp_a');
select tests.remember('VI1', tests.fv_save(tests.id('A'), tests.id('V1')));
select is((tests.fv_visit(tests.id('VI1'))).visitor_id, tests.uid('crp_a'), 'CRP A: records a visit; the visitor is the signed-in user');
select is((tests.fv_visit(tests.id('VI1'))).visited_on, tests.fv_today(), 'dated today (IST) by default');
select is((tests.fv_visit(tests.id('VI1'))).location_precision, 'none', 'no location without consent');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'), null, false, 'exact', 18.1, 83.4)$$, '22023',
  'field: a location is kept only with the person''s consent', 'a point without consent is refused');
select tests.remember('VI2', tests.fv_save(tests.id('A'), tests.id('V1'), null, true, 'coarse', 18.12345, 83.45678));
select is((tests.fv_visit(tests.id('VI2'))).latitude, 18.12::numeric, 'a coarse point is rounded to 0.01 degree');
select is((tests.fv_visit(tests.id('VI2'))).data_class::text, 'internal', 'a coarse point stays internal');
select tests.remember('VI3', tests.fv_save(tests.id('A'), tests.id('V1'), null, true, 'exact', 18.12345, 83.45678));
select is((tests.fv_visit(tests.id('VI3'))).data_class::text, 'restricted', 'an exact point makes the visit restricted');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'), null, true, 'exact', 95, 83)$$, '22023', null, 'an impossible point is refused');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'), tests.fv_today() + 1)$$, '22023', 'field: the visit date cannot be in the future',
  'no visits in the future');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V2'))$$, '42501', null, 'CRP A: not in a village outside their scope');
select is(tests.fv_save(tests.id('A'), tests.id('V1'), null, false, null, null, null, '00000000-0000-4000-8000-000000000262'),
  tests.fv_save(tests.id('A'), tests.id('V1'), null, false, null, null, null, '00000000-0000-4000-8000-000000000262'),
  'a retry with the same client_uuid returns the same visit');
select is((select count(*) from field.visits where client_uuid = '00000000-0000-4000-8000-000000000262'), 1::bigint, 'one row only');
select lives_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'), null, false, null, null, null, null, tests.id('VI1'), 'Corrected note')$$,
  'the visitor corrects their visit');
select is((tests.fv_visit(tests.id('VI1'))).notes, 'Corrected note', 'changed');

select tests.authenticate_as('crp2_a'); select is(tests.fv_seen(tests.id('A'), tests.id('VI1')), 0::bigint, 'CRP A2: not another CRP''s visit');
select tests.authenticate_as('apm_a');  select is(tests.fv_seen(tests.id('A'), tests.id('VI1')), 1::bigint, 'APM A (mandal): sees it');
select lives_ok($$select 1 from field.visits where id = tests.id('VI1')$$, 'reads it directly too');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'), null, false, null, null, null, null, tests.id('VI1'), 'APM edit')$$, '42501', 'field: only the visitor changes a visit',
  'APM A: cannot change someone else''s visit');
select tests.remember('VI_APM', tests.fv_save(tests.id('A'), tests.id('M1')));
select ok(tests.id('VI_APM') is not null, 'APM A: records their own visit to the mandal');
select tests.authenticate_as('dpm_a');  select is(tests.fv_seen(tests.id('A'), tests.id('VI1')), 1::bigint, 'DPM A: sees it');
select tests.authenticate_as('da_a');   select is(tests.fv_seen(tests.id('A'), tests.id('VI1')), 1::bigint, 'District Admin A: sees it');
select throws_ok($$select tests.fv_save(tests.id('A'), tests.id('V1'))$$, '42501', null, 'District Admin A: reads but does not record visits');
select tests.authenticate_as('pd_b');   select is(tests.fv_seen(tests.id('A'), tests.id('VI1')), 0::bigint, 'PD B: not district A''s visits');
select tests.authenticate_as('partner_a'); select is((select count(*) from field.visits), 0::bigint, 'partner: no visits');

-- ===== evidence =====================================================================================
select tests.authenticate_as('crp_a');
select tests.remember('EV1', tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'image/jpeg', 150000));
select ok((tests.fv_ev(tests.id('EV1'))).storage_path ~ ('^district/' || tests.fv_dcode(tests.id('A')) || '/field/[0-9]{4}/[0-9]{2}/' || tests.id('EV1') || '\.jpg$'),
  'the database sets the path district/<code>/field/<yyyy>/<mm>/<id>.jpg');
select is((tests.fv_ev(tests.id('EV1'))).geo_unit_id, tests.id('V1'), 'place from the visit');
select is((tests.fv_ev(tests.id('EV1'))).stored_at, null, 'not stored yet');
select throws_ok($$select tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'application/zip', 1000)$$, '22023', null, 'only photos and PDFs');
select throws_ok($$select tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'image/png', 4194305)$$, '22023', 'field: the file is larger than the limit',
  'larger than core.settings field.evidence.max_bytes is refused');
select throws_ok($$select tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'image/png', 1000, false, 18.1)$$, '22023', null,
  'a photo location needs consent');
select throws_ok($$select tests.fv_add(tests.id('A'), null, null, 'image/png', 1000)$$, '23503', null, 'a file belongs to a visit or a report');
select throws_ok($$insert into field.evidence (district_id, visit_id, report_id, mime_type, bytes, sha256)
  values (tests.id('A'), tests.id('VI1'), tests.id('VI1'), 'image/png', 10, repeat('ab', 32))$$, '23514', null, 'not to both');

-- Storage rule (the storage.objects policies call this function).
select is(tests.fv_obj(tests.id('EV1'), 'insert'), true, 'storage: the uploader may put the bytes at that path');
select is(tests.fv_obj(tests.id('EV1'), 'select'), false, 'storage: nothing to download before the bytes arrive');
select is(authz.field_evidence_object('field-evidence', 'district/x/field/2026/11/00000000-0000-4000-8000-000000000000.jpg', 'insert'), false,
  'storage: a path without an evidence row is refused');
select is(authz.field_evidence_object('public-media', (tests.fv_ev(tests.id('EV1'))).storage_path, 'insert'), false, 'storage: only the field-evidence bucket');
select is(tests.fv_obj(tests.id('EV1'), 'update'), false, 'storage: no update or delete of evidence objects');
select tests.authenticate_as('crp2_a');
select is(tests.fv_obj(tests.id('EV1'), 'insert'), false, 'storage: another user cannot upload to that path');
select throws_ok($$select tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'image/png', 1000)$$, '42501', null,
  'CRP A2: cannot add files to someone else''s visit');
select tests.authenticate_as('crp_a');
select isnt(tests.fv_confirm(tests.id('A'), tests.id('EV1')), null, 'CRP A: confirms the upload (stand-in: no storage schema to check)');
select is(tests.fv_obj(tests.id('EV1'), 'select'), true, 'storage: the uploader downloads it');
select is(tests.fv_obj(tests.id('EV1'), 'insert'), false, 'storage: and cannot overwrite it');
select throws_ok($$update field.evidence set caption = 'changed' where id = tests.id('EV1')$$, '42501', null, 'a file row is never changed');
select tests.authenticate_as('apm_a');
select is(tests.fv_obj(tests.id('EV1'), 'select'), true, 'storage: APM A (field.evidence.read over the place) downloads it');
select is((select count(*) from portal.field_evidence(tests.fv_dcode(tests.id('A')), tests.id('VI1'), null, null)), 1::bigint, 'APM A: lists it');
select tests.authenticate_as('crp2_a');
select is(tests.fv_obj(tests.id('EV1'), 'select'), false, 'storage: CRP A2 does not');
select is((select count(*) from field.evidence), 0::bigint, 'nor sees the row');
select tests.authenticate_as('pd_b');
select is(tests.fv_obj(tests.id('EV1'), 'select'), false, 'storage: PD B (other district) does not');
select tests.authenticate_as('ce_a');
select is(tests.fv_obj(tests.id('EV1'), 'select'), false, 'storage: the website editor does not');

-- Evidence on a report: only while it is not accepted.
select tests.authenticate_as('crp_a');
select tests.remember('REP', (select report_id from portal.field_save_report(tests.fv_dcode(tests.id('A')), null, null, tests.fv_version('field.visit_note_sample'),
  tests.id('V1'), null, null, tests.fv_today(), tests.fv_today(),
  '{"meeting_held": false, "topics": ["other"], "overall": "good", "follow_up_needed": false}', true, null, tests.id('VI1'), null, null)));
select tests.remember('EV2', tests.fv_add(tests.id('A'), null, tests.id('REP'), 'application/pdf', 2000, false, null, '00000000-0000-4000-8000-0000000002e2'));
select is(tests.fv_add(tests.id('A'), null, tests.id('REP'), 'application/pdf', 2000, false, null, '00000000-0000-4000-8000-0000000002e2'), tests.id('EV2'),
  'a retried upload with the same client_uuid is the same file');
select ok((tests.fv_ev(tests.id('EV2'))).storage_path like '%.pdf', 'PDF path');
select tests.authenticate_as('apm_a');
select is(portal.field_review_report(tests.fv_dcode(tests.id('A')), tests.id('REP'), 'accept', null), 'accepted', 'APM A accepts the report');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fv_add(tests.id('A'), null, tests.id('REP'), 'image/png', 1000)$$, '22023', 'field: the report is accepted; it takes no more files',
  'an accepted report takes no more files');

-- Lower district limit (configuration): a district override wins over the platform default.
select tests.clear_authentication();
insert into core.settings (key, district_id, value) values ('field.evidence.max_bytes', tests.id('A'), '200000');
select tests.authenticate_as('crp_a');
select throws_ok($$select tests.fv_add(tests.id('A'), tests.id('VI1'), null, 'image/jpeg', 250000)$$, '22023', null, 'the district''s own lower limit applies');
select is((portal.field_overview(tests.fv_dcode(tests.id('A'))) ->> 'max_evidence_bytes')::integer, 200000, 'and the overview reports it');

select tests.clear_authentication();
select * from finish();
rollback;
