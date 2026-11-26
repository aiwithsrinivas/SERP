# ADR-18: One task model, one CHC schema, one IFC schema

- **Status:** Accepted by the owner (25-Nov-2026), on the documentation level. No migration existed yet, so nothing was dropped.
- **Date:** 25-Nov-2026
- **Builds on:** ADR-17 (project lifecycle spine)

## Context

A documentation review found the database design (DATABASE_DESIGN) out of step with the feature documents:

| Area | Conflict |
|---|---|
| Tasks | `field.tasks` / `field.task_templates` in DATABASE_DESIGN. A `work` schema "generalising field tasks" in ARCHITECTURE #30, CORE_FOUNDATION §14.7 and DISTRICT_PROJECTS_AND_SERVICES. |
| Reminder rules | `work.reminder_rules` (CORE_FOUNDATION) vs `notify.reminder_rules` (DISTRICT_PROJECTS_AND_SERVICES) |
| Custom Hiring Centres | Three versions: `fpo.chcs` / `fpo.chc_equipment` / `fpo.chc_hirings`; `fpo.chc_implements` / `fpo.chc_slots` / `fpo.chc_bookings`; and `chc.tractors` / `chc.hires` / `chc.cashbook` / `chc.rate_cards` |
| Integrated Farming Clusters | `fpo.ifcs` (one table) vs an `ifc` schema with clusters, households, plan lines, achievements and LSC services |
| Partners | `part.assignments` and `part.updates` duplicating the single assignment table and event log of ADR-17 |
| Unlisted schemas | `proj`, `docs`, `part`, `mkt` and `support` were used in feature docs but missing from DATABASE_DESIGN |

## Decision

1. **One task model:** every task lives in `work.tasks`. That includes field tasks such as the CRP monthly visit and the IFC monthly report, plus project, circular and visit tasks. Recurring definitions are `work.task_templates`. Reminder rules are `work.reminder_rules`; `notify` delivers messages but does not hold rules (DATABASE_DESIGN §8.1).
2. **One `chc` schema:** centres · equipment (tractors included; an implement can be a counted `proj.unit`) · rate_cards · slots · bookings (request → confirmed → completed, replacing separate hire records) · maintenance · cashbook (DATABASE_DESIGN §14.4).
3. **One `ifc` schema:** clusters · households · plan_lines · achievements · lscs · lsc_services. Anchor Persons and IFC CRPs are `proj.assignments` on the cluster (DATABASE_DESIGN §14.5).
4. **Partners follow ADR-17:** `part` keeps the registry, partner logins and scorecards. Mapping is `proj.assignments` and updates are pending `proj.events`. Partner RLS reads those assignment rows (SECURITY_DESIGN).
5. **`fpo` stays** for FPO operations only (business plans, procurement, sales). FPO records remain in `inst`.
6. **DATABASE_DESIGN is the single source of tables.** Feature documents point to it instead of keeping their own table lists (DISTRICT_PROJECTS_AND_SERVICES §3 now does).

## Consequences

- **One to-do list:** a CRP has a single list in the field app, and every task follows the same reminder and escalation rules.
- **CHC:** public booking, hire records and revenue are one booking record. Tractor counts come from units, as ADR-17 requires.
- **IFC:** quarterly plans and achievements can count project contributions automatically through `proj.links`.
- **Migrations** must follow DATABASE_DESIGN §8.1 and §14 as written. Older names appear only in "replaces" notes.

## References

- DATABASE_DESIGN §1, §8.1, §13, §14
- CORE_FOUNDATION §6, §14.6, §14.7
- DISTRICT_PROJECTS_AND_SERVICES §2–§3
- SECURITY_DESIGN (partner users)
- OPEN_DECISIONS assumptions 15–16
