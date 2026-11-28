-- A restore cannot bypass a workflow or trust rule (DATABASE_DESIGN §11.2; OPEN_DECISIONS #389): portal.recycle_restore is
-- an ordinary security-invoker UPDATE of deleted_at, so the owning table's guards run as for any edit:
--   * content workflow (content.tg_workflow_guard): an approved product stays locked; a published one needs content.publish;
--   * buyer lots (mkt.tg_lot_guard): a published lot must be withdrawn first; a checked lot comes back unchecked;
--   * trust ladder (core.tg_trust_verify_guard): a verified CHC entry comes back reported (to be verified again);
--   * a linked record that is itself deleted refuses the restore; a live duplicate slug refuses it (23505).
-- Fixtures are written as the table owner (system load). Pilots come from configuration.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.rg_code(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.rg_category()
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> 0 ->> 'key' $$;
create or replace function tests.rg_product(p_slug text, p_status text, p_deleted boolean)
returns uuid language plpgsql volatile security definer set search_path = ''
as $$
declare v uuid;
begin
  insert into content.products (district_id, slug, category, name_en, producer_type, producer_consent_recorded_at, status, source_system)
  values (tests.id('A'), p_slug, tests.rg_category(), 'Guard ' || p_slug, 'shg', now(), p_status, 'test') returning id into v;
  if p_deleted then update content.products set deleted_at = now() - interval '1 day' where id = v; end if;
  return v;
end;
$$;
create or replace function tests.rg_row(p_table text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v jsonb;
begin
  if p_table not in ('content.products', 'mkt.lots', 'chc.equipment', 'chc.bookings') then raise exception 'rg_row: % not allowed', p_table; end if;
  execute format('select to_jsonb(t) from %s t where t.id = $1', p_table) into v using p_id;
  return v;
end;
$$;
grant execute on all functions in schema tests to authenticated, anon;

-- A restorer who may edit drafts but not publish: core.recycle.restore + content.page.update, delegated.
insert into iam.roles (key, name_en, level) values ('test_restorer', 'Test restorer', 50);
insert into iam.role_permissions (role_id, permission_code)
select tests.role_id('test_restorer'), p from unnest(array['core.district.read', 'core.recycle.restore', 'content.page.read', 'content.page.update']) p;
insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, reason)
values ('recycle_bin.restore', tests.role_id('test_restorer'), null, 'allow', 'test restorer');
select tests.create_user('restorer');
select tests.assign('restorer', 'test_restorer', tests.id('A'));

-- ===== content workflow ===========================================================================
select tests.remember('pApproved', tests.rg_product('rg-approved', 'approved', true));
select tests.remember('pPublished', tests.rg_product('rg-published', 'published', true));
select tests.remember('pDraft', tests.rg_product('rg-draft', 'draft', true));
select tests.remember('pDup', tests.rg_product('rg-dup', 'draft', true));
select tests.rg_product('rg-dup', 'draft', false); -- a live product now uses the same slug

select tests.authenticate_as('da_a');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'content.products', tests.id('pApproved'), null)$$,
  '42501', null, 'an approved product cannot be restored while it stays approved (workflow guard)');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'content.products', tests.id('pDup'), null)$$,
  '23505', 'recycle: a live record already uses the same name or code; change that record first', 'a live duplicate slug refuses the restore');
select tests.clear_authentication();

select tests.authenticate_as('restorer');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'content.products', tests.id('pPublished'), null)$$,
  '42501', null, 'a published product needs content.publish to come back (workflow guard)');
select lives_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'content.products', tests.id('pDraft'), null)$$,
  'the same restorer may restore a draft');
select tests.clear_authentication();
select is(tests.rg_row('content.products', tests.id('pPublished')) ->> 'deleted_at' is not null, true, 'the published product is still deleted');
select is(tests.rg_row('content.products', tests.id('pApproved')) ->> 'deleted_at' is not null, true, 'the approved product is still deleted');
select is(tests.rg_row('content.products', tests.id('pDraft')) ->> 'status', 'draft', 'the draft came back as a draft');

select tests.authenticate_as('da_a');
select lives_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'content.products', tests.id('pPublished'), null)$$,
  'the District Admin (content.publish) may restore the published product');
select tests.clear_authentication();
select is(tests.rg_row('content.products', tests.id('pPublished')) ->> 'trust_level', 'published', 'it keeps its publication (and its trust level)');

-- ===== buyer lots ================================================================================
insert into mkt.commodities (code, kind, name_en) values ('rg_test_rice', 'produce', 'Guard test rice');
create or replace function tests.rg_lot(p_status text, p_checked boolean)
returns uuid language plpgsql volatile security definer set search_path = ''
as $$
declare v uuid;
begin
  insert into mkt.lots (district_id, geo_unit_id, code, kind, commodity_id, stage, qty_t, months, season_year, status, trust_level,
                        verified_at, published_at)
  values (tests.id('A'), tests.id('M1'), 'x', 'produce', (select id from mkt.commodities where code = 'rg_test_rice'), 'stock', 5, '{1}', 2026,
          p_status, case when p_checked then 'verified' else 'reported' end::core.trust_level,
          case when p_checked then now() end, case when p_status = 'published' then now() end)
  returning id into v;
  update mkt.lots set deleted_at = now() - interval '2 days' where id = v;
  return v;
