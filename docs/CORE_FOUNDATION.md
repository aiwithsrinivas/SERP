# CORE FOUNDATION: the project lifecycle spine

| | |
|---|---|
| **Status** | Phase 0, **binding foundation: accepted** (proposed 24-Nov-2026, accepted by the owner 25-Nov-2026 as [ADR-17](adr/ADR-17-project-lifecycle-spine.md)). Everything else (funds, visits, CRPs, VOs, FPOs, IFCs, partners, dashboards) hangs off this spine. |
| **Why now** | After state approval, data arrives from 28 districts at once. The **keys, hierarchy, status model and event log** must be right before the first record, because they can't be changed cheaply later. Fields, forms, stages and templates can change any time (they are configuration). |
| **Model** | **Shipment tracking.** A project is an *order*, its units are *packages*, every update is a *tracking event*, partners are *carriers*, milestones have *planned vs actual dates*, and the PD and SERP watch a *tracking page*. |

---

## 1. The flow (what users do)

```mermaid
flowchart LR
  A[SERP letter / new idea] --> B["① Create project<br/>name · source letter · Livelihood / Non-livelihood · sub-category · programme / fund line"]
  B --> C["② Assign owner<br/>DPM for that category (auto-suggested)<br/>APMs for the selected mandals"]
  C --> D["③ Where & who<br/>mandals / clusters / villages (LGD)<br/>FPO · VO · MS · ZS · IFC"]
  D --> E["④ Partner (optional)<br/>MoU partner · vendor · govt agency · none"]
  E --> F["⑤ Units<br/>1 or many: sites, kendras, tractors, beneficiaries"]
  F --> G["⑥ Milestones<br/>from the template: planned dates up to grounding"]
  G --> H(("Project live"))
  H --> I["Updates by APM / DPM / partner / CRP<br/>= tracking events with evidence"]
  I --> J["PD reviews<br/>accept / return"]
  J --> K["Tracking page: PD and SERP (central)<br/>status · ETA · delays · history"]
  I -. funds · visits · tasks · documents .-> K
```

The same six steps work whether **SERP created the programme centrally** (districts instantiate it with targets) or **the district starts something on its own**.

## 2. The hierarchy (five levels, fixed)

```mermaid
erDiagram
  PROGRAMME ||--o{ PROJECT : "instantiated as"
  PROJECT ||--o{ UNIT : "delivers"
  PROJECT ||--o{ EVENT : "tracked by"
  UNIT ||--o{ EVENT : "tracked by"
  PROJECT ||--o{ MILESTONE : "planned as"
  UNIT ||--o{ MILESTONE : "planned as"
  PROJECT ||--o{ ASSIGNMENT : "owned / updated by"
  UNIT ||--o{ ASSIGNMENT : "owned / updated by"
  PROJECT ||--o{ LINK : "relates to"
  UNIT ||--o{ LINK : "relates to"
  PROJECT_TYPE ||--o{ PROJECT : "templated by"
  CATEGORY ||--o{ PROJECT_TYPE : "classifies"
```

| Level | What it is | Examples | Created by |
|---|---|---|---|
| **Category** | Fixed two-level taxonomy (configurable labels) | Livelihood → Farm / Livestock / Fisheries / Non-farm / Marketing & value chains · Non-livelihood → Institution building / Financial inclusion / FNHW / Social security / Skills / Infrastructure | State (seeded) |
| **Programme** | A scheme, mission or fund line, usually state-level | Innovation Fund C1.2 · PAVK rollout · Bamboo nurseries (VB-G RAM(G)) · FPO Management Support Fund · CHC Phase-II · IFC Oct–Dec plan | SERP (or district for local programmes) |
| **Project** | One district's execution of something with an owner and a goal | "Komarada Vegetable Aggregation Centre" · "PAVKs, Vizianagaram (5)" · "Bamboo nurseries, Manyam (7 sites)" | District |
| **Unit** | **The thing that gets grounded and counted**: a site, facility, asset or beneficiary household | Each of the 5 PAVKs · each of the 7 nursery sites · each tractor · each CAS-Murrel pond · each FPO receiving ₹2 L | District / partner / import |
| **Event** | One immutable tracking scan: status change, update, visit, fund movement, document, issue | "Shed completed, 3 photos, GPS, by Uday Aqua, accepted by PD" | Anyone permitted. Partners and field staff submit for review. |

**Rule:** a project with a single facility still has **one unit**. Counting, grounding and SERP's numbers ("63 PAVKs", "121 CAS units", "139 tractors") always come from **units**, never from free-typed totals. This removes the arithmetic errors found in SERP's annexures (CIRCULAR_ANALYSIS §2).

