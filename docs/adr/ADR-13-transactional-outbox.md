# ADR-13: Transactional outbox for events → webhooks, automations and AI triggers

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Changes in the platform (report submitted, task overdue, figure published…) must reach webhooks, no-code automations, notifications and AI agents reliably.

## Decision

- Events are written to `integ.event_outbox` **in the same database transaction** as the change, by triggers (PLATFORM_CONTROL_INTEGRATIONS_AI §2.2).
- A dispatcher (Edge Function + `pg_cron`/`pg_net`) delivers them to webhook subscriptions, automations and AI triggers.
- The event catalogue is generated from module manifests.

## Consequences

- Because the event is committed with the change, an event is never emitted for a rolled-back change, and a committed change always has its event. (This follows from the transactional design; the docs state the mechanism, not this wording.)
- Delivery: HMAC-SHA256 signatures with timestamp and replay window, exponential back-off retries up to 24 h, dead-letter queue, delivery log and manual replay.
- Payloads carry IDs and non-sensitive fields only; receivers fetch details through the API under their own scope.

## References

PLATFORM_CONTROL_INTEGRATIONS_AI §2.2–§2.4 · DATABASE_DESIGN §13 (`integ` inventory)
