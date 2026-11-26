# Release note: Public Website Manager, slice 1 (0.4.0)

- **Date:** 26-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22). Not deployed; no remote migration has run. The project owner
  releases it (push → Vercel → `supabase db push` with the two new migrations).
- **Hosted step needed at release:** apply `20261126300000_content_workflow_v2.sql` and
  `20261126300100_portal_website_rpc.sql`. No seed, config or exposed-schema change (`portal` is already exposed;
  `content` and `analytics` stay unexposed). Optional: set `PUBLIC_SITE_BASE_URL` on `serp-portal` (default
  `https://serp-public-web.vercel.app`).

## What is in this release

**For DRDA staff (what it means)**
- A **Public website** entry in the district workspace (group *Public site*), shown to everyone who may see the
  district's website content (`content.page.read`). Inside: Overview · Offices · Who's who · Pages · Updates · Published
  figures · Approval queue · Site details, and a staff-only **Preview** of any item in English and Telugu.
- **Overview:** whether the site is on, the live address in Telugu and English, the helpline and grievance link, counts
  per status per content type, and the list of public sections that still show "Coming soon".
- **Edit forms** with English and Telugu side by side, the item's status chip, what saving does in that status, and
  the plain rule: *Published items appear on the public site within 5 minutes.* Plain text, paragraphs separated by an
  empty line.
- **Workflow:** DPM / website editor sends for review → PD approves or sends back with a note → District Admin
  publishes, sends back or withdraws with a reason. Only the buttons your permissions allow are shown, and the database
  checks every step again; a refused step shows a plain message ("This item changed in the meantime …"), never an
  error code. Every item shows **who did what and when**.
- **APMs** see and add items of their own mandal only (mandal office, local notices) and send them for review.
- **Published figures:** the District Admin types a checked value with its indicator, as-of date, period and source
  (nothing is pre-filled), and withdraws a wrong one with a reason.
- **Site details:** the District Admin sets the district's name in Telugu (LGD has none). The helpline and grievance
  link are shown read-only: only the Platform Super Admin can change them for now (OPEN_DECISIONS #56).
- KB article: `docs/kb/website-manager.{en,te}.md` (`helpKey: content.website`).

**For administrators**
- No new permission code. The screens use `content.page.read/create/update/approve`, `content.publish`,
  `analytics.figure.read/publish` and, for the Telugu district name, the existing `core.district.update`
  (ROLE_PERMISSION_MATRIX §3).
- Stricter workflow in the database: an **approved** item can no longer be edited while it stays approved (an edit
  returns it to draft and needs a new approval); approval and publication stamps can never come from the client.
- Workflow history comes from the audit log through one narrow security-definer helper that returns only the workflow
  events of items the user may read (OPEN_DECISIONS #54).

**For developers**
- Migrations: `20261126300000_content_workflow_v2.sql` (replaces `content.tg_workflow_guard` and
  `content.tg_translation_inherit`; additive, no table/column/policy change) and `20261126300100_portal_website_rpc.sql`
  (17 `portal.website_*` functions, all security invoker, `authenticated` only; helpers `content.clean`,
  `content.website_district`, `content.status_after_edit`, `content.put_translation`, and the security-definer
  `content.workflow_history`). DATABASE_DESIGN §10.2. No new table or column.
- `@serp/db`: `website.ts` (vocabulary: kinds, About/policy slugs, scheme categories, the indicator list; Zod result
  schemas; `publicSiteUrl`, `paragraphs`) and 17 catalogue entries in `portalRpc`; types regenerated.
- `@serp/module-content`: new manifest package (nav item `content.website`, icon `globe` added to the SDK).
- `apps/portal`: routes `src/app/(app)/d/[district]/website/**`, server actions `src/app/actions/website.ts`, data
  access `src/server/website.ts`, forms `src/components/website/*`, Zod `src/lib/website-forms.ts`, view rules
  `src/lib/website-view.ts`; `PUBLIC_SITE_BASE_URL` (`.env.example`; `pnpm dev:local` uses `http://localhost:3000`).
- Tests: pgTAP `130_portal_website.test.sql` (144 assertions); local-stack integration (portal publish → visible
  through the public transport, as anon); Vitest `apps/portal/test/website-forms.test.ts`; Playwright
  `apps/portal/e2e/website.spec.ts` with axe on every new screen (desktop + phone, te + en).

## Results (this machine)

- `pnpm verify`: exit 0 (typecheck 15/15; lint + literal scan PASS; 199 unit tests; seed and types check ok; pgTAP
  Files=14, Tests=801, Passed=801; rls-lint 0 violations; both builds; bundle-scan PASS; public-web JS budget PASS).
- `pnpm e2e:portal`: 29 passed (8 new). `pnpm e2e:public`: 10 passed. Details: root `README.md`.
- Screenshots: `.local/portal-shots/website-manager/` (14 screens × desktop/phone × en/te = 56 files, local only).

## Not verified / not built (next)

- **Next:** file uploads (photos, PDFs, Supabase Storage) and with them the Documents, Media/Gallery and person-photo
  screens; the home-page layout and menu editor; widgets (contact widget); rich text (OPEN_DECISIONS #50); Excel bulk
  import; the publish → revalidation hook (OPEN_DECISIONS #51: the pilot keeps the 5-minute ISR; no API endpoint is
  added to `apps/public-web`); deleting drafts; list filters, search and pagination; delegating the helpline and
  grievance link to District Admins (#56); hostname-mode live links when a district has a mapped domain.
- The portal and public-web local stand-ins use **separate** PGlite data directories (`.local/e2e`, `.local/e2e-public`;
  a PGlite directory cannot be shared by two processes), so "published in the portal → visible on the public site" is
  proven at the database (pgTAP 130) and transport (local-stack test) level, not by a browser e2e across both apps.
- The Supabase transport of the new functions is not verified against a running Supabase (as for every portal RPC,
  ADR-22); PostgREST passes the same string arguments the catalogue defines.
- Storybook stories and OpenAPI annotations: not started for the portal (existing gap, IMPLEMENTATION_ROADMAP §2.1).
- Telugu text of the new screens and the KB article is a working translation, flagged for native-speaker review.
- New open decisions: #54–#59.
