# ADR-07: Generic Intervention Model for target/achievement schemes

- **Status:** **Superseded by [ADR-17](ADR-17-project-lifecycle-spine.md)** (accepted 25-Nov-2026)
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

SERP dashboards show many target-vs-achievement programmes with the same shape: a scheme, a beneficiary unit, a pipeline of stages, targets per geography and period, and achievements (34 farm and 17 non-farm strategic targets, the women-entrepreneur pipeline, FNHW, credit fund sources).

## Decision

One model for all of them (DATABASE_DESIGN §5): schemes, stages, targets, participations, participation events and aggregate reports in `prog.*`. A new scheme of an existing kind is a registry row; only a new kind of activity needs a new module.

## Consequences

- Superseded: the same idea now lives in the project lifecycle spine. Scheme = Programme, participation = Unit, and progress is recorded as tracking events with canonical statuses (CORE_FOUNDATION §2). Tables: DATABASE_DESIGN §14.1.
- The "schemes are data, modules are code" rule survives, restated for programmes and project types (CLAUDE.md principle 5).
- ARCHITECTURE §5.4 now describes the scaling rule in ADR-17 terms. The `prog` tables are not created: each maps to a `proj` table (DATABASE_DESIGN §13), including targets, district enablement and aggregate reports.

## References

DATABASE_DESIGN §5 · ARCHITECTURE §5.4 · CORE_FOUNDATION §2 · ADR-17