**Unification note:** the earlier "Generic Intervention Model" (`prog.schemes`, `prog.participations`, DATABASE_DESIGN §5) and "District Projects" (DISTRICT_PROJECTS_AND_SERVICES §2.2) are **the same spine**: scheme = Programme, participation = Unit, project groups units. There is one implementation, not two.

## 3. Status model: district freedom, state comparability

Each project type has **its own stage names** (district- or state-defined). **Every stage maps to one canonical status**, so SERP can compare across 28 districts however stages are named. This is the same way couriers map their own scans to "In transit / Out for delivery / Delivered".

| Canonical status | Meaning | Typical district stages mapped to it |
|---|---|---|
| `proposed` | Idea or proposal, not sanctioned | Proposal drafted · feasibility study |
| `sanctioned` | Approved on paper (letter / portal) | Sanctioned · Gramanidhi approved |
| `preparing` | Identifying beneficiary/FPO, due diligence, DPR, estimates, inspections | FPO identified · Due diligence · DPR · Joint inspection |
| `funded` | Money released to the implementing body | Released to ZS · Working capital released · Tranche 1 |
| `executing` | Procurement, civil works, installation, training | Procurement · Shed · Installation · Seed stocking |
| **`grounded`** | **Asset or activity in place and handed over: SERP's key milestone** | Grounded · Installed · Opened · Delivered |
| `operating` | Running and producing outcomes | Functioning · Business started · First hire |
| `closed` | Completed, UC submitted, nothing pending | Closed · UC submitted |
| `on_hold` / `cancelled` | Paused or dropped, with a mandatory reason | Beneficiary not interested · water issue · fund lapse |

Plus an **exception flag** (not a status) that can sit on any status: *delayed*, *issue reported*, *awaiting review*, *stale (no update in N days)*.

## 4. The event log (the "tracking history")

Append-only. Current status is **derived** from the latest *accepted* event, and history is never overwritten.

| Field | Purpose |
|---|---|
| `id` (UUIDv7), `project_id`, `unit_id` (nullable) | What it is about |
| `event_type` | `created` · `status_change` · `progress_update` · `visit` · `fund_event` · `document` · `issue` · `assignment_change` · `comment` · `system` |
| `from_status`, `to_status` (stage + canonical) | For status changes |
| `occurred_at` vs `recorded_at` | When it happened vs when it was entered (offline field app) |
| `actor_type` / `actor_id` | User, partner user, system, import |
| `source` | portal · field app · partner portal · import batch · API · AI agent |
| `geo_unit_id`, `gps` (optional) | Where |
| `quantities` (jsonb, validated by type) | e.g. `{acres: 0.5, farmers: 28, amount_inr: 160000}` |
| `evidence_ids[]` | Photos and documents (private storage) |
| `review_state` | `auto_accepted` (trusted roles) · `pending` (partner / CRP) · `accepted` · `returned` |
| `client_uuid` | Offline idempotency: no duplicate events from retries |
| `visibility` | internal · partner-visible · public-eligible |

**Who may write what** is decided by permission + assignment (§6). Partner and CRP events start as `pending` and only change status once a DPM/PD accepts them (DISTRICT_PROJECTS_AND_SERVICES §2.11).

## 5. Milestones, ETA and delays

- The project type defines **milestones with SLA offsets** (e.g. *DPR = sanction + 7 days*, *Funds released = + 30*, *Grounded = + 90*). Creating a project generates **planned dates**. A milestone's actual date is the date of the accepted event that reached it.
- **ETA to grounding** is recalculated on every event (planned offsets applied from the latest actual).
- **Delay** = actual or forecast later than planned. A **delay reason** (from a taxonomy) is required when a milestone slips. Reminders and escalations come from the same dates (DISTRICT_PROJECTS_AND_SERVICES §2.5).
- Circular deadlines ("within a week") become milestones on the projects they create.

## 6. Assignments: who owns, updates, reviews, watches (RACI)

One assignment table for every party and every level. No special-case "owner" columns scattered around.

| Role on project / unit | Who | Can |
|---|---|---|
| **Owner** (accountable) | DPM for the category (auto-suggested from the category → DPM portfolio map, editable) | Edit, assign, accept updates, move stages |
| **Updater** (responsible) | APMs of the selected mandals · partner organisation · CRPs / IFC Anchor for specific units | Submit updates, visits, evidence |
| **Reviewer** | PD (and DPM) | Accept / return, approve milestones |
| **Watcher** | SERP state users, Collector (optional), other DPMs | View tracking page, get digests |

Assignments are **time-bound** (`valid_from/to`) and audited. A transfer of an APM hands over cleanly. **The category → DPM portfolio map** is configuration per district (e.g. Livelihood/Farm → DPM Farm Livelihoods; Non-livelihood/FNHW → DPM FNHW).

## 7. Links: everything a project touches, typed

`links(subject: project|unit, object_type, object_id, role, valid_from, valid_to)`

