-- Geography path maintenance (geo.geo_units) and the generic geo_path trigger for business tables.
begin;
select no_plan();
select tests.setup_cast();

-- ===== geo.geo_units path trigger ==============================================================
select is(tests.path(tests.id('V1'))::text,
  tests.path(tests.id('M1'))::text || '.' || (select code from geo.geo_units where id = tests.id('V1')),
  'village path = mandal path . village code');
select is(tests.path(tests.id('M1'))::text,
  tests.path(tests.id('DA'))::text || '.' || (select code from geo.geo_units where id = tests.id('M1')),
  'mandal path = district path . mandal code');
select is((select count(*) from geo.geo_units g join geo.geo_units p on p.id = g.parent_id
            where g.path::text <> p.path::text || '.' || g.code),
  0::bigint, 'every unit''s path extends its parent''s path');
select is((select count(*) from geo.geo_units g join geo.geo_units p on p.id = g.parent_id where g.district_id <> p.district_id),
  0::bigint, 'no unit sits under another district''s unit');

insert into geo.geo_units (district_id, level, parent_id, code, name_en, path, source_system)
values (tests.id('A'), 'cluster', tests.id('M1'), 'c_test', 'Test cluster', 'forged.path', 'serp');
select is((select path::text from geo.geo_units where code = 'c_test'),
  tests.path(tests.id('M1'))::text || '.c_test', 'a client-supplied path is replaced by the computed one');

insert into geo.geo_units (district_id, level, parent_id, code, name_en, source_system)
values (tests.id('A'), 'village', (select id from geo.geo_units where code = 'c_test'), 'v_test', 'Test village in cluster', 'manual');
select is((select path::text from geo.geo_units where code = 'v_test'),
  tests.path(tests.id('M1'))::text || '.c_test.v_test', 'villages may sit under a cluster');

select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en) values (tests.id('A'), 'mandal', tests.id('V1'), 'm_bad', 'Bad')$$,
  '23514', null, 'a mandal cannot sit under a village');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en) values (tests.id('A'), 'habitation', tests.id('M1'), 'h_bad', 'Bad')$$,
  '23514', null, 'a habitation must sit under a village');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en) values (tests.id('B'), 'habitation', tests.id('V1'), 'h_bad2', 'Bad')$$,
  '23514', null, 'a parent from another district is rejected');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en) values (tests.id('A'), 'village', null, 'v_orphan', 'Orphan')$$,
  '23514', null, 'a non-district unit needs a parent');
select throws_ok($$insert into geo.geo_units (district_id, level, parent_id, code, name_en) values (tests.id('A'), 'mandal', tests.id('DA'), 'Bad Code', 'Bad')$$,
  '23514', null, 'codes must be short lower-case labels');

-- Moving or recoding a unit re-derives its descendants and the scopes rooted at it.
select tests.create_user('cluster_crp');
select tests.assign('cluster_crp', 'crp', tests.id('A'), (select id from geo.geo_units where code = 'c_test'));
update geo.geo_units set code = 'c_moved' where code = 'c_test';
select is((select path::text from geo.geo_units where code = 'v_test'),
  tests.path(tests.id('M1'))::text || '.c_moved.v_test', 'renaming a cluster code updates the paths below it');
select is((select min(scope_path::text) from authz.user_scopes where user_id = tests.uid('cluster_crp')),
  tests.path(tests.id('M1'))::text || '.c_moved', 'scopes rooted at the moved unit follow the new path');
update geo.geo_units set parent_id = tests.id('M2') where code = 'c_moved';
select is((select path::text from geo.geo_units where code = 'v_test'),
  tests.path(tests.id('M2'))::text || '.c_moved.v_test', 'moving a cluster to another mandal re-roots its villages');

-- ===== generic geo.tg_set_geo_path() on a district table =======================================
create table tests.sample_records (
  id          uuid primary key default gen_random_uuid(),
  district_id uuid not null,
  geo_unit_id uuid,
  geo_path    extensions.ltree,
  note        text
);
create trigger sample_records_geo_path before insert or update on tests.sample_records
  for each row execute function geo.tg_set_geo_path();

insert into tests.sample_records (district_id, geo_unit_id, note) values (tests.id('A'), tests.id('V1'), 'in A');
select is((select geo_path::text from tests.sample_records where note = 'in A'), tests.path(tests.id('V1'))::text,
  'geo_path is denormalised from geo_unit_id');

insert into tests.sample_records (district_id, geo_unit_id, geo_path, note) values (tests.id('A'), tests.id('V1'), 'forged', 'forged');
select is((select geo_path::text from tests.sample_records where note = 'forged'), tests.path(tests.id('V1'))::text,
  'a client-supplied geo_path is overwritten');

insert into tests.sample_records (district_id, geo_unit_id, geo_path, note) values (tests.id('A'), null, 'forged', 'no geo');
select is((select geo_path from tests.sample_records where note = 'no geo'), null::extensions.ltree,
  'no geo_unit_id: geo_path is null (district-level record)');

select throws_ok($$insert into tests.sample_records (district_id, geo_unit_id) values (tests.id('A'), tests.id('VB1'))$$,
  '23514', null, 'a record cannot reference another district''s geography');
select throws_ok($$insert into tests.sample_records (district_id, geo_unit_id) values (tests.id('A'), gen_random_uuid())$$,
  '23503', null, 'a record cannot reference an unknown geography unit');

update tests.sample_records set geo_unit_id = tests.id('V2') where note = 'in A';
select is((select geo_path::text from tests.sample_records where note = 'in A'), tests.path(tests.id('V2'))::text,
  'changing geo_unit_id updates geo_path');
select throws_ok($$update tests.sample_records set district_id = tests.id('B') where note = 'in A'$$,
  '23514', null, 'moving a record to another district without matching geography is rejected');

select * from finish();
rollback;