end;
$$;
select tests.remember('lotChecked', tests.rg_lot('draft', true));
select tests.remember('lotPublished', tests.rg_lot('published', true));
select is(tests.rg_row('mkt.lots', tests.id('lotChecked')) ->> 'trust_level', 'verified', 'fixture: a checked lot in the bin');

select tests.authenticate_as('super');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'mkt.lots', tests.id('lotPublished'), null)$$,
  '22023', null, 'a published lot cannot come back as it is (withdraw first; lot guard)');
select lives_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'mkt.lots', tests.id('lotChecked'), null)$$,
  'Super Admin: restores the checked lot');
select tests.clear_authentication();
select is(tests.rg_row('mkt.lots', tests.id('lotChecked')) ->> 'trust_level', 'reported', 'the restored lot is unchecked again (trust rule)');
select is(tests.rg_row('mkt.lots', tests.id('lotChecked')) ->> 'verified_at', null, 'its earlier check no longer applies');

-- ===== trust ladder and linked records (CHC) =====================================================
insert into chc.centres (id, district_id, geo_unit_id, name_en) values (tests.remember('rgC', gen_random_uuid()), tests.id('A'), tests.id('V1'), 'Guard centre');
insert into chc.equipment (id, centre_id, district_id, equipment_type, label, trust_level, verified_at)
values (tests.remember('rgE', gen_random_uuid()), tests.id('rgC'), tests.id('A'), 'tractor', 'Guard tractor', 'verified', now());
insert into chc.bookings (id, centre_id, equipment_id, district_id, hire_date, quantity, charge_unit, charges)
values (tests.remember('rgH', gen_random_uuid()), tests.id('rgC'), tests.id('rgE'), tests.id('A'), (now() at time zone 'Asia/Kolkata')::date, 2, 'hour', 400);
update chc.bookings set deleted_at = now() - interval '1 day' where id = tests.id('rgH');
update chc.equipment set deleted_at = now() - interval '1 day' where id = tests.id('rgE');

select tests.authenticate_as('da_a');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'chc.equipment', tests.id('rgE'), null)$$,
  '42501', null, 'DA A: restoring CHC equipment needs chc.centre.update (the registry''s permission)');
select tests.clear_authentication();

select tests.authenticate_as('super');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'chc.bookings', tests.id('rgH'), null)$$,
  '22023', 'recycle: a linked record in chc.equipment is deleted; restore it first', 'a hire entry of deleted equipment cannot come back first');
select lives_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'chc.equipment', tests.id('rgE'), null)$$, 'the equipment first');
select lives_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'chc.bookings', tests.id('rgH'), null)$$, 'then its hire entry');
select tests.clear_authentication();
select is(tests.rg_row('chc.equipment', tests.id('rgE')) ->> 'trust_level', 'reported', 'restored verified equipment is reported again (trust ladder)');
select is(tests.rg_row('chc.equipment', tests.id('rgE')) ->> 'verified_at', null, 'its verification no longer applies');
select is(tests.rg_row('chc.bookings', tests.id('rgH')) ->> 'deleted_at', null, 'the hire entry is live');

-- ===== rows removed by an import rollback stay with that batch ===================================
-- Fixture batch written with triggers off (its own guard enforces the upload -> commit -> rollback steps).
set local session_replication_role = replica;
insert into exchange.import_batches (id, district_id, template_code, external_system, file_name, file_kind, file_sha256, file_bytes, headers,
                                     status, rolled_back_at, rollback_reason)
values (tests.remember('rgBatch', gen_random_uuid()), tests.id('A'), (select code from exchange.templates order by code limit 1),
        (select code from exchange.external_systems order by code limit 1), 'equipment.csv', 'csv', repeat('a', 64), 10, '["label"]',
        'rolled_back', now(), 'test rollback');
set local session_replication_role = origin;
insert into chc.equipment (id, centre_id, district_id, equipment_type, label, import_batch_id, source_system)
values (tests.remember('rgImported', gen_random_uuid()), tests.id('rgC'), tests.id('A'), 'tiller', 'Imported tiller', tests.id('rgBatch'), 'import');
update chc.equipment set deleted_at = now(), record_status = 'deleted' where id = tests.id('rgImported');
select tests.authenticate_as('super');
select throws_ok($$select portal.recycle_restore(tests.rg_code(tests.id('A')), 'chc.equipment', tests.id('rgImported'), null)$$,
  '22023', 'recycle: the record was removed by rolling back its import; import it again instead',
  'a row removed by an import rollback is not restored (the batch stays rolled back)');
select tests.clear_authentication();
select ok(tests.rg_row('chc.equipment', tests.id('rgImported')) ->> 'deleted_at' is not null, 'it stays deleted');

select * from finish();
rollback;