| Object type | Roles | Example |
|---|---|---|
| Geography (LGD unit / cluster) | location · coverage | Unit at Komarada (LGD 4807), village Gottivalasa |
| Institution (FPO / VO / MS / ZS / SHG) | beneficiary · implementing body · fund recipient | Fund recipient = Zilla Samakhya. Beneficiary = Seethampeta FPO. |
| IFC cluster | belongs to | IFC Kurupam |
| Partner | implementing · technical support · supplier · convergence | Kalgudi · Forest Department · Uday Aqua |
| Source document | sanctioned by · instructed by | SERP Lr. 680/2025 dt 14-11-2026 |
| External system reference | Gramanidhi proposal · VB-G RAM(G) estimate · NTR Bharosa | Reference + status only (no duplication) |
| Fund line | funded by | C1.2 · B2.4.1 · E.2.3 |
| Scheme indicator | counts towards | "Mini Dairy Units" (SERP strategic target) |
| SHG group | beneficiary · producer · enterprise · trainee group | Gowri SHG (members covered: 10) |
| IFC cluster / LSC | located in · covers · action-plan activity · delivery point | IFC Seethampeta · LSC Seethampeta |

## 8. Modules that attach to the spine (build order after the foundation)

| Attachment | Attaches at | Notes |
|---|---|---|
| **Funds** | Project and unit | Budget lines → allocations → releases → transfers → expenditure → UC, as `fund_event`s plus a ledger view |
| **Visits** | Unit / institution / project | Planned vs done, checklist form, GPS, photos. A visit produces events. |
| **Tasks & reminders** | Any milestone / event | Generated from milestones and circulars |
| **Cadres** (CRP, IFC Anchor, VOA, CC) | Assignments on units and geography | Time-bound, so performance can be measured per cadre |
| **Institutions** (FPO / VO / MS / ZS / SHG) | Links | Due diligence reads registry documents |
| **Documents** | Events | Versioned, private by default |
| **Indicators & dashboards** | Units + canonical statuses | SERP numbers computed from units |
| **Public showcase** | Units with `public-eligible` events | Success stories, CHC booking, produce |

## 9. Keys, identifiers and integrity (lock now)

| Decision | Choice |
|---|---|
| Primary keys | UUIDv7 (time-ordered, globally unique, safe for offline creation) |
| Human codes | `PRJ-{DIST}-{YYYY}-{NNNN}` and `UNT-{DIST}-{YYYY}-{NNNNNN}`, generated per district sequence and never reused |
| District | `district_id` on **every** row. Cross-district links are rejected by the database. |
| Geography | LGD codes as the official key. SERP clusters and habitations as children. Records store `geo_unit_id` + `geo_path`. |
| Templates | Project types are **versioned**. A project pins its template version, and changing the template never rewrites old projects. |
| Money | `numeric(14,2)` in rupees. Lakh/crore only for display. |
| Time | `timestamptz` (UTC stored, IST shown). Financial year derived (Apr–Mar). |
| Deletes | Soft delete + audit. Events are never deleted, only *voided* by a later event. |
| External IDs | `external_refs(system, ref, status, synced_at)` for Gramanidhi, VB-G RAM(G), SERP MIS etc. |

## 10. Scale (sized for statewide rollout)

| Assumption (28 districts) | Order of magnitude |
|---|---|
| Projects per district per year | 200–1,000 → ~25,000 / year |
| Units | ~1–3 lakh / year (PAVKs, nurseries, dairy units, CAS ponds, beneficiaries) |
| Events | ~5–20 lakh / year (updates, visits, fund events, photos) |
| Evidence files | ~10–30 lakh / year (compressed photos ≈ 300 KB) |

Design response: events and audit partitioned by month · indexes on `(district_id, project_id, occurred_at)` · **read models** (materialised "current status per project/unit", refreshed on event) so dashboards never scan the log · object storage for evidence with lifecycle rules · idempotent offline sync · cursor pagination everywhere.

## 11. Screens that express the foundation

1. **New project wizard**: Basics → Owner → Where & who → Partner → Units → Milestones → Review & create.
2. **Project tracking page**: status header ("Executing · ETA to grounding 22-Feb-2027 · 6 days late"), a **horizontal milestone tracker** (planned vs actual), a **vertical event timeline** (who, when, where, evidence, review state), units table (each unit with its own mini-tracker), and an updates-to-review panel.
3. **District board**: projects by canonical status (kanban), filters by category / owner / partner / mandal, "stale" and "delayed" chips.
4. **SERP central view**: the same canonical statuses across all districts; drill into any project's tracking page; counts by programme come from units.

## 12. Governance: one state master, controlled only by the Super Admin

Nothing about classification or routing is hard-coded. It is **state-level master data**, changed only by the Platform Super Admin (or delegated State Admin), versioned and audited. Districts **use** it and can **request** changes. They can't create their own variants. That keeps every figure comparable statewide.

