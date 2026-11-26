-- GENERATED FILE: do not edit by hand.
-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).
-- District registry: all 28 LGD districts of the state; status and locale from configuration.
-- Source: data/lgd/andhra_pradesh/districts.csv (Local Government Directory (LGD), Ministry of Panchayati Raj — via the public daily mirror ramseraph.github.io/opendata/lgd; extracted 2026-11-24T08:03:43.174Z) + supabase/seed/data/districts.json
set standard_conforming_strings = on;

insert into core.districts (code, name_en, lgd_code, status, default_locale, source_system, source_record_id) values
  ('alluri-sitharama-raju', 'Alluri Sitharama Raju', '745', 'planned', 'te', 'lgd', 'district:745'),
  ('anakapalli', 'Anakapalli', '744', 'planned', 'te', 'lgd', 'district:744'),
  ('ananthapuramu', 'Ananthapuramu', '502', 'planned', 'te', 'lgd', 'district:502'),
  ('annamayya', 'Annamayya', '753', 'planned', 'te', 'lgd', 'district:753'),
  ('bapatla', 'Bapatla', '750', 'planned', 'te', 'lgd', 'district:750'),
  ('chittoor', 'Chittoor', '503', 'planned', 'te', 'lgd', 'district:503'),
  ('dr-br-ambedkar-konaseema', 'Dr. B.R. Ambedkar Konaseema', '747', 'planned', 'te', 'lgd', 'district:747'),
  ('east-godavari', 'East Godavari', '505', 'planned', 'te', 'lgd', 'district:505'),
  ('eluru', 'Eluru', '748', 'planned', 'te', 'lgd', 'district:748'),
  ('guntur', 'Guntur', '506', 'planned', 'te', 'lgd', 'district:506'),
  ('kakinada', 'Kakinada', '746', 'planned', 'te', 'lgd', 'district:746'),
  ('krishna', 'Krishna', '510', 'planned', 'te', 'lgd', 'district:510'),
  ('kurnool', 'Kurnool', '511', 'planned', 'te', 'lgd', 'district:511'),
  ('markapuram', 'Markapuram', '790', 'planned', 'te', 'lgd', 'district:790'),
  ('nandyal', 'Nandyal', '755', 'planned', 'te', 'lgd', 'district:755'),
  ('ntr', 'Ntr', '749', 'planned', 'te', 'lgd', 'district:749'),
  ('palnadu', 'Palnadu', '751', 'planned', 'te', 'lgd', 'district:751'),
  ('parvathipuram-manyam', 'Parvathipuram Manyam', '743', 'pilot', 'te', 'lgd', 'district:743'),
  ('polavaram', 'Polavaram', '791', 'planned', 'te', 'lgd', 'district:791'),
  ('prakasam', 'Prakasam', '517', 'planned', 'te', 'lgd', 'district:517'),
  ('sri-potti-sriramulu-nellore', 'Sri Potti Sriramulu Nellore', '515', 'planned', 'te', 'lgd', 'district:515'),
  ('sri-sathya-sai', 'Sri Sathya Sai', '754', 'planned', 'te', 'lgd', 'district:754'),
  ('srikakulam', 'Srikakulam', '519', 'planned', 'te', 'lgd', 'district:519'),
  ('tirupati', 'Tirupati', '752', 'planned', 'te', 'lgd', 'district:752'),
  ('visakhapatnam', 'Visakhapatnam', '520', 'planned', 'te', 'lgd', 'district:520'),
  ('vizianagaram', 'Vizianagaram', '521', 'pilot', 'te', 'lgd', 'district:521'),
  ('west-godavari', 'West Godavari', '523', 'planned', 'te', 'lgd', 'district:523'),
  ('ysr-kadapa', 'Y.S.R. Kadapa', '504', 'planned', 'te', 'lgd', 'district:504')
on conflict (lgd_code) do update
  set name_en = excluded.name_en, source_system = excluded.source_system, source_record_id = excluded.source_record_id
  where (core.districts.name_en, core.districts.source_system, core.districts.source_record_id)
        is distinct from (excluded.name_en, excluded.source_system, excluded.source_record_id);

-- Public site switched on for the configured districts (core.settings district override; DATABASE_DESIGN §10.1).
-- Insert-if-missing: switching a site off later in the portal is never reverted by re-seeding.
insert into core.settings (key, district_id, value, description)
select 'public_site.enabled', d.id, 'true'::jsonb, 'Public site switched on by configuration (supabase/seed/data/districts.json public_site).'
  from core.districts d where d.lgd_code = any (array['521', '743']::text[])
on conflict on constraint settings_key_district_uniq do nothing;

do $$
begin
  if (select count(*) from core.districts where source_system = 'lgd') < 28 then
    raise exception 'seed: expected 28 LGD districts';
  end if;
end $$;
