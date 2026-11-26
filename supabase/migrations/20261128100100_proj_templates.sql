-- Module: projects · The first two project-type templates (configuration, DATABASE_DESIGN §14.1.2; ADR-17 F7).
-- State templates (district_id null), version 1, published. Insert-if-missing: the Super Admin owns the rows afterwards
-- and changes them by publishing a new version (a published version is immutable, proj.tg_project_type_guard).
--  1. ent.women_entrepreneurs: SERP's women-entrepreneur pipeline as data (CLAUDE.md principle 5). Units are individual
--     enterprises; stages and their definitions are SERP's dashboard footnotes (SCHEME_CATALOGUE §2, pipeline EP:
--     Identified -> Credit sanctioned -> Grounded); sectors are SCHEME_CATALOGUE §3. SERP has stated no SLA for these
--     stages, so the milestones carry no planned date (sla_days null) until the Super Admin sets them (OPEN_DECISIONS #101).
--     The finer steps (MCP generated, disbursed) are part of SERP's Identified / Credit sanctioned definitions and are
--     not separate stages (OPEN_DECISIONS #102).
--  2. generic.facility_project: the default project stages of DISTRICT_PROJECTS_AND_SERVICES §2.2 for a sanctioned
--     facility or asset project, the document checklist of CORE_FOUNDATION §14.8 and the SLA offsets CORE_FOUNDATION §5
--     gives as its example (DPR + 7 days, funds released + 30, grounded + 90), marked as examples to be confirmed.
-- Telugu labels are working translations pending native-speaker review. No district, mandal or member literal.

insert into proj.project_types (code, version, district_id, name_en, name_te, description_en, category_code, programme_id, status,
                                published_at, template, source_system, source_record_id)
values
(
  'ent.women_entrepreneurs', 1, null,
  'Women entrepreneurs pipeline', 'మహిళా వ్యవస్థాపకుల పైప్‌లైన్',
  'SHG women who run their own enterprise, tracked one enterprise (unit) at a time through SERP''s stages: Identified (CC identified and MCP generated), Credit sanctioned (loan sanctioned and disbursed), Grounded (asset grounded and asset details uploaded). Counts of entrepreneurs come from these units. No member name or personal data is recorded (pilot depth, OPEN_DECISIONS #10).',
  null, null, 'published', now(),
  $template${
    "sources_en": "Stage names and definitions: SERP PD dashboard footnotes as captured on 24-Nov-2026 (SCHEME_CATALOGUE §2, pipeline EP). Sectors and their farm / non-farm groups: SCHEME_CATALOGUE §3. No SLA has been stated by SERP for these stages.",
    "legs": [
      {"key": "enterprises", "name_en": "Enterprises", "name_te": "సంస్థలు", "lead": true}
    ],
    "project_stages": [
      {"code": "open", "name_en": "Open", "name_te": "కొనసాగుతోంది", "canonical": "executing"},
      {"code": "closed", "name_en": "Closed", "name_te": "ముగిసింది", "canonical": "closed"},
      {"code": "on_hold", "name_en": "On hold", "name_te": "నిలిపివేయబడింది", "canonical": "on_hold"}
    ],
    "unit_stages": [
      {"code": "identified", "name_en": "Identified", "name_te": "గుర్తించబడింది", "canonical": "proposed",
       "description_en": "CC identified and MCP generated (SERP dashboard definition)."},
      {"code": "credit_sanctioned", "name_en": "Credit sanctioned", "name_te": "రుణం మంజూరైంది", "canonical": "funded",
       "description_en": "Loan sanctioned and disbursed (SERP dashboard definition)."},
      {"code": "grounded", "name_en": "Grounded", "name_te": "గ్రౌండ్ అయింది", "canonical": "grounded", "counts_as_achievement": true,
       "description_en": "Asset grounded and asset details uploaded (SERP dashboard definition)."},
      {"code": "on_hold", "name_en": "On hold", "name_te": "నిలిపివేయబడింది", "canonical": "on_hold"},
      {"code": "dropped", "name_en": "Dropped", "name_te": "విరమించబడింది", "canonical": "cancelled"}
    ],
    "milestones": [
      {"code": "credit_sanctioned", "name_en": "Credit sanctioned", "name_te": "రుణం మంజూరు", "applies_to": "unit", "stage": "credit_sanctioned", "sla_days": null},
      {"code": "grounded", "name_en": "Grounded", "name_te": "గ్రౌండింగ్", "applies_to": "unit", "stage": "grounded", "sla_days": null}
    ],
    "documents": [
      {"code": "asset_details", "name_en": "Asset details", "name_te": "ఆస్తి వివరాలు", "gates_stage": "grounded"}
    ],
    "project_fields": [],
    "unit": {
      "kinds": ["individual_enterprise"],
      "label": "none",
      "sector_required": true,
      "sectors": [
        {"code": "agriculture", "group": "farm", "name_en": "Agriculture", "name_te": "వ్యవసాయం"},
        {"code": "horticulture", "group": "farm", "name_en": "Horticulture", "name_te": "ఉద్యానవనం"},
        {"code": "livestock", "group": "farm", "name_en": "Livestock", "name_te": "పశుసంవర్ధకం"},
        {"code": "fisheries", "group": "farm", "name_en": "Fisheries", "name_te": "మత్స్య"},
        {"code": "sericulture", "group": "farm", "name_en": "Sericulture", "name_te": "పట్టు పరిశ్రమ"},
        {"code": "apiculture", "group": "farm", "name_en": "Apiculture", "name_te": "తేనెటీగల పెంపకం"},
        {"code": "manufacturing", "group": "non_farm", "name_en": "Manufacturing", "name_te": "తయారీ"},
        {"code": "services", "group": "non_farm", "name_en": "Services", "name_te": "సేవలు"},
        {"code": "trading", "group": "non_farm", "name_en": "Trading", "name_te": "వ్యాపారం"}
      ]
    }
  }$template$::jsonb,
  'platform', 'template:ent.women_entrepreneurs:v1'
),
(
  'generic.facility_project', 1, null,
  'Facility or asset project', 'సౌకర్యం / ఆస్తి ప్రాజెక్టు',
  'A sanctioned project that delivers one or more facilities, sites or assets (each a unit): the default stages of DISTRICT_PROJECTS_AND_SERVICES §2.2 and the document checklist of CORE_FOUNDATION §14.8. The SLA offsets (DPR + 7 days, funds released + 30, grounded + 90) are the example of CORE_FOUNDATION §5, to be confirmed by the Super Admin.',
  null, null, 'published', now(),
  $template${
    "sources_en": "Stages: DISTRICT_PROJECTS_AND_SERVICES §2.2 (default stages), with Closed and the exception statuses of CORE_FOUNDATION §3. Documents: CORE_FOUNDATION §14.8. SLA offsets: the example of CORE_FOUNDATION §5, to be confirmed.",
    "legs": [
      {"key": "main", "name_en": "Main", "name_te": "ప్రధాన", "lead": true}
    ],
    "project_stages": [
      {"code": "sanctioned", "name_en": "Sanctioned", "name_te": "మంజూరైంది", "canonical": "sanctioned"},
      {"code": "funds_released", "name_en": "Funds released to ZS", "name_te": "జిల్లా సమాఖ్యకు నిధుల విడుదల", "canonical": "funded"},
      {"code": "fpo_identified", "name_en": "FPO identified", "name_te": "FPO గుర్తింపు", "canonical": "preparing"},
      {"code": "due_diligence", "name_en": "Due diligence", "name_te": "డ్యూ డిలిజెన్స్", "canonical": "preparing"},
      {"code": "dpr_approved", "name_en": "DPR approved", "name_te": "DPR ఆమోదం", "canonical": "preparing"},
      {"code": "agreement", "name_en": "Agreement / MoU", "name_te": "ఒప్పందం / MoU", "canonical": "preparing"},
      {"code": "works", "name_en": "Procurement and works", "name_te": "కొనుగోలు మరియు పనులు", "canonical": "executing"},
      {"code": "installed", "name_en": "Installed (grounded)", "name_te": "స్థాపించబడింది (గ్రౌండ్)", "canonical": "grounded", "counts_as_achievement": true},
      {"code": "operating", "name_en": "Operating", "name_te": "నడుస్తోంది", "canonical": "operating", "counts_as_achievement": true},
      {"code": "outcomes", "name_en": "Outcomes", "name_te": "ఫలితాలు", "canonical": "operating", "counts_as_achievement": true},
      {"code": "closed", "name_en": "Closed", "name_te": "ముగిసింది", "canonical": "closed", "counts_as_achievement": true},
      {"code": "on_hold", "name_en": "On hold", "name_te": "నిలిపివేయబడింది", "canonical": "on_hold"},
      {"code": "cancelled", "name_en": "Cancelled", "name_te": "రద్దయింది", "canonical": "cancelled"}
    ],
    "unit_stages": [
      {"code": "planned", "name_en": "Planned", "name_te": "ప్రణాళికలో", "canonical": "proposed"},
      {"code": "works", "name_en": "Works in progress", "name_te": "పనులు జరుగుతున్నాయి", "canonical": "executing"},
      {"code": "grounded", "name_en": "Grounded", "name_te": "గ్రౌండ్ అయింది", "canonical": "grounded", "counts_as_achievement": true},
      {"code": "operating", "name_en": "Operating", "name_te": "నడుస్తోంది", "canonical": "operating", "counts_as_achievement": true},
      {"code": "on_hold", "name_en": "Not working / on hold", "name_te": "పనిచేయడం లేదు / నిలిపివేత", "canonical": "on_hold"},
      {"code": "cancelled", "name_en": "Cancelled", "name_te": "రద్దయింది", "canonical": "cancelled"}
    ],
    "milestones": [
      {"code": "dpr_approved", "name_en": "DPR approved", "name_te": "DPR ఆమోదం", "applies_to": "project", "stage": "dpr_approved", "sla_days": 7, "leg": "main"},
      {"code": "funds_released", "name_en": "Funds released", "name_te": "నిధుల విడుదల", "applies_to": "project", "stage": "funds_released", "sla_days": 30, "leg": "main"},
      {"code": "grounded", "name_en": "Grounded", "name_te": "గ్రౌండింగ్", "applies_to": "project", "stage": "installed", "sla_days": 90, "leg": "main"},
      {"code": "unit_grounded", "name_en": "Unit grounded", "name_te": "యూనిట్ గ్రౌండింగ్", "applies_to": "unit", "stage": "grounded", "sla_days": null}
    ],
    "documents": [
      {"code": "sanction_letter", "name_en": "Sanction letter", "name_te": "మంజూరు లేఖ", "gates_stage": "sanctioned"},
      {"code": "dpr", "name_en": "DPR / estimate", "name_te": "DPR / అంచనా", "gates_stage": "dpr_approved"},
      {"code": "mou", "name_en": "MoU", "name_te": "MoU", "gates_stage": "agreement"},
      {"code": "bills_photos", "name_en": "Bills, GST invoices and geo-tagged photos", "name_te": "బిల్లులు, GST ఇన్‌వాయిస్‌లు, జియో-ట్యాగ్ ఫోటోలు", "gates_stage": "works"},
      {"code": "handover_note", "name_en": "Grounding / handover note", "name_te": "గ్రౌండింగ్ / హ్యాండోవర్ నోట్", "gates_stage": "installed"},
      {"code": "uc", "name_en": "Utilisation certificate", "name_te": "వినియోగ ధృవీకరణ పత్రం", "gates_stage": "closed"}
    ],
    "project_fields": [
      {"key": "gramanidhi_proposal_id", "name_en": "Gramanidhi proposal ID (reference only)", "name_te": "గ్రామనిధి ప్రతిపాదన ID (సూచన మాత్రమే)", "kind": "text", "required": false},
      {"key": "capacity_mt_per_day", "name_en": "Capacity (MT per day)", "name_te": "సామర్థ్యం (రోజుకు మెట్రిక్ టన్నులు)", "kind": "number", "required": false}
    ],
    "unit": {
      "kinds": ["site", "facility", "asset", "group_unit"],
      "label": "required",
      "sector_required": false
    }
  }$template$::jsonb,
  'platform', 'template:generic.facility_project:v1'
)
on conflict (code, version) do nothing;