| Master | What the Super Admin controls | How change is handled |
|---|---|---|
| **Category tree** (any depth: e.g. Livelihood › Non-farm › Processing) | Add, rename, merge, retire, **move** (reclassify) nodes | Each node has a **permanent ID**. Projects reference the ID, so labels can change without touching data. |
| **Reclassification** | "Hill broom: Non-livelihood → Livelihood › Non-farm", with an **effective date** and reason | Stored as a mapping version. Reports can show **current classification** (default) or **as-of classification** (for audits). History is never rewritten. All districts move together. |
| **Category → role portfolio map** | Which designation owns each node (e.g. Livelihood › Farm → "DPM Farm Livelihoods"; Non-farm → "DPM Non-farm") | Districts map their **actual people** to the designations through assignments (if delegated). The routing logic itself stays state-level. |
| **Project-type templates** | Legs, milestones, SLAs, canonical-status mapping, required documents, fields | Versioned. Projects pin a version. New versions apply to new projects (or migrate with approval). |
| **Canonical statuses, fund lines, partner registry, unit types, delay reasons** | Full CRUD | Same versioning and audit |
| **District requests** | "Add sub-category Hill broom", "our DPM title differs" | Request → Super Admin review → applied statewide or rejected, with a notification to the district |

## 13. Multi-leg projects: one project, several domains, clean handovers

**Problem (example: hill broom processing unit):** raw-material procurement from hill farmers is **Farm** work (DPM/APM Farm). Processing and marketing are **Non-farm** work (DPM/APM Non-farm). Today one of them "owns" it and the other is invisible, or both report the same numbers.

**Solution: legs, like a multi-carrier shipment.**

```mermaid
flowchart LR
  subgraph L1["Leg 1 · Raw material (Livelihood › Farm)"]
    A1[Suppliers identified] --> A2[Procurement started] --> A3[Raw material ready]
  end
  subgraph L2["Leg 2 · Processing (Livelihood › Non-farm)"]
    B1[Unit grounded] --> B2[First batch processed]
  end
  subgraph L3["Leg 3 · Marketing (Livelihood › Non-farm / Marketing)"]
    C1[Buyer linkage] --> C2[First sale] --> C3[Operating]
  end
  A3 -- "HANDOVER<br/>Farm APM → Non-farm APM<br/>(accepted by receiver)" --> B1
  B2 -- "HANDOVER" --> C1
```

| Element | Design |
|---|---|
| **Leg** (workstream) | A segment of a project with its **own category node, owner (DPM), updaters (APMs of that domain), milestones and partner** (optional). Legs can run in sequence or overlap. |
| **Lead** | One leg is the **lead**, and its owner is accountable for the whole project (Super Admin sets the default rule per template, e.g. "processing leg leads value-chain projects"). The PD reviews all legs. |
| **Handover milestone** | Closes one leg and opens the next. Submitted by the sending owner and **accepted by the receiving owner** (two-party scan, like a carrier handover). A rejected handover becomes an issue with a reason. |
| **Visibility** | Each DPM/APM sees the project in their own queue, **filtered to their leg**, plus the whole tracking page read-only. PD and SERP see all legs. |
| **Counting (no double counting)** | The **project and its units count once**, under the **lead leg's category** (its primary classification). **Leg-level measures** count under their own leg's category: farmers supplying raw material and quantities procured under Farm, units processed and sales under Non-farm. |
| **Templates** | "Value chain (procure → process → market)" is a state template with three default legs. Single-domain projects are simply projects with one leg. **Every project has at least one leg**, so the structure is uniform. |

**It is a general pattern, not a special case.** The SERP documents reviewed so far already contain many cross-domain projects. Each is just a different **leg template** (Super Admin–defined, versioned):

