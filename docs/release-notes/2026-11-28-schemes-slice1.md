# Release note: scheme catalogue, district programmes and targets, slice 1 (roadmap 4a, Wave 2)

- **Date:** 28-Nov-2026
- **Environment:** local only (PGlite stand-in, ADR-20/22), branch `wave2-schemes`. Not deployed; no remote migration has run.
- **Hosted step needed at release:** apply `20261128200000_proj_schemes_targets.sql` and
  `20261128200100_portal_schemes_rpc.sql`, then run the changed catalogue seed `supabase/seed/00_platform_catalogue.sql`
  (1 module, 6 permissions, role-bundle entries, 6 delegation defaults; insert-if-missing) and the **new** seed
  `supabase/seed/40_schemes_catalogue.sql` (fills stages and the measure indicator of every programme still at the
  default; safe on the already-seeded hosted database and on re-runs). No exposed-schema change.

## What is in this release

**For DRDA staff**
- New menu entry **Schemes** (Livelihoods): every scheme of the state catalogue (34 farm and 17 non-farm strategic
  targets, 13 credit fund lines), filters by category, sector, who it reaches and whether the district runs it. Facts
  SERP has not supplied (sector, who it reaches, funding source, eligibility) say **Not supplied by SERP yet**.
- **Scheme page:** facts, stages (e.g. *Identified → Achieved*), the district's setting, and **targets vs achievement**
  for the whole district and each mandal, for a financial year or a quarter.
- **District Admin** (and State Admin) **enables or disables** a scheme for the district, with a local name and a reason.
- **DPM, Module Admin, District Admin** set a **target** in two steps (period and place, then the number and its
  source); nothing is filled in. **PD, DPM, Module Admin** verify someone else's target; a change puts it back to
  *Reported*.
- **Achievement is never typed:** it comes from the scheme's figures (*Aggregate figures*) with their trust badge and
  source row, and later from counted project units.
- The **Strategic targets** board shows a *District target {year}* column next to the SERP figures.
- KB: `docs/kb/schemes.{en,te}.md` (`helpKey: schemes.catalogue`, `schemes.targets`).

**For administrators**
- New permissions (ROLE_PERMISSION_MATRIX §3): `proj.programme.read`, `proj.programme.manage`,
  `proj.programme_district.manage`, `proj.target.read`, `proj.target.set`, `proj.target.verify`; module `schemes`.
- Three **delegable** powers (DATABASE_DESIGN §7.2): `programme.enable` (State Admin, District Admin),
  `target.set` (State Admin, District Admin, DPM, Module Admin), `programme.catalogue.manage` (**not delegated**: the
  Super Admin alone edits the state catalogue until delegating it). A district `deny` row removes a power in one district.
- *Administration → Scheme catalogue (state)*: the state master list; add a scheme (a catalogue row, not code) or edit
  names and facts, each fact with its source.

**For developers**
- DATABASE_DESIGN §14.1.3. Additive columns on `proj.programmes`; new `proj.programme_districts`, `proj.targets`;
  `proj.programme_achievement` and the **hook** `proj.programme_unit_counts` (stub; to be replaced after the project
  spine merge, see `modules/schemes/README.md`). The two `proj.programmes` write policies were **altered** (not dropped):
  `proj.programme.manage` + delegated `programme.catalogue.manage` instead of `has_full_control()` (unchanged for the Super
  Admin). No existing function changed signature.
- Portal: `/d/{d}/schemes/**`, `server/schemes.ts`, `actions/schemes.ts`, `lib/scheme-forms.ts`, `lib/schemes-view.ts`,
  `components/schemes/*`; `@serp/db/schemes`; `TargetsBoard` takes an optional `targets` prop.
- Existing pgTAP files `030_rls_core` and `080_seed_catalogue` now count only the foundation delegation capabilities
  (they had a literal total of 7 all-district rows).

## Tests (actual results, 28-Nov-2026)

See the branch report: `pnpm verify`, `pnpm db:test` (pgTAP `190_schemes_targets`: 153 assertions), Vitest
(`schemes-view.test.ts`), Playwright `schemes.spec.ts` (9 tests incl. axe and screenshots desktop + phone, te + en) and
the full portal suite on ports 3161/3162.

## Not in this release

Category tree `config.categories` (#120), unit-based achievement (#126, after the spine merge), mandal figure entry
(#129), withdrawing / approving targets (#130), stage editing (#131), APM / District Coordinator target setting (#123),
linking public scheme pages to the catalogue (#128). The public site is unchanged.
