-- GENERATED FILE: do not edit by hand.
-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).
-- Scheme catalogue slice 1: stage pipelines and measure indicators for 5 programme categories (DATABASE_DESIGN §14.1.3).
-- Source: supabase/seed/data/schemes.json (docs/SCHEME_CATALOGUE.md §4-6). Runs after 30_programmes_reference.sql.
set standard_conforming_strings = on;

-- Only programmes still at the default (no stages, no measure) are filled: the Super Admin owns the rows afterwards.
update proj.programmes p
   set stages = v.stages, measure_indicator_code = v.measure_indicator_code
  from (values
    ('strategic_target.farm', '[{"code":"identified","name_en":"Identified","name_te":"గుర్తించినవి","counts_as_achievement":false},{"code":"achieved","name_en":"Achieved","name_te":"సాధించినవి","counts_as_achievement":true}]'::jsonb, 'targets.strategic'),
    ('strategic_target.nonfarm', '[{"code":"identified","name_en":"Identified","name_te":"గుర్తించినవి","counts_as_achievement":false},{"code":"achieved","name_en":"Achieved","name_te":"సాధించినవి","counts_as_achievement":true}]'::jsonb, 'targets.strategic'),
    ('credit.fund_source', '[{"code":"mcp_generated","name_en":"MCP generated","name_te":"రూపొందిన ఎంసీపీ"},{"code":"sanctioned","name_en":"Sanctioned","name_te":"మంజూరైనవి"},{"code":"grounded","name_en":"Grounded","name_te":"అమలైనవి"}]'::jsonb, 'credit.linkage_amount'),
    ('social_security.insurance', '[{"code":"identified","name_en":"Identified","name_te":"గుర్తించినవారు","counts_as_achievement":false},{"code":"enrolled","name_en":"Enrolled","name_te":"నమోదైనవారు","counts_as_achievement":true}]'::jsonb, 'socsec.enrolment'),
    ('social_security.pension', '[{"code":"received","name_en":"Claim documents received","name_te":"క్లెయిము పత్రాలు అందినవి","counts_as_achievement":false},{"code":"uploaded","name_en":"Uploaded","name_te":"అప్‌లోడ్ అయినవి","counts_as_achievement":true}]'::jsonb, 'socsec.claim_documents')
  ) as v(category_code, stages, measure_indicator_code)
 where p.category_code = v.category_code
   and p.stages = '[]'::jsonb
   and p.measure_indicator_code is null
   and p.deleted_at is null;

do $$
begin
  if exists (select 1 from (values ('targets.strategic'), ('targets.strategic'), ('credit.linkage_amount'), ('socsec.enrolment'), ('socsec.claim_documents')) as v(code)
              where not exists (select 1 from config.indicators i where i.code = v.code)) then
    raise exception 'seed: a measure indicator of schemes.json is missing from config.indicators';
  end if;
end $$;