| Project (seen in SERP documents) | Leg 1 | Leg 2 | Leg 3 / more | Likely lead |
|---|---|---|---|---|
| Hill broom processing unit | Raw material from hill farmers (Farm / NTFP) | Processing (Non-farm) | Marketing (Marketing) | Processing |
| Pineapple processing & marketing (Seethampeta) | Fruit sourcing (Farm / Horticulture) | Pulp & juice unit (Non-farm, FSSAI) | Buyers & brands (Marketing) | Processing |
| Maize procurement & processing (Pachipenta) | Procurement from farmers (Farm) | Feed processing (Non-farm) | Feed-mill sales (Marketing) | Processing |
| Vegetable aggregation centre (Komarada) | Production plan with farmers (Farm) | Aggregation & grading (Marketing) | — | Aggregation |
| Raithu Angadi | Produce supply from FPGs (Farm) | Retail outlet (Marketing / Non-farm) | — | Retail |
| PAVK veterinary medicine kendra | Livestock outreach (Livestock) | Shop operations, drug licence (Non-farm enterprise) | — | Shop |
| CAS-Murrel units (vendor) | Pond & culture (Fisheries) | Bank loan linkage (Non-livelihood › Financial inclusion) | Harvest sale (Marketing) | Fisheries |
| Mother poultry units | Rearing (Livestock) | Bird sales (Marketing) | — | Livestock |
| Nutri enterprises / food baskets | Nutrition outreach (Non-livelihood › FNHW) | Enterprise (Non-farm) | — | FNHW |
| RSETI training → enterprise | Training & mobilisation (Non-livelihood › Skills) | Enterprise set-up (Non-farm) | Credit (Financial inclusion) | Skills |
| CHC (tractors & implements) | Farm services (Farm) | Books of accounts & business (FPO management) | — | Farm |
| Bamboo nurseries (convergence) | Nursery (Farm) | Forest Dept / VB-G RAM(G) estimates (convergence partner) | Sapling distribution | Farm |

**Rules that make it generic:**
- A project can have **any number of legs**, in **any category node** (Livelihood or Non-livelihood), sequential or overlapping.
- A **leg template** is configuration (Super Admin). A district picks a template and may add a leg only from approved category nodes.
- Each leg can have **its own partner** (e.g. a vendor for the fisheries leg, a bank for the credit leg).
- **Handovers** are optional milestones between any two legs.
- **Reclassifying** a category node (§12) automatically re-attributes legs that use it, consistently for every district.

**Data:** `proj.legs(project_id, seq, name, category_node_id, is_lead, status)` · milestones and assignments carry `leg_id` · events carry `leg_id` · `handover` is an event type with `from_leg`, `to_leg`, `accepted_by`.

## 14. Funds, visits and CRP mapping on the spine

All three are **attachments**, not new structures: money movements are `fund_event`s, visits are `visit` events with a checklist, and CRPs are **assignments** on units/legs. That's why they can be added now without changing §2–§13.

### 14.1 Funds

| Element | Design |
|---|---|
| **Funding sources (co-funding)** | A project can have several sources, each with an amount: e.g. a PAVK has SERP C1.2 working capital ₹5,00,000 + APSGDCFL grant ₹1,50,000 + FPO/MS share ₹1,62,500. Each source links to a fund line (C1.2, B2.4.1…). |
| **Budget heads with ceilings** | From the project-type template (e.g. civil works / shed, machinery, working capital, training). Expenditure is always booked to a head and **can't exceed the ceiling** (the FPO Management Support Fund circular requires this). |
| **Tranches tied to milestones** | e.g. Tranche 1 (40%) unlocks when "FPO identified" is accepted, Tranche 2 (40%) at "works 50%", Tranche 3 (20%) at "Grounded". **A transfer above the unlocked amount is blocked** with the reason shown. |
| **Fund events** | `release` (source → implementing body, with UTR) · `transfer` (implementing body → FPO/beneficiary, per tranche) · `expenditure` (head, bill no., GST invoice, vendor, photo) · `refund` · `uc_submitted` · `uc_accepted`. Each one is an event on the timeline, with a review state like any other. |
| **Derived figures** | Sanctioned, released, transferred, spent, balance, % utilised, **idle days** (released and not moved), UC due. Never typed. |
| **Rules and alerts** | Idle funds > N days · spend above head ceiling · transfer before milestone · UC due when spend ≥ 80% · mismatch with Gramanidhi/source references |
| **Not an accounting system** | Payments still happen through banks, PFMS and CBO accounts. We record references and evidence (DISTRICT_PROJECTS_AND_SERVICES §2.4). |

### 14.2 Visits

| Element | Design |
|---|---|
| **Plan** | Visits are scheduled on a project, leg or unit: type (monitoring · verification · joint inspection · handholding/training · fund verification), visitor (PD, DPM, APM, CRP, partner, DFO…), date. Recurring visits come from the template (e.g. APM monthly until grounded). |
| **Record (field app, offline)** | Check-in with GPS and time, compared with the unit's location (**geofence**: "within 120 m" or "outside, reason required") · the **checklist for that project type and milestone** · photos · findings · issues · next actions. |
| **Effects** | A visit can **propose a milestone** (goes to review like any update), **raise an issue**, or **create follow-up tasks**. A fund-verification visit can verify expenditure entries. |
| **Measures** | Visits planned vs done, overdue visits, coverage per unit, time since last visit, findings by type: per visitor, mandal and project |

### 14.3 CRP mapping

