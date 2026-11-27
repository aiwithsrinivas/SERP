# Module: field (field visits, field reports, IFC consolidation, evidence)

Field operations slice 1 (Wave 3; DATABASE_DESIGN §7.4, §8.2; MOBILE_ARCHITECTURE §3, §6, §6.1; CORE_FOUNDATION §14.2,
§14.6, §14.8). Field staff record **visits**, fill in **reports** from versioned forms of the minimal **form registry**, add
**evidence** (photos and PDFs in private Storage), and reviewers **accept** or **send back** reports; an IFC Anchor's
monthly summary **pulls in** the accepted CRP reports so nothing is typed twice. The portal (`apps/portal`,
`/d/{district}/field/…`) reads and writes only through `portal.field_*` functions; the schemas `config`, `data` and `field`
are not exposed. The field app (PWA slice) calls the same functions and mounts the same form renderer.

| | |
|---|---|
| **Manifest** | `manifest.ts`: `field.overview` (*Field ops*, icon `clipboard`, `field.report.read`), `field.mine` (*Field ops*, `field.report.create`, phone tab), `field.review` (*Approvals*, `field.report.verify`); `helpKey: field.reports` |
| **Tables** | `config.forms`, `config.form_versions` (configuration); `data.form_submissions`, `field.visits`, `field.reports`, `field.report_events`, `field.report_links`, `field.evidence` (district tables; migration `20261130200000_field_forms_and_reports.sql`). Not here: `field.sync_log` (PWA slice), `work.*` (tasks slice) |
| **Rules in the database** | Form definitions checked (`config.form_definition_problem`); published versions immutable; answers checked against their version (`config.form_answer_errors`; drafts: types and limits, sent: required too) — a mismatching submission is refused; workflow `field_report` (`field.tg_report_guard`): draft → submitted → accepted / returned (reason) → corrected as a new version → submitted; never reviewed by the author; history append-only; GPS only with consent (coarse rounded, exact = restricted); evidence MIME allow-list, size from `core.settings`, path set by the database, files immutable; IFC links only to accepted CRP reports of the period; `client_uuid` idempotency everywhere |
| **Staff functions** | `portal.field_*` (migration `20261130200100_portal_field_rpc.sql`), all security invoker: forms, overview, visits, reports (all / mine / review), report (detail with versions, history, links and summed figures), link candidates, evidence, subject options, save visit, save report, review report, set links, add evidence, confirm evidence |
| **Task contract** | On send with a `task_id`: `work.complete_from_report(p_task_id uuid, p_report_id uuid, p_form_key text)` with the report's form key, if it exists (`to_regprocedure('work.complete_from_report(uuid,uuid,text)')`), as the user; its refusal stops the send; a return reopens nothing. **Wired 30-Nov-2026** (`20261130800000_field_work_links.sql`, OPEN_DECISIONS #246): foreign keys `reports_task_fk` / `visits_task_fk` → `work.tasks (id)`, partial indexes, same-district trigger `field.tg_task_link`; the hook's lookup of a two-argument signature (it never fired after the merge) is fixed. pgTAP `310_field_work_links` |
| **Storage** | Bucket `field-evidence` (private, 4 MiB, JPEG / PNG / WebP / PDF), path `district/<code>/field/<yyyy>/<mm>/<id>.<ext>`, policies on `storage.objects` through `authz.field_evidence_object` (created by the migration where the storage schema exists). Local stand-in: `packages/local-stack/src/file-store.ts` (same SQL rule). Download: `GET /d/{district}/field/evidence/{id}` (5-minute signed URL on Supabase) |
| **Permissions** | `field.visit.read/create`, `field.report.read/create/verify`, `field.evidence.read/create`, `config.form.manage` (ROLE_PERMISSION_MATRIX "Field visits, reports and evidence") |
| **Shared TypeScript** | `@serp/db/forms` (definition schema, `answerErrors` with the database's codes, `answersSchema`, `cleanAnswers`, `answerText`) and `@serp/db/field` (vocabulary, RPC catalogue, result schemas) |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/field/` (overview, visits, reports, mine, review, report record and edit, visit record and edit, evidence and subject-option GET routes). Components in `apps/portal/src/components/field/` |
| **Personal data** | None about members: forms carry group-level answers (counts, choices, short notes); pgTAP checks no field key asks for names, phones, Aadhaar or bank numbers. Photos lose their EXIF metadata on upload |
| **Tests** | pgTAP `260_forms_registry` (74), `261_field_reports` (85; its task-hook section now uses the real tasks function), `262_field_visits_evidence` (55), `310_field_work_links` (45, with the work module); Vitest `packages/db/test/forms.test.ts`, `apps/portal/test/field.test.ts`, `apps/portal/test/manifests-nav.test.ts`; Playwright `apps/portal/e2e/field.spec.ts` (+ axe, desktop + phone, te + en) |
| **Help** | `docs/kb/field-reports.{en,te}.md` (`helpKey: field.reports`) |
| **Field app** | Visits (`portal.field_save_visit`) and sent reports (`portal.field_save_report`, `p_submit`) are outbox kinds of the field app (`modules/fieldapp/README.md`); the phone mounts `FormRenderer` with `layout="steps"` and records a location only after the consent tick (#244: geolocation allowed on `/f/*` only) |
| **Not in slice 1** | Official report formats (#240); form builder and district forms (#243); GPS capture in the staff portal (#244: the field app only); a generic workflow engine (#245) |

## Form renderer (for the field app)

`apps/portal/src/components/field/form-renderer.tsx` — `FormRenderer` (client component) and `AnswersView` (read-only).

| Prop | Type | Meaning |
|---|---|---|
| `definition` | `FormDefinition` | The published version's definition (`config.form_versions.definition`, parse with `formDefinitionSchema`) |
| `locale` | `'te' \| 'en'` | Labels, options and units in that language (Telugu falls back to English) |
| `initialAnswers` | `Record<string, unknown>` | A draft's or a returned report's answers (cleaned against the definition) |
| `errors` | `Record<string, string>` | Field key → `AnswerError` code or `forms.errors.<code>` (from the server or the database refusal `forms: answer <key>: <code>`, see `parseAnswerRefusal`) |
| `name` | `string` (default `answers`) | Hidden input carrying `JSON.stringify(answers)` for server-action forms |
| `layout` | `'all' \| 'steps'` | `all`: every section on one page (portal). `steps`: one section per step, *Step n / N* + progress bar, *Next* checks only the current step, a last *Check and send* step with *Change* (MOBILE_ARCHITECTURE §6) |
| `onChange` | `(answers) => void` | Called with the cleaned answers on every change (save the outbox draft here) |
| `onStepsDone` | `(answers) => void` | Steps layout: the user reached *Check and send* with valid answers |
| `disabled` | `boolean` | Read-only inputs |
| `idPrefix` | `string` (default `q`) | Prefix of input ids when two renderers share a page |

Messages: namespace `forms` (add it to the PWA section in `apps/portal/src/lib/client-messages.ts`). Pure helpers without
React: `apps/portal/src/lib/form-steps.ts` (`numberFromInput`, `visibleSections`, `sectionErrors`).
