-- Module: programmes + dashboard · figure units and precision for the DRDA data loads (DATABASE_DESIGN §14.1.1, §14.1.3;
-- docs/data/DRDA_VIZIANAGARAM_2026-11-26.md; OPEN_DECISIONS #207).
-- Additive / widening only (no data change, nothing dropped or narrowed):
--   1. Two more indicator units: acres (land extent) and tonnes (quantities such as paddy procured). The unit lists of
--      config.indicators, proj.aggregate_reports and proj.targets are widened from count | percent | inr_crore.
--   2. Four decimals instead of two on figure and target values: DRDA reports state amounts in ₹ lakh, and ₹ lakh with two
--      decimals is ₹ crore with four (e.g. ₹30.24 lakh = ₹0.3024 crore). numeric(18,2) -> numeric(20,4) keeps the same 16
--      integer digits, so no existing value can fail.

alter table config.indicators drop constraint indicators_unit_check;
alter table config.indicators add constraint indicators_unit_check
  check (unit in ('count', 'percent', 'inr_crore', 'acres', 'tonnes'));
comment on column config.indicators.unit is 'count | percent | inr_crore (amounts in ₹ crore) | acres (land extent) | tonnes (metric tonnes). Copied onto every figure of the indicator.';

alter table proj.aggregate_reports drop constraint aggregate_reports_unit_check;
alter table proj.aggregate_reports add constraint aggregate_reports_unit_check
  check (unit in ('count', 'percent', 'inr_crore', 'acres', 'tonnes'));
comment on column proj.aggregate_reports.unit is 'count | percent | inr_crore | acres | tonnes, copied from the indicator by trigger.';

alter table proj.targets drop constraint targets_unit_check;
alter table proj.targets add constraint targets_unit_check
  check (unit in ('count', 'percent', 'inr_crore', 'acres', 'tonnes'));
comment on column proj.targets.unit is 'count | percent | inr_crore | acres | tonnes, copied from the programme''s measure indicator by trigger.';

alter table proj.aggregate_reports
  alter column value type numeric(20, 4),
  alter column target_value type numeric(20, 4),
  alter column achieved_value type numeric(20, 4);
comment on column proj.aggregate_reports.value is 'The figure, for indicators of shape value (up to four decimals: ₹ lakh with two decimals is ₹ crore with four).';
comment on column proj.aggregate_reports.target_value is 'Target / identified, for indicators of shape pair (up to four decimals).';
comment on column proj.aggregate_reports.achieved_value is 'Achieved / grounded, for indicators of shape pair (up to four decimals).';

alter table proj.targets alter column target_value type numeric(20, 4);
comment on column proj.targets.target_value is 'The target in the unit of the programme''s measure indicator (>= 0; whole for counts; <= 100 for percent; up to four decimals).';