| Element | Design |
|---|---|
| **Cadre registry** | CRPs (Farm, IFC, Livestock, Bookkeeper…), VOAs and CCs, with mandal/cluster/village and active status, from the Institution Registry (CRPs are SHG members). |
| **Assignment** | A CRP is assigned to a **project, leg or specific units/villages/households**, with a **role** (mobiliser · data collector · bookkeeper · verifier · handholding) and dates. Assignment is **restricted to CRPs from the project's own mandals** (same district). It's time-bound and audited. |
| **Workload** | A warning when a CRP has more than N active assignments. Suggestions favour CRPs from the same village or cluster. |
| **What CRPs do** | In the field app they see only their assignments. They submit updates and visits, which become **pending events** the APM/DPM accepts. They can never move milestones directly. |
| **Measures** | Updates submitted and accepted, visits done, households covered. The base for honorarium where a scheme pays per activity (configuration). |

### 14.4 Coverage & institution mapping (VOs, FPOs, MS, ZS, mandals, clusters, villages)

Implemented through the **typed link table** (§7). One project can link to many places and institutions, each with a **role** and an optional **scope** (whole project · a leg · specific units).

| Link type | Roles | Rules |
|---|---|---|
| Mandal (LGD) | Location · Coverage area | From the district's LGD list only |
| Cluster (SERP / IFC) | Location · Coverage area | Must sit inside a linked mandal |
| Village (LGD) / habitation | Location · Coverage area | Picker offers only villages of linked mandals |
| FPO | Beneficiary · Implementing body · Fund recipient · Supplier · Buyer | From the Institution Registry, **same district only** |
| VO | Beneficiary · Mobilising institution · Fund recipient | Same district. A VO outside the linked mandals is flagged "outside coverage" for the owner to confirm or fix. |
| Mandal Samakhya | Implementing body · Fund recipient · Promoter | Same district |
| Zilla Samakhya | Fund recipient · Implementing body | Same district |
| SHG group | Beneficiary · producer · enterprise · trainee group | Group level only, with members covered as a number (§14.5) |
| IFC cluster · LSC | Located in · covers · action-plan activity · delivery point | See §14.6 |

**What it gives:**
- **Coverage figures derived from links:** mandals, villages, VOs, FPOs, SHGs in the linked VOs, FPO shareholders. They're never typed.
- **Reverse views:** each FPO/VO/MS/ZS record shows "Projects linked to this institution" with role and status, and the geography screen shows projects per mandal. A PD can answer "what is running in Kurupam?" or "what is this FPO involved in?" in one click.
- **Due diligence** reads the *beneficiary / implementing* institution link. **Fund transfers** go to the *fund recipient* link.
- Linking and unlinking are **events** on the tracking history (audited, dated). Unlinking keeps history.

### 14.5 Beneficiaries at group level: main FPO and SHG groups (no individual members)

**Decision (owner, 24-Nov-2026): projects are not mapped to individual members.** Beneficiaries are recorded only as **institutions**: the **main FPO** and/or **SHG groups**. This keeps the platform light, avoids personal-data handling for every project, and matches how districts actually work.

