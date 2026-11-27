# Release note: Field visits and reports slice 1 — form registry, review loop, IFC consolidation, evidence

- **Date:** 30-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted step needed at release:** apply `20261130200000_field_forms_and_reports.sql` (creates the private bucket
  `field-evidence` and its two `storage.objects` policies where the storage schema exists — on PGlite they are skipped) and
  `20261130200100_portal_field_rpc.sql`, then the regenerated `supabase/seed/00_platform_catalogue.sql` (8 permission codes,
  the role bundles, module `field`, settings `field.evidence.max_bytes` = 4194304 and `field.report.review_due_days` = 7).
  No exposed-schema change (`config`, `data`, `field` stay unexposed). After applying, check the bucket is private and that a
  download by another district's user fails (OPEN_DECISIONS #248).
- **After the merge (lead):** add the `work.tasks` foreign keys on `field.reports.task_id` and `field.visits.task_id` (#246).

## What is in this release

**For DRDA staff**
- New menu entries: **Field work** and **My field reports** (*Field ops*), **Field reports to review** (*Approvals*).
- **Visits**: date, purpose, place, optional subject (an institution, IFC cluster, CHC or project unit), notes, photos / PDFs.
- **Reports** filled in from published forms: draft, send, review (accept / send back with a reason), fix and send again as
  version 2, history. Never reviewed by the person who sent it.
- **IFC summary**: the IFC Anchor pulls in the accepted CRP reports of the month; the figures are added up from them.
- Two **sample** forms (*Field visit note (sample)*, *IFC cluster monthly summary (sample)*) until SERP supplies the official
  formats (#240). KB articles `docs/kb/field-reports.{en,te}.md` (`helpKey: field.reports`).

**For administrators**
- Permission codes (module `field`): `field.visit.read/create`, `field.report.read/create/verify`,
  `field.evidence.read/create`, `config.form.manage` (Super Admin). Defaults in ROLE_PERMISSION_MATRIX; the PD holds
  `field.report.verify` as the slice-1 verify step (#241).
- Link role `field_subject` on every institution type (configuration). Forms and versions are configuration: a new format
  is a new `config.forms` row or a new version, never code.

**For developers**
- Form registry (DATABASE_DESIGN §7.4): `config.forms`, `config.form_versions` (immutable once published),
  `data.form_submissions` validated by `config.form_answer_errors`; the same rules in `@serp/db/forms`.
- Field tables (§8.2): `field.visits`, `field.reports`, `field.report_events`, `field.report_links`, `field.evidence`;
  16 `portal.field_*` functions, idempotent on `client_uuid`; storage rule `authz.field_evidence_object`.
- Task hook: `work.complete_from_report(p_task_id uuid, p_report_id uuid)` called on send when it exists.
- Reusable `FormRenderer` (`apps/portal/src/components/field/form-renderer.tsx`, props in `modules/field/README.md`) for the
  field app; local file store in `packages/local-stack` (demo users `crp1`, `ifc1` added).

## Tests (actual results on this branch)

- `pnpm verify`: exit 0 (typecheck, lint + literal scan, unit tests, seed and type drift, pgTAP 34 files / 2741 tests incl. `260` 74, `261` 83, `262` 55, rls-lint 0 violations, build, bundle scan, public budget).
- Vitest: `packages/db` 17, `apps/portal` 229 (incl. `field.test.ts` 13), `packages/local-stack` 36 (incl. the file store).
- Playwright on ports 3231/3232: `field.spec.ts` 6/6 (workflow, IFC pull-in, axe + screenshots desktop/phone × en/te); `access.spec.ts` 4/4; `shell.spec.ts` 4/4 after the rail fix (the collapsed-rail test failed twice before it: the extra entries pushed *Expand menu* out of view).

## Known gaps

No GPS capture in the portal (#244); no offline outbox or sync log (PWA slice); no form builder or district forms (#243);
no generic workflow engine (#245); no malware scanning of PDFs yet (#250).
