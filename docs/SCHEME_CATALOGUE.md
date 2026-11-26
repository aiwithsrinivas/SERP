# SCHEME & INTERVENTION CATALOGUE

| | |
|---|---|
| **Purpose** | The full scope the platform must cover, organised as the seed for `proj.programmes` (ADR-17; formerly `prog.schemes`), `credit.fund_sources` and the module registry |
| **Source** | Categories and names as they appear on the SERP AP portal (screenshots captured 24-Nov-2026), plus DRDA scope items (FPO, IFC, CHC, social). Some SERP labels are truncated on screen; their full names are marked **TBC** and must be confirmed with SERP. |
| **Rule** | Everything here is **data** (registry rows), not code, unless the "Module" column says otherwise. |

Stage pipelines used below:
- **TA**: Identified → Achieved (strategic targets)
- **EP**: Identified → Credit sanctioned → Grounded (entrepreneurs)
- **CR**: MCP generated → Sanctioned → Grounded (credit), plus Target / Achieved / Recovery %
- **CNT**: count of units (FNHW, CBO indicators)

---

## 1. Community-based organisations (module `cbo`)

| Code | Indicator | Unit |
|---|---|---|
| `cbo.vo_count` | Village Organisations | count |
| `cbo.shg_count` | Self Help Groups | count |
| `cbo.member_count` | SHG members | count |
| `cbo.voa_count` | VOAs (VO assistants) | count |
| `cbo.crp_count` | CRPs | count |
| `cbo.enaari_count` | e-naaris | count |
| `cbo.shg_meetings_month` | SHG monthly meetings (current month) | count |
| `cbo.frs_registration_pct` | FRS registration % (expansion **TBC**) | % |
| `cbo.geofencing_pct` | Geo-fencing completed % | % |
| `cbo.ms_count` | Mandal Samakhyas | count |
| `cbo.zs_count` | Zilla Samakhyas | count |
| `cbo.clf_count` | Cluster Level Federations | count |

## 2. Women entrepreneurs (module `entrepreneurs`, pipeline EP)

Dimensions: farm / non-farm · new / existing · sector (below) · mandal.

| Code | Indicator |
|---|---|
| `ent.identified` | Entrepreneurs identified (CC identified and MCP generated) |
| `ent.credit_sanctioned` | Credit sanctioned (loan sanctioned and disbursed) |
| `ent.grounded` | Grounded (asset grounded and asset details uploaded) |
| `ent.farm_identified` / `ent.farm_grounded` | Farm split |
| `ent.nonfarm_identified` / `ent.nonfarm_grounded` | Non-farm split |
| `ent.new` / `ent.existing` | New vs existing entrepreneurs |

Definitions are as shown on the SERP dashboard footnotes. Confirm them in the indicator registry.

## 3. Livelihood sectors (module `livelihoods`)

| Group | Sector code | Sector |
|---|---|---|
| Farm | `agriculture` | Agriculture |
| Farm | `horticulture` | Horticulture |
| Farm | `livestock` | Livestock |
| Farm | `fisheries` | Fisheries |
| Farm | `sericulture` | Sericulture |
| Farm | `apiculture` | Apiculture |
| Non-farm | `manufacturing` | Manufacturing |
| Non-farm | `services` | Services |
| Non-farm | `trading` | Trading |

Each sector tracks **Identified** and **Grounded** members.

## 4. Farm strategic targets (module `strategic-targets`, pipeline TA): 34 schemes

| # | Code | Name (as displayed) | Full name |
|---|---|---|---|
| 1 | `farm.crps_as_eps` | CRPs as EPs | TBC (CRPs as Extension Professionals?) |
| 2 | `farm.crps_as_eps_farm` | CRPs as EPs – Farm … | TBC |
| 3 | `farm.mksp_ifcs` | MKSP / IFCs | Mahila Kisan Sashaktikaran Pariyojana / Integrated Farming Clusters |
| 4 | `farm.mini_rice_mills` | Mini Rice Mills | |
| 5 | `farm.mini_dairy_units` | Mini Dairy Units | |
| 6 | `farm.sheep_goat_units` | Sheep and Goat Un… | Sheep and Goat Units |
| 7 | `farm.ramlamb_units` | Ramlamb Units | |
| 8 | `farm.processing_units` | Processing units | |
| 9 | `farm.agri_model` | Agri Model | |
| 10 | `farm.raithu_angadi` | Raithu Angadi | |
| 11 | `farm.brc_input_shops` | BRCs / input shops | Bio-Resource Centres / input shops |
| 12 | `farm.fishery_cas` | Fishery CAS | TBC |
| 13 | `farm.other_fishery` | Other Fishery thro… | TBC |
| 14 | `farm.millet_carts` | Millet Carts | |
| 15 | `farm.moringa_processing_1` | Moringa processin… (1) | TBC, two variants appear |
| 16 | `farm.new_moringa_processing_1` | New Moringa proc… (1) | TBC, two variants appear |
| 17 | `farm.bamboo_processing` | Bamboo Processin… | Bamboo Processing |
| 18 | `farm.bamboo_intervention_1` | Bamboo Interventi… (1) | TBC, two variants appear |
| 19 | `farm.vegetable_nurseries` | Vegetable nurseries | |
| 20 | `farm.shadenets` | Shadenets | |
| 21 | `farm.a3_vanam` | A3 Vanam | |
| 22 | `farm.backyard_poultry` | BackYard poultry | |
| 23 | `farm.bamboo_intervention_2` | Bamboo Interventi… (2) | TBC |
| 24 | `farm.dairy_units` | Dairy units | |
| 25 | `farm.exotic_vegetables` | Exotic Vegetables | |
| 26 | `farm.fishery_seaweed` | Fishery Seaweed | |
| 27 | `farm.fodder_plots` | Fodder Plots | |
| 28 | `farm.mksp_ifcs_hh` | MKSP / IFC S HH cnt | MKSP/IFC household count |
| 29 | `farm.moringa_processing_2` | Moringa processin… (2) | TBC |
| 30 | `farm.mother_poultry_1` | Mother Poultry Un… (1) | TBC, two variants appear |
| 31 | `farm.mother_poultry_2` | Mother Poultry Un… (2) | TBC |
| 32 | `farm.natural_farming` | Natural Farming | |
| 33 | `farm.new_moringa_processing_2` | New Moringa proc… (2) | TBC |
| 34 | `farm.pashu_aushadi_kendra` | Pashu aushadi ken… | Pashu Aushadhi Kendras |