| Element | Design |
|---|---|
| **Main FPO** | The FPO linked as *Beneficiary* or *Implementing body* (§14.4). Due diligence and fund transfers use it. |
| **SHG groups** | SHGs linked to the project, a leg or a unit, with a role: *beneficiary group · producer/supplier group · enterprise group · trainee group*. Same district only. Flagged when the SHG's mandal isn't in the project's coverage. |
| **Members covered** | A **number** per SHG group (defaults to the SHG's member count from the registry, editable down). No names, phones or categories are stored at project level. |
| **Counting** | Groups and members covered are **summed from SHG links** (and FPO shareholders from the FPO link), so they're never typed separately. An SHG linked twice to the same project counts once. |
| **Convergence** | At group level: "this SHG is also in project X" (shown on the project and on the SHG's own page) |
| **Member detail** | Stays in the Institution Registry (SHG membership), outside project mapping. |
| **Exception: individual enterprises** | When an **SHG member runs her own enterprise** (the women-entrepreneur pipeline: identified → credit sanctioned → grounded, CC/MCP, livelihood sectors), **the unit *is* her enterprise and she is its owner**. Unit kind `individual_enterprise` links exactly **one owner member** (from SHG membership, with her SHG and VO), plus consent, credit linkage and asset details. This is the **only** place a member is named on a project. Names and phones stay masked in lists, and counts of women entrepreneurs come from these units. Group and facility projects (`group_unit`) never list members. |

### 14.6 IFC clusters and Livelihood Service Centres (LSCs)

| Element | Design |
|---|---|
| **IFC cluster registry** | Cluster code, phase (I/II), mandal(s) and villages (LGD), Anchor Person, IFC CRPs, linked FPO, target households (250–300) |
| **LSC registry** | One LSC per IFC cluster: status (*not started · premises identified · operational*), services offered (inputs, CHC booking, advisory, aggregation, market linkage), location |
| **Project ↔ IFC link** | Roles: *located in cluster · covers cluster · contributes to the IFC action plan*. For the last role, the project names **which action-plan activity** it delivers (e.g. "Rythu Angadi", "Primary processing units"), so its grounding counts automatically in the cluster's **quarterly compliance report** (CIRCULAR_ANALYSIS §5.2). |
| **Project ↔ LSC link** | Roles: *service delivery point · input supply point · aggregation point · implemented through LSC*. The picker lists LSCs of the project's linked IFC clusters first. |
| **Rules** | Same district only. A cluster outside the project's mandals is flagged. An LSC must belong to a linked IFC cluster or be flagged. |
| **Reverse views** | The IFC screen shows projects per cluster. Each LSC shows the projects delivered through it. |

### 14.7 Tasks

| Element | Design |
|---|---|
| **Where tasks come from** | Generated from **milestones** (template: "upload DPR", "PD approval"), **circulars** (CIRCULAR_ANALYSIS action items), **visits** (follow-ups), **due-diligence gaps**, **fund rules** (UC due) and **document gaps**, plus manual tasks |
| **Fields** | Title · linked to project / leg / unit / milestone · **owner chosen from the project's assignments** (DPM, APMs, partner, CRPs, PD) · due date · priority · status (*open · in progress · blocked (reason) · done*) · checklist · comments · attachments |
| **Reminders & escalation** | From the task type: e.g. 2 days and 1 day before, then on overdue → supervisor (APM → DPM → PD). Partners and CRPs are reminded the same way. Rules in §14.7.1. |
| **Effect on tracking** | A milestone shows its open tasks. "Blocked" tasks with a reason feed the delay-reason taxonomy (§5). Completion is an event on the history. |
| **Views** | My tasks (everyone) · project task list · district board by owner/overdue · SERP sees counts of overdue tasks per district, not the task details |

#### 14.7.1 Reminder & escalation rules (configuration, not code)

| Element | Design |
|---|---|
| **Rule set** (`work.reminder_rules`) | One platform default (Super Admin) + optional **district override**. Fields: reminder offsets before due (e.g. 2, 1, 0 days) · daily reminder while overdue · Sunday/district-holiday shift (to the working day before) · escalation ladder (levels with *after N days overdue* and *target*) · blocked-too-long threshold · acknowledge hold · channels · digest time · quiet hours. Task types may carry their own offsets. |
| **Delegation** | `core.delegation_policies` decides which fields a district may override. Default: districts may change reminder offsets, overdue reminders, holiday shift and in-app/email channels; the **ladder, blocked threshold, acknowledge hold and SMS/WhatsApp** stay with Super Admin. Every change is audited. |
| **Ladder resolution** | Target is *next person up the reporting line* or *PD directly*. The reporting line is resolved per task from the **project's assignments** (§6), not from names in code: CRP / FPO CEO → APM of the project mandal → DPM owning the lead leg → PD → SERP state office (counts only). Partner → owning DPM. A person never appears twice in a ladder; the ladder stops at the top. |
| **What triggers a level** | Days overdue ≥ level threshold, or days blocked beyond the blocked threshold (whichever is later). *Waiting* tasks (predecessor not done) neither remind nor escalate. Done tasks stop everything. |
| **Acknowledge** | The person a task is escalated to acknowledges it; the owner is told, and the next level is held for the configured days (default 2). |
| **Manual actions** | *Remind owner* (logged on the task) and *Escalate now* (jumps one level, logged with the actor). |
| **Channels** | In-app + browser and email digest by default. SMS and WhatsApp stay off until an approved provider and registered templates are configured in the Integration Hub. Quiet hours: nothing is sent at night; it joins the morning digest. |
| **Jobs** | A scheduled job (district-local time) evaluates open tasks and writes `work.task_reminders` and `work.task_escalations` rows (append-only), then emits `task.reminded` / `task.escalated` / `task.escalation_acknowledged` events to the notification outbox and webhooks. Evaluation is idempotent per task, level and day. |
| **Boards** | **My tasks:** columns Overdue · Due today · This week · Later & waiting · Blocked · Done, plus *Escalated to you*. PD/admins can open anyone's board in their district; others see only their own. **District board:** workload by owner and the escalation queue. **State roll-up:** per district open/overdue/blocked/escalated-to-PD/reached-state/on-time %, **no names** (RLS). |

#### 14.7.2 Tasks from circulars and visits

| Source | What creates tasks | Rules |
|---|---|---|
| **Circular** (letter in the Circulars inbox) | The Circular-to-Tasks agent proposes one task per action item with an owner (from the letter's wording) and a due date. **Nothing is created until a person confirms.** Before confirming they can change each owner (district people list: PD, DPMs, APMs, CRPs, District Admin) and due date, and choose where the tasks live: **district tasks** (not tied to a project, e.g. MoU partner reports, RSETI mobilisation) or **one project** (e.g. a PAVK unit). | Where the letter names several roles ("PD · DPM Livestock"), the first non-PD role owns the task and the others are *informed* (watchers): one owner per task. "APMs" becomes one task owned by *APMs (all mandals)*, visible on every APM's board. If the letter deadline has passed, it stays on the task as `letter_due` for audit and the working due date is set realistically. **No duplicates:** when the tasks go onto a project, actions that already exist there (title similarity ≥ 0.4) are linked to the letter (`circular_id`) instead of being created again. A letter can be confirmed once. District tasks escalate through the district line (APM → the DPM named in the letter → PD → SERP). |
| **Visit planned** | A *visit task* for the visitor, due on the visit date. | Recording a visit of the same type by the same visitor closes it. |
| **Visit recorded** | Optional **follow-up task** (action, owner from the project's assignments, due) · a **milestone review task** for the project owner (DPM) when the visit proposes a milestone. | The follow-up's source records the visit type, date and visitor. The review task links to the proposed milestone and the visitor. On a review task the owner chooses **Accept milestone** or **Return** (closes the review and gives the visitor an *Add evidence* task; the milestone stays open). |
| **Milestone accepted** | One acceptance path for every route: review task, *Accept* on the visit row, or accepting a partner update that names a milestone. | Checks, in order: role (CRPs and partners can propose but not accept) · milestone exists · **in sequence** (no skipping) · **document gate** (§14.8). On success: stage moves, the acceptance (date, by whom, via which route) is written to the history, and **every open review task and returned-evidence task for that milestone or an earlier one closes automatically** with *Milestone accepted · <actor>*. Accepting a milestone that was already accepted just closes the leftover review tasks. A refused acceptance changes nothing, and the partner update stays pending. |

Data: `work.tasks.source_type` (`milestone` · `circular` · `visit_plan` · `visit_followup` · `visit_review` · `due_diligence` · `fund_rule` · `document` · `assignment` · `manual`) and `source_id`. A district task has `project_id = null` and still carries `district_id` + `geo_path`, so RLS applies the same way.

### 14.8 Documents

| Element | Design |
|---|---|
| **Checklist from the template** | Each project type lists its documents and **which milestone each one gates**: e.g. sanction letter → Sanctioned · beneficiary resolution → beneficiary identified · DPR/estimate → DPR approved · MoU → funds released · bills & GST invoices + geo-tagged photos → works · grounding/handover note → Grounded · UC → closed. **A gated milestone can't be accepted while its required documents are missing or unverified.** |
| **Upload** | Type, linked to project / leg / unit / fund event / visit, issued date, expiry (licences), **visibility** (*internal · partner-visible · public-eligible*). Stored privately (signed URLs), SHA-256 hashed, **versioned** (a new upload never overwrites the old one). |
| **Verification** | *Uploaded → Verified / Rejected (reason)* by the reviewer (DPM/PD). Rejection creates a task for the uploader. |
| **No duplication** | Institution documents (FPO incorporation, GST, FSSAI, audited accounts) are **referenced from the Institution Registry**, not uploaded again per project. Expiry alerts come from the registry. |
| **Sources** | Uploads from portal, field app (photos with GPS), partner portal (pending review), Circulars (the letter itself), and generated documents (UC, compliance reports) |

## 15. Decisions (confirmed 25-Nov-2026, now frozen)

All eleven were accepted as recommended (ADR-17). Changing any of them now needs a new ADR that supersedes ADR-17. The labels in F8 and the designations in F9 are still to be confirmed with SERP and the PDs; that changes data, not structure.

| # | Decision | Recommendation |
|---|---|---|
| F1 | Five-level hierarchy Category → Programme → Project → Unit → Event | Adopt |
| F2 | Canonical statuses (§3) as the only cross-district status vocabulary | Adopt. Labels can be renamed, codes stay fixed. |
| F3 | Append-only event log as the source of truth for progress | Adopt |
| F4 | Counts come only from units | Adopt |
| F5 | One assignment table (owner / updater / reviewer / watcher) | Adopt |
| F6 | One typed link table for geography, institutions, partners, documents, fund lines, external systems | Adopt |
| F7 | Versioned project types with milestone SLAs | Adopt |
| F8 | Category tree is **state master data, Super Admin only**, with permanent IDs, versioned reclassification and effective dates (§12) | Adopt. The initial labels are to be confirmed with SERP but can change any time. |
| F9 | Category → designation routing map is state-level (Super Admin). Districts assign people to designations. | Adopt. Initial designations to be confirmed with both PDs. |
| F10 | **Every project has ≥ 1 leg.** Multi-domain projects use legs with a lead, handover milestones, and leg-level attribution (§13). | Adopt |
| F11 | Counting rule: project/units under the lead leg's category; leg measures under their own leg | Adopt |
