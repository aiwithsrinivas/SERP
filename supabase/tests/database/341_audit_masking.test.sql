-- Masking in the Audit explorer (DATABASE_DESIGN §11.1; OPEN_DECISIONS #382): values of the columns configured in
-- core.settings audit.masked_fields ("*", "schema.*", "schema.table") come out as "[masked]" in the list, the detail and
-- the export, on top of the row trigger's own redaction; nulls stay null; other columns are untouched; the configuration
-- is data (changing the setting changes the masking, no code). Pilots come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.am_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.am_event(p_key text)
returns jsonb language sql volatile set search_path = ''
as $$
  select jsonb_build_object('before', e.before, 'after', e.after)
    from portal.audit_event(tests.am_code(tests.id('A')), false, tests.id(p_key)) e
$$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== the pure function =========================================================================
select is(audit.mask('{"*": ["latitude"]}', 'field.visits', '{"latitude": 17.1, "note": "x"}'),
          '{"latitude": "[masked]", "note": "x"}'::jsonb, 'mask: "*" applies to every record type');
select is(audit.mask('{"mkt.*": ["contact_phone"]}', 'mkt.buyers', '{"contact_phone": "99"}'),
          '{"contact_phone": "[masked]"}'::jsonb, 'mask: "schema.*" applies to the schema');
select is(audit.mask('{"mkt.buyers": ["contact_phone"]}', 'mkt.enquiries', '{"contact_phone": "99"}'),
          '{"contact_phone": "99"}'::jsonb, 'mask: a table entry does not reach another table');
select is(audit.mask('{"*": ["latitude"]}', 'field.visits', '{"latitude": null}'), '{"latitude": null}'::jsonb, 'mask: null stays null');
select is(audit.mask('{"*": ["latitude"]}', 'field.visits', null), null, 'mask: no data, nothing to mask');
select is(audit.mask(null, 'field.visits', '{"latitude": 1}'), '{"latitude": 1}'::jsonb, 'mask: no configuration, unchanged');
select is(audit.mask('{"*": "latitude"}', 'field.visits', '{"latitude": 1}'), '{"latitude": 1}'::jsonb, 'mask: a malformed entry is ignored');

-- ===== the seeded configuration ==================================================================
select ok(jsonb_typeof(core.setting('audit.masked_fields')) = 'object', 'audit.masked_fields is seeded as an object');
select ok(core.setting('audit.masked_fields') -> 'mkt.buyers' ? 'contact_phone', 'buyer contacts are masked by default (SECURITY_DESIGN §6)');
select ok(core.setting('audit.masked_fields') -> 'mkt.enquiries' ? 'contact_email', 'enquiry contacts are masked by default');
select ok(exists (select 1 from config.setting_definitions where key = 'audit.masked_fields' and value_type = 'json' and not district_override),
  'audit.masked_fields is described: json, platform-wide');
select ok(exists (select 1 from config.setting_definitions where key = 'audit.export.max_rows' and value_type = 'integer' and not district_override),
  'audit.export.max_rows is described: integer, platform-wide');

-- Events that carry unredacted sensitive values (e.g. written before a column was added to a trigger's redaction list).
insert into audit.events (id, district_id, action, entity_type, entity_id, before, after) values
  (tests.remember('mBuyer', gen_random_uuid()), tests.id('A'), 'update', 'mkt.buyers', 'b1',
   '{"contact_phone": "9000000001", "name": "Buyer"}', '{"contact_phone": "9000000002", "contact_email": null, "name": "Buyer 2"}'),
  (tests.remember('mVisit', gen_random_uuid()), tests.id('A'), 'insert', 'field.visits', 'v1',
   null, '{"latitude": 18.1, "longitude": 83.4, "purpose": "review"}'),
  (tests.remember('mProfile', gen_random_uuid()), tests.id('A'), 'update', 'iam.profiles', 'p1',
   '{"email": "old@example.invalid"}', '{"email": "new@example.invalid", "full_name": "Staff"}'),
  (tests.remember('mPlain', gen_random_uuid()), tests.id('A'), 'update', 'content.products', 'c1',
   '{"name_en": "Pickle"}', '{"name_en": "Mango pickle"}');

select tests.authenticate_as('da_a');
select is(tests.am_event('mBuyer') #>> '{before,contact_phone}', '[masked]', 'detail: buyer phone before is masked');
select is(tests.am_event('mBuyer') #>> '{after,contact_phone}', '[masked]', 'detail: buyer phone after is masked');
select is(tests.am_event('mBuyer') -> 'after' -> 'contact_email', 'null'::jsonb, 'detail: a null contact stays null');
select is(tests.am_event('mBuyer') #>> '{after,name}', 'Buyer 2', 'detail: other columns are shown');
select is(tests.am_event('mVisit') #>> '{after,latitude}', '[masked]', 'detail: coordinates are masked for every type ("*")');
select is(tests.am_event('mVisit') #>> '{after,purpose}', 'review', 'detail: the visit purpose is shown');
select is(tests.am_event('mProfile') #>> '{after,email}', '[masked]', 'detail: staff e-mail is masked ("iam.*")');
select is(tests.am_event('mPlain') #>> '{after,name_en}', 'Mango pickle', 'detail: an unconfigured record type is unchanged');
select is((select after ->> 'contact_phone' from portal.audit_events(tests.am_code(tests.id('A')), false,
             (now() at time zone 'Asia/Kolkata')::date - 1, (now() at time zone 'Asia/Kolkata')::date, 'mkt.buyers', null, null, 'b1', null, null, 10)),
  '[masked]', 'list: masked too');
select is((select after ->> 'contact_phone' from portal.audit_export(tests.am_code(tests.id('A')), false,
             (now() at time zone 'Asia/Kolkata')::date - 1, (now() at time zone 'Asia/Kolkata')::date, 'mkt.buyers', null, null, 'b1')),
  '[masked]', 'export: masked too');
select tests.clear_authentication();

-- The Super Admin sees masked values as well (masking is about the screen and the file, not the role).
select tests.authenticate_as('super');
select is(tests.am_event('mBuyer') #>> '{after,contact_phone}', '[masked]', 'Super Admin: masked as well');
select tests.clear_authentication();

-- Configuration, not code: the Super Admin adds a column and the explorer masks it from then on.
update core.settings set value = value || '{"content.products": ["name_en"]}'::jsonb where key = 'audit.masked_fields' and district_id is null;
select tests.authenticate_as('da_a');
select is(tests.am_event('mPlain') #>> '{after,name_en}', '[masked]', 'a column added to the setting is masked at once');
select tests.clear_authentication();

-- The stored event is unchanged (append-only; masking happens on the way out).
select is((select after ->> 'contact_phone' from audit.events where id = tests.id('mBuyer')), '9000000002', 'the stored event is not rewritten');

select * from finish();
rollback;