## 5. Non-farm strategic targets (pipeline TA): 17 schemes

| # | Code | Name | Notes |
|---|---|---|---|
| 1 | `nonfarm.agey` | AGEY | Aajeevika Grameen Express Yojana |
| 2 | `nonfarm.artisan_cluster` | Artisan Cluster | |
| 3 | `nonfarm.chai_rasta` | Chai Rasta | |
| 4 | `nonfarm.circular_economy` | Circular Economy | |
| 5 | `nonfarm.ezimart` | Ezimart | |
| 6 | `nonfarm.gatos_cafe` | Gatos Cafe | |
| 7 | `nonfarm.med` | MED | Micro Enterprise Development (TBC) |
| 8 | `nonfarm.native_araku_coffee` | Native Araku Coffee | |
| 9 | `nonfarm.osf` | OSF | One Stop Facility (TBC) |
| 10 | `nonfarm.pmegp` | PMEGP | PM Employment Generation Programme |
| 11 | `nonfarm.pmfme_hoe` | PMFME HOE | PM Formalisation of Micro Food Enterprises (HOE TBC) |
| 12 | `nonfarm.pmfme_seed_capital` | PMFME Seed Capital | |
| 13 | `nonfarm.recycle_seed_capital` | Recycle Seed Capital | |
| 14 | `nonfarm.sectoral_cluster` | Sectoral Cluster | |
| 15 | `nonfarm.svep` | SVEP | Start-up Village Entrepreneurship Programme |
| 16 | `nonfarm.thick_shake_factory` | Thick Shake factory | |
| 17 | `nonfarm.trupthi_canteen` | Trupthi Canteen | |

## 6. Credit & finance (module `credit`, pipeline CR): 13 fund sources

| Code | Fund source | Tracked |
|---|---|---|
| `bank_linkage` | SHG Bank Linkage | MCP generated / sanctioned / grounded amount, target / achieved, recovery %, interest subvention |
| `stree_nidhi` | Stree Nidhi | as above |
| `unnathi` | Unnathi (SC/ST sub-plan, interest-free) | as above |
| `cif` | Community Investment Fund | as above |
| `cef` | CEF (expansion TBC) | as above |
| `internal_lending` | Internal lending | MCP generated |
| `shg_internal_lending` | SHG internal lending | MCP generated |
| `pmegp` | PMEGP | MCP generated |
| `pmfme` | PMFME | MCP generated, target / achieved / recovery |
| `mudra` | Mudra | MCP generated |
| `lakhpati_didi` | Lakhpati Didi | MCP generated |
| `svep` | SVEP | MCP generated |
| `osf` | OSF | MCP generated |

Credit views: Fund allocated · MCP generated · Sanctioned (amount + members) · Sector distribution of MCPs · Month-wise source of funds (grounded) · ACLP analysis (expansion TBC).

## 7. FNHW: Food, Nutrition, Health & WASH (module `fnhw`, CNT)

| Code | Intervention |
|---|---|
| `fnhw.food_basket` | Food Baskets |
| `fnhw.nutri_enterprise` | Nutri Enterprises |
| `fnhw.cold_pressed_oil` | Cold Pressed Oil units |
| `fnhw.kitchen_garden` | Kitchen Gardens |
| `fnhw.bio_resource_centre` | Bio Resource Centres |
| `fnhw.circular_economy_unit` | Circular Economy Units |
| `fnhw.total_registered` | Total registered (sum) |

## 8. DRDA scope items beyond the SERP dashboards

| Area | Module | Kind | Notes |
|---|---|---|---|
| FPOs | `fpo` | **Module** (own entities) | Registration, shareholders, board, commodities, business plan, turnover, funds |
| Farmer Producer Groups (FPGs) | `fpo` | entity | Seen in the Manyam prototype (FPGs, new FPGs) |
| IFCs (Integrated Farming Clusters) | `ifc` | **Module** | Cluster plans, anchor persons, households covered |
| CHCs (Custom Hiring Centres) | `chc` | **Module** | Equipment, hire records, revenue, utilisation |
| Value chains (e.g. cashew processing) | `livelihoods` | Scheme + custom form | Procured → processed → sold → net profit (from the prototype dashboard) |
| One Family One Entrepreneur | `entrepreneurs` | Scheme | State mission. Targets per district. |
| Community tourism | `livelihoods` | Scheme | |
| Bamboo Mission | `strategic-targets` | Scheme | |
| Seed capital & recovery | `credit` | Fund source | |
| Social protection / non-livelihood (pensions visibility, PwD, elderly, gender, health & education linkages) | `social` | Catalogue first | Depth agreed in discovery. NTR Bharosa pensions are owned by another system: visibility only, no duplication. |
| Grievances ("Share your concern") | link-out | **Not built** | Link to PGRS / 1902 IVRS. Do not duplicate the grievance system. |
| Products (Manyam Mart-style showcase) | `products` | Module | Catalogue + enquiry only. **No cart or payments** in pilot scope. |
