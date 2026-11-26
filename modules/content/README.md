# Module: content (public website content)

Public-site content of each district and the published figures shown on it (DATABASE_DESIGN §10.1), and the staff
screens that maintain it: the **Public Website Manager**, slice 1 (DATABASE_DESIGN §10.2, PORTAL_SCREEN_INVENTORY #19).
The public site (`apps/public-web`) reads only published rows; the portal (`apps/portal`, `/d/{district}/website/…`)
reads and writes through `portal.website_*` functions.

| | |
|---|---|
| **Manifest** | `manifest.ts`: one sidebar item `content.website` (group *Public site*, permission `content.page.read`, `helpKey: content.website`) |
| **Tables** | `content.pages` + `content.page_translations` (te/en), `content.posts`, `content.documents`, `content.media`, `content.offices`, `content.people`, `analytics.published_figures` (migration `20261126200000_content_public_site.sql`). Slice 1 of the manager adds **no table and no column** |
| **Workflow** | draft / in review → approved (`content.page.approve`) → published (`content.publish`, only from approved) → withdrawn; enforced by `content.tg_workflow_guard` (v2 in `20261126300000_content_workflow_v2.sql`: an approved item cannot change while it stays approved; stamps never come from the client). Figures are immutable snapshots (`analytics.tg_figures_guard`) |
| **Staff functions** | `portal.website_*` (migration `20261126300100_portal_website_rpc.sql`), all security invoker: overview, list/get per type (offices, people, posts, pages), save per type, `website_transition` (submit · approve · send back · publish · withdraw), queue, history (from the audit log via `content.workflow_history`), figures publish/withdraw, site name and site settings |
| **Permissions** | `content.page.read/create/update/approve`, `content.publish`, `analytics.figure.read/publish`, and `core.district.update` for the Telugu district name (ROLE_PERMISSION_MATRIX §3). The helpline and grievance link are Super Admin only until the settings registry delegates them (OPEN_DECISIONS #56) |
| **Public read surface** | schema `public_site` (migration `20261126200100_public_site_rpc.sql`), security invoker, `anon` only; `content` and `analytics` are not exposed (ADR-24). Pages refresh every 5 minutes (ISR, OPEN_DECISIONS #51) |
| **Site switch** | `core.settings` `public_site.enabled` per district; `public_site.helpline`, `public_site.grievance_url` |
| **Portal screens** | `apps/portal/src/app/(app)/d/[district]/website/`: Overview · Offices · Who's who · Pages · Updates · Published figures · Approval queue · Preview · Site details. Forms in `apps/portal/src/components/website/`, validation in `apps/portal/src/lib/website-forms.ts` (Zod) |
| **Vocabulary** | `packages/db/src/website.ts`: kinds, About/policy slugs, scheme categories, the indicator list (fixed until the indicator registry, OPEN_DECISIONS #55) |
| **Tests** | pgTAP `supabase/tests/database/120_content_public_site.test.sql` (tables, anon surface, RLS matrix) and `130_portal_website.test.sql` (the staff functions: role × district × action, APM scope, guard v2, figures, site details, publish → visible to anon); local stand-in `packages/local-stack/test/stack.test.ts` (publish in the portal → visible through the public transport); Vitest `apps/portal/test/website-forms.test.ts`; Playwright `apps/portal/e2e/website.spec.ts` (+ axe) |
| **Help** | `docs/kb/website-manager.{en,te}.md` (`helpKey: content.website`); publishing rules `docs/kb/public-site-publishing.{en,te}.md` (`helpKey: content.publishing`) |
| **Not in slice 1** | file uploads (photos, PDFs, Storage), documents and media screens, home-page layout and menu editor, widgets, rich text, Excel import, revalidation hook, deleting drafts, list filters and search |
