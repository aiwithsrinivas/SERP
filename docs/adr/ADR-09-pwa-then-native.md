# ADR-09: Field interface: mobile-first PWA in the pilot; native app (Expo) in Phase 8

- **Status:** Proposed. Needs a decision (OPEN_DECISIONS #4).
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

CRPs and IFC Anchors work on low-end Android phones, often without signal. The pilot needs the forms and workflow in their hands quickly; a store-distributed app takes longer.

## Decision

Two steps (MOBILE_ARCHITECTURE §1):

| Step | What | When | Why (as stated) |
|---|---|---|---|
| A | Installable PWA inside the portal, with an offline draft store (IndexedDB), background sync queue and camera capture | Pilot (Phase 5) | Fastest to put in CRPs' hands, no store approval, same codebase, validates forms with real users |
| B | Native app with Expo (React Native): SQLite, robust background sync, better camera/GPS, device binding | Phase 8 | Reliable offline on low-end Android, push notifications, Play Store distribution, shares TypeScript, Zod schemas, the forms schema and the API |

Capacitor was considered for Step B. The docs prefer Expo because large offline queues, photos and background sync on low-RAM Android need native storage and background tasks. A 2-week proof of concept at the start of Phase 8 confirms the choice.

## Consequences

- Sync is designed once (MOBILE_ARCHITECTURE §3, §6.2) and used by both steps: idempotent `client_uuid`, append-only submissions, the phone's own copy of status.
- The simple field-app screens (MOBILE_ARCHITECTURE §6) are the same in both steps.
- Device binding and some background behaviour arrive only with Step B.

## References

MOBILE_ARCHITECTURE §1, §3, §6 · OPEN_DECISIONS #4
