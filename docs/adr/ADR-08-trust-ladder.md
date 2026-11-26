# ADR-08: Trust ladder plus immutable published snapshots for public figures

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Figures come from field reports, imports of SERP/TCS exports and published SERP numbers captured as reference. The platform must never present unverified or invented figures as official, and the public site must show only what a competent officer approved.

## Decision

- Every figure carries a trust level: `reference → reported → verified → approved → published` (ARCHITECTURE §7).
- Field and import data enter as `reported`. Reviewers verify, competent officers approve, publishers select for the public site.
- Published figures are **immutable, dated snapshots** with a source note in `analytics.published_figures`. Publishing creates a new snapshot; history is kept.
- Reference figures (e.g. from serp.ap.gov.in) are loaded with `trust_level = reference`, the source system and capture date.

## Consequences

- Internal dashboards show a level badge on every figure; the public site reads only published snapshots (CLAUDE.md principle 6).
- API writes also enter as `reported` and cannot bypass verification (PLATFORM_CONTROL_INTEGRATIONS_AI §2.1).
- Whether reference figures may be shown publicly ("Source: SERP, as of date") depends on policy (OPEN_DECISIONS #9).

## References

ARCHITECTURE §1, §7 · PLATFORM_CONTROL_INTEGRATIONS_AI §2.1 · OPEN_DECISIONS #9
