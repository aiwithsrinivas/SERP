# ADR-17: Project lifecycle spine

- **Status:** Accepted (owner, 25-Nov-2026). Decisions F1–F11 confirmed as recommended (CORE_FOUNDATION §15). Labels in F8 and designations in F9 are still to be confirmed with SERP and the PDs; the structure is fixed.
- **Date:** 24-Nov-2026 (recorded as a file 25-Nov-2026)
- **Supersedes:** the separate "Generic Intervention Model" (DATABASE_DESIGN §5) and "District Projects" model (DISTRICT_PROJECTS_AND_SERVICES §2.2)

## Context

Two designs had grown side by side:
- **Generic Intervention Model:** `prog.schemes`, `prog.participations`, targets vs achievements.
- **District Projects:** `proj.projects`, `proj.stage_events`, `proj.fund_events`, `proj.assets`, plus partner tables with their own assignments and updates.

They described the same thing: SERP's annexures count units ("63 PAVKs", "139 tractors"), and districts execute projects that deliver those units. Keeping both would mean:
- two progress histories;
- two ways to assign people;
- totals typed by hand, which is where the arithmetic errors in SERP's annexures come from (CIRCULAR_ANALYSIS §2).

## Decision

One spine for every programme and project (CORE_FOUNDATION §2–§7, §13):

1. **Five levels:** Category → Programme → Project → Unit → Event. Every project has at least one **leg**.
2. **Canonical statuses** are the only cross-district status vocabulary. Districts may rename labels; the codes stay fixed.
3. **An append-only event log** is the source of truth for progress: status changes, updates, visits, fund movements, documents, issues and handovers. Current status is derived from the latest accepted event.
4. **Counts come only from units**, never from typed totals.
5. **One assignment table** (owner · updater · reviewer · watcher, time-bound) for staff, CRPs and partners, at every level.
6. **One typed link table** for geography, institutions, SHG groups, IFC clusters/LSCs, partners, source documents, fund lines, external system references and indicators.
7. **Versioned project types** with milestone SLAs, required documents, budget heads and tranche rules. Projects pin a version.
8. The **category tree** and the **category → designation routing map** are state master data, changed only by the Super Admin (or a delegated State Admin).

Tables: DATABASE_DESIGN §14.1 (`proj.*`).

## Consequences

- **Replaced tables:**
  - `prog.schemes` / `prog.participations` → `proj.programmes` / `proj.units`.
  - `proj.stage_events`, `proj.fund_events` and `proj.operating_reports` → `proj.events` rows.
  - `proj.assets` → `proj.units`.
  - `prog.targets`, `prog.scheme_district_settings` and `prog.aggregate_reports` → `proj.targets`, `proj.programme_districts` and `proj.aggregate_reports`.
  - `part.assignments` and `part.updates` → `proj.assignments` and pending `proj.events` (ADR-18 records this follow-on).
- **One review flow:** partner and CRP updates enter as `pending` events and are accepted or returned by the DPM or PD.
- **Comparable figures:** state roll-ups compare districts by canonical status and unit counts.
- **`CLAUDE.md` updated (25-Nov-2026):** principle 5 now says a new scheme is a `proj.programmes` row and a new kind of project is a `proj.project_types` template, instead of a `prog.schemes` row.

## References

- CORE_FOUNDATION §2–§15
- DATABASE_DESIGN §5 (origin) and §14.1 (tables)
- DISTRICT_PROJECTS_AND_SERVICES §2–§3
- ARCHITECTURE §12
