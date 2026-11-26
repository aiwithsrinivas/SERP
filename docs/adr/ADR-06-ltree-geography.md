# ADR-06: Geography as an ltree hierarchy, with RLS by path prefix

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Access is geographic as well as by district: an APM sees their mandals, a CRP their villages, a PD the whole district. Dashboards drill down District → Mandal → Cluster → Village → Institution.

## Decision

- Geography is one hierarchy in `geo.geo_units` with an `ltree` path of short stable codes, e.g. `vzm.m03.c12.v0457` (DATABASE_DESIGN §3).
- Every business record stores `geo_path`, denormalised from its geography by trigger. A record whose geography belongs to another district is rejected.
- RLS checks scope with a path-prefix test: `record.geo_path <@ scope_path` (SECURITY_DESIGN §2.2). Every district table has a GiST index on `geo_path`.
- Paths use short codes, while official LGD codes are kept alongside, so renaming a place changes no paths.

## Consequences

- One RLS test covers every level of the hierarchy, with no per-level policies.
- Drill-down and roll-ups use the same paths (ARCHITECTURE §8).
- Moving a place in the hierarchy (e.g. a mandal reorganisation) means rewriting the paths of its records; LGD sync batches and lineage (`geo.unit_lineage`) exist for this.
- The docs do not compare ltree with alternatives (adjacency lists, closure tables); this record captures the choice as designed.

## References

DATABASE_DESIGN §2–§3 · SECURITY_DESIGN §2.2 · ARCHITECTURE §8
