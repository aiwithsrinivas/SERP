# Release note: Form builder and district forms

- **Date:** 30-Nov-2026 (Wave 4; migrations dated 01-Dec-2026)
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push`).
- **Hosted steps needed at release:**
  1. Apply `20261201100000_config_district_forms.sql` and `20261201100100_portal_form_builder_rpc.sql` (expand only: one new
     nullable column `config.forms.district_id`, a guard trigger, a partial unique index, `ALTER POLICY` on the four form
     policies (state forms keep exactly their old rule), the audit trigger of `config.forms` replaced with
     `CREATE OR REPLACE TRIGGER`, `config.form_definition_problem` / `config.form_answer_errors` / `authz.can_submit_form` /
     `portal.field_forms` replaced with the same signatures, new helper and portal functions, one
     `config.delegable_capabilities` row; nothing dropped). Check before applying that no form has two open drafts
     (`select form_key from config.form_versions where status = 'draft' and deleted_at is null group by 1 having count(*) > 1`
     must return nothing), otherwise the new unique index fails.
  2. Re-run the platform catalogue seed (`supabase/seed/00_platform_catalogue.sql`): the permission `field.form.manage`,
     the State Admin and District Admin bundles, five `forms.manage` delegation rows (allow State Admin / District Admin,
     deny PD / DPM / Module Admin; insert-if-missing).

## What is in this release

**For District Admins and State Admins: Administration → Forms**
- The **list** of the district's own forms and the state forms (cards by default, table on request): status, the version
  offered now, open draft, how many task templates and submissions in the district use each. State forms are read only
  except for the Super Admin.
- **New form**: short name (part of the key `field.<district>.<name>`), kind of report, te + en title and description, who
  fills it in and who reads the answers. It starts as draft version 1.
- The **builder**: add questions of the seven supported types, edit the question and help in English and Telugu, required,
  limits, options (code, te + en), and **when it is shown** (*equal to*, *not equal to*, *one of* an earlier answer).
  Questions and sections move with **↑ / ↓ buttons** (keyboard; no drag). Removing a question that already has answers shows
  how many and asks for a confirmation. **Checks** list every problem and every missing Telugu text as you type.
- A **live preview** with the real form renderer (one page as in the portal, steps as on the field app) and **test
  answers**: *Check answers* (browser) and *Check with the database*, which returns exactly the errors the database gives a
  real report and says whether both agree.
- **Publish** with a confirmation that lists what changed against the published version and the answered questions it
  drops. Publishing needs every Telugu text. A published version never changes.
- On the form's page: **versions** with their history, **compare** any two versions, **preview** any version, **start a new
  version**, **retire** a version, **discard** a draft, **switch off** a form.
- New versions reach the portal's report form and the field app at the next load, without a deploy. Phones holding an
  older version can still send it until that version is retired.

**For the Platform Super Admin**
- State forms are built, published and retired on the same screens. Delegation: *Build the district's own forms*
  (`forms.manage`) is listed on *Settings → Delegation*.

**Rules (no role names in code)**
- District forms: `field.form.manage` district-wide **and** an allow for `forms.manage`; state forms: `config.form.manage`.
  One rule (`authz.can_manage_forms`) in the insert / update policies of `config.forms` and `config.form_versions`.
- A district form is read in its district only and filled in only in its district (`authz.can_submit_form`).
- The SQL and TypeScript validators are held to one shared fixture (`packages/db/test/fixtures/form-parity.json`).

## Database

- `config.forms.district_id`; `config.tg_form_guard`; `config.form_district_segment`, `config.form_condition_ok`,
  `config.form_condition_holds`, `config.form_te_missing`, `config.form_translation_gaps`, `config.form_usage`;
  `authz.can_manage_forms`, `can_manage_form`, `can_read_form`, `can_read_form_key`; index `form_versions_one_draft`.
- Portal functions: `form_list`, `form_get`, `form_options`, `form_save`, `form_new_version`, `form_save_draft`,
  `form_check`, `form_publish`, `form_retire`, `form_discard_draft`, `form_set_active`; `field_forms` replaced.
  DATABASE_DESIGN §7.4.1.
- Permission `field.form.manage`; delegable capability `forms.manage`. Decisions: OPEN_DECISIONS #243, #350-#364.

## Tests (results of this branch)

- pgTAP `320_form_builder_structure` (32), `321_form_builder_rls` (59), `322_form_builder_versions` (52),
  `323_form_builder_delegation` (32), `324_form_builder_parity` (37); full `pnpm db:test`: 61 files, 4119 tests, 0 failed,
  `Result: PASS`. `pnpm rls-lint`: 0 violations. `pnpm verify` exits 0.
- Vitest: shared parity fixture (40 definitions, 35 answer cases, 3 Telugu-gap cases) passes against `@serp/db/forms`
  (`packages/db/test/form-parity.test.ts`) and against the SQL functions (`tools/db-harness/test/form-parity.test.ts`);
  `packages/db/test/form-builder.test.ts`, `apps/portal/test/form-builder-forms.test.ts`, updated `manifests-nav.test.ts`.
- Playwright (ports 3231/3232): `form-builder.spec.ts` 7 / 7 (District Admin builds, tests with the database and publishes;
  DPM 403 on every Forms page and on the check route; the CRP is offered the new form; axe + screenshots desktop / phone ×
  en / te in `.local/portal-shots/forms`). `field.spec.ts` + `field-app.spec.ts` re-run: 13 / 13.

## Not in this release

Official SERP report formats (#240); more field types such as photo or GPS (#360); a per-district switch for state forms
(#363); validating task templates' `form_key` against the district (#361); AND / OR conditions (#352).
