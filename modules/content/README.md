# Module: content (public website content)

Public-site content of each district and the published figures shown on it (DATABASE_DESIGN §10.1). The public site
(`apps/public-web`) reads it; the staff screens (*Public Website Manager*) arrive in the next slice, with this module's
`manifest.ts` (navigation, `helpKey`s) and `portal.*` write functions.

| | |
|---|---|
| **Tables** | `content.pages` + `content.page_translations` (te/en), `content.posts`, `content.documents`, `content.media`, `content.offices`, `content.people`, `analytics.published_figures` (migration `20261126200000_content_public_site.sql`) |
| **Workflow** | draft / in review → approved (`content.page.approve`) → published (`content.publish`, only from approved) → withdrawn; enforced by `content.tg_workflow_guard`. Figures are immutable snapshots (`analytics.tg_figures_guard`) |
| **Permissions** | `content.page.read/create/update/approve`, `content.publish`, `analytics.figure.read/publish` (ROLE_PERMISSION_MATRIX §3) |
| **Public read surface** | schema `public_site` (migration `20261126200100_public_site_rpc.sql`), security invoker, `anon` only; `content` and `analytics` are not exposed (ADR-24) |
| **Site switch** | `core.settings` `public_site.enabled` per district; `public_site.helpline`, `public_site.grievance_url` |
| **Tests** | `supabase/tests/database/120_content_public_site.test.sql` (structure, anon surface, RLS matrix, workflow, immutable figures, audit) |
| **Help** | `docs/kb/public-site-publishing.{en,te}.md` (`helpKey: content.publishing`) |
