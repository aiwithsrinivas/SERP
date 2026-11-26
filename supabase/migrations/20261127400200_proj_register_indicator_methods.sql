-- Module: programmes · Mark the six CBO count indicators as register-backed on databases seeded before
-- 20261127400000_inst_register_links.sql (OPEN_DECISIONS #93).
-- The indicator seed is insert-if-missing, so a database whose config.indicators rows were inserted before `method` was
-- added to supabase/seed/data/indicators.json (the hosted project, seeded 27-Nov-2026) keeps method = 'aggregate'.
-- This one-time, additive data step changes only rows still at the default and only for the codes whose institution
-- type names them in inst.institution_types (count_indicator_code / members_indicator_code), so no code list is
-- repeated here and a Super Admin's own change (any non-default method) is left alone. On a fresh database it updates
-- nothing (migrations run before seeds; the seed then inserts these rows with method = 'register').
-- Nothing is shown differently until a district switches on dashboard.register_counts.enabled (default false, #94).

update config.indicators i
   set method = 'register'
 where i.method = 'aggregate'
   and i.deleted_at is null
   and i.code in (select t.count_indicator_code from inst.institution_types t where t.count_indicator_code is not null
                  union
                  select t.members_indicator_code from inst.institution_types t where t.members_indicator_code is not null);
