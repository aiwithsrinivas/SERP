# Module: schemes (scheme catalogue, district programmes, targets)

Schemes, missions and fund lines are **data** (ADR-17, CLAUDE.md principle 5): `proj.programmes` rows, the state master
(CORE_FOUNDATION §12). This module adds the catalogue facts, which schemes a district runs, and **targets** per scheme ×
place × period, with achievement computed from figures or project units, **never typed**. Slice 1: roadmap row 4a,
28-Nov-2026, local only. Tables and functions: DATABASE_DESIGN §14.1.3 (the single source).

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `schemes.catalogue` (*Schemes*, group Livelihoods, `/schemes`, `proj.programme.read`) and `schemes.state` (*Scheme catalogue (state)*, group Administration, `/schemes/catalogue`, `proj.programme.manage`); declares `proj.programme.read/manage`, `proj.programme_district.manage`, `proj.target.read/set/verify` |
| **Delegable capabilities** (§7.2) | `programme.enable` (with `proj.programme_district.manage`; seeded allow: State Admin, District Admin), `target.set` (with `proj.target.set`; seeded allow: State Admin, District Admin, DPM, Module Admin), `programme.catalogue.manage` (with `proj.programme.manage`; **no row seeded**: Super Admin only until delegated). Checked in the database (`authz.delegated`) next to the permission |
| **Tables** | `proj.programmes` + catalogue columns (`sector_code`, `beneficiary_type`, `funding_source_en`, `eligibility_summary_en/te`, `facts_source_en`, `stages`, `measure_indicator_code`), `proj.programme_districts` (status, local labels, achievement source, note), `proj.targets` (standard columns; district or mandal; financial year + optional quarter; trust ladder) |
| **Seed** | `supabase/seed/data/schemes.json` → `supabase/seed/40_schemes_catalogue.sql` (`pnpm db:seed:gen`): per category the stage pipeline (TA *Identified → Achieved*, CR *MCP generated → Sanctioned → Grounded*) and the measure indicator, from SCHEME_CATALOGUE §4–6 only; written only onto rows still at the default. Sector, beneficiary type, funding source and eligibility are **not** seeded (not in SCHEME_CATALOGUE; the screens say *Not supplied by SERP yet*) |
| **Trust ladder** | Targets: reported (set in the portal) → verified (`proj.target.verify`, never by the person who set or last changed it; a change puts it back to reported). Shared guard `core.tg_trust_verify_guard` + `proj.tg_target_guard` |
| **Achievement** | `proj.programme_achievement(district, from, to)`: aggregate figures of the scheme's measure indicator (as on the dashboard), or, where the district counts the scheme from units, the **hook** `proj.programme_unit_counts(district, from, to)` (no rows until the project spine is merged; see below) |
| **Functions** | `portal.scheme_overview`, `scheme_catalogue`, `scheme_set_district`, `scheme_targets`, `scheme_achievement`, `target_save`, `target_verify`, `scheme_catalogue_save` (security invoker; RLS, delegation and guards decide) |
| **Screens** | `/d/{d}/schemes` (catalogue: filters category, sector, who it reaches, run in this district, search), `/d/{d}/schemes/{code}` (facts, stages, district setting with enable / disable, targets vs achievement by place for a year or quarter), `/schemes/{code}/targets/new` (two steps: period and place, then target and source; nothing pre-filled), `/schemes/{code}/targets/{id}` (facts, computed achievement, Verify, Change), `/schemes/catalogue` (state master list), `/schemes/catalogue/new`, `/schemes/{code}/edit`. The strategic-targets board (`/targets`) shows a *District target {year}* column |
| **Portal code** | `apps/portal/src/app/(app)/d/[district]/schemes/**`, `app/actions/schemes.ts`, `components/schemes/{scheme-forms.tsx,schemes.css}`, `lib/{scheme-forms,schemes-view}.ts`, `server/schemes.ts`; shared view logic and Zod schemas in `packages/db/src/schemes.ts` |
| **Tests** | pgTAP `supabase/tests/database/190_schemes_targets.test.sql` (structure, seed, RLS matrix role × district × mandal × action, delegation allow / deny, trust ladder, achievement, state master); Vitest `apps/portal/test/schemes-view.test.ts`; Playwright `apps/portal/e2e/schemes.spec.ts` |
| **Help** | `docs/kb/schemes.{en,te}.md` (`helpKey: schemes.catalogue`, also `schemes.targets`) |

## Hook for the project spine (to wire after the merge)

`proj.programme_unit_counts(p_district_id uuid, p_from date, p_to date)` returns
`(programme_id uuid, geo_unit_id uuid, achieved_value numeric, as_of date, trust_level text, source_note_en text)` and is
a stub (no rows). Replace it with `create or replace function` (same signature, `security invoker`, `search_path = ''`):
count the units of the district's projects of that programme whose latest **accepted** event reached canonical status
`grounded` inside `[p_from, p_to)` (`p_from` null = up to `p_to`), one row per mandal of the unit and one district total
(`geo_unit_id` null), `as_of` = the latest such event date, `trust_level` `verified` when every counted event was accepted
by a reviewer, else `reported`. It is used only for programmes whose `proj.programme_districts.achievement_source` is
`units` (default `aggregate`; switching it has no screen yet, OPEN_DECISIONS #126).

## Not in slice 1

`config.categories` (category tree, #120), withdrawing a wrong target and approve / publish of targets (#130), editing
stages and the achievement source in the portal (#131, #126), mandal-level figure entry (#129), targets set by APMs /
District Coordinators (#123), linking public scheme pages (`content.pages` kind scheme) to the catalogue (#128), target
import through the Data Exchange.
