# ADR-26: Platform Control lives under the district shell; module lifecycle and maintenance are enforced in the database by a restrictive helper

- **Status:** Accepted for Wave 4 (Platform Control slice), local only. Revisit when the rollout of #370 / #371 is done.
- **Date:** 30-Nov-2026 (Wave 4)
- **Builds on:** ADR-04 (district in the portal URL), ADR-05 (permission codes), ADR-11 (Super Admin and delegation),
  ADR-21 (authz semantics), ADR-22 (one RPC surface)

## Context

PLATFORM_CONTROL_INTEGRATIONS_AI §1.1, §1.2 and §6 ask for a Super Admin area (districts, modules globally and per
district, feature flags, maintenance mode) and a module lifecycle `enabled → disabled (hidden, data kept) → archived
(read-only)`. Until now `core.district_modules` existed but nothing read it: every module showed in every district and
nothing stopped writes. Maintenance mode had no design beyond its name. Two choices had to be made: **where** the screens
live, and **how** a module's state and maintenance are enforced without editing every module's policies at once.

## Decision

1. **Place: `/d/{district}/platform/**`.** The Platform Control section sits inside the district shell (its own
   `layout.tsx` with `SectionMessages section="platform"`, tabs Overview · Districts · Modules · Feature flags ·
   Maintenance), next to `/settings`. Reasons: the shell, the district switcher, the session guard and the per-district
   permission set (portal.my_context) are reused as they are; the module and flag screens act on "a district" and the URL
   already names one (a picker `?d=` chooses another); no second shell or layout tree. The nav entry is the core manifest
   item `core.platform` with permission `platform.district.manage`, which only the Super Admin template holds, so the entry
   appears only for `platform.*` holders. The Modules tab also opens for `core.module.enable` holders (State Admin; District
   Admin read-only unless delegated) and is linked from Settings. A global `/platform` outside the district was rejected:
   it needs a separate shell and navigation for one role.
2. **"No row = enabled".** `core.district_modules` keeps its meaning: a district without a row runs the module. Disabling or
   archiving writes a row; core modules (`core.modules.is_core`) are always enabled. Onboarding writes explicit rows for
   every non-core module (enabled for the configured default list plus dependencies, disabled for the rest).
3. **Dependencies in the database.** The guard trigger `district_modules_20_guard` refuses enabling a module whose
   `depends_on` modules are not enabled, archiving one that an enabled module needs, and disabling one that an enabled or
   archived module needs (SQLSTATE 23514). It also stops the database owner.
4. **Write enforcement by one helper, as RESTRICTIVE policies.** `authz.module_writable(module_key, district_id)` = the
   module is enabled in the district **and** no read-only maintenance applies to the caller. It is added as a restrictive
   insert / update policy (`<table>_module_ins`, `<table>_module_upd`) to the tables of the buyer hub (`mkt.*`, 5 tables)
   and the CHC register (`chc.*`, 5 tables) as the pattern. Restrictive policies AND with the existing permissive ones, so
   no existing policy is edited and reads are unchanged. Disabled and archived modules are read-only for everyone,
   including the Super Admin (who re-enables the module to write). The other modules follow one migration per module
   (OPEN_DECISIONS #370).
5. **Routes and navigation.** The proxy forwards the requested path in `x-serp-path` (always overwritten).
   `requireDistrict` maps the path to the module of the longest matching manifest nav item (`moduleOfPath`) and refuses a
   page of a **disabled** module with `forbidden()`; `forbidden.tsx` then says "Module not enabled in this district" (HTTP
   403, not a crash). The shell builds the navigation from `enabledManifests(disabled)`. Archived modules stay visible.
6. **Maintenance: banner + portal block + database guard on the pattern tables, not in `authz.can`.** Settings
   `platform.maintenance.mode` (`off · banner · read_only`) and the notice text, platform and district rows, the stronger
   applies (`core.maintenance_mode`). The district layout shows a banner; `requireDistrict` refuses **every server action**
   of the district while read-only maintenance applies to the user (the Super Admin is exempt). In the database the check
   runs inside `authz.module_writable`, so the pattern tables refuse writes. Putting it into `authz.can` was rejected for
   now: `authz.can` cannot tell a read from a write (several select policies call it with non-read codes, e.g.
   `iam.user.invite`), so a guard there would hide data, and it runs per row in every policy. The next step is the same
   restrictive policy on every module table (#371).
7. **Feature flags** are a separate table `core.feature_flags` (global row + optional district rows, boolean only),
   resolved by `core.feature_enabled`; the portal reads them through `featureEnabled(be, key, district)`.

## Consequences

- One place to look for platform switches; State Admins manage modules from the same screen without seeing the rest.
- Module and maintenance rules are data and are enforced where the data is, but only for the pattern modules today; until
  #370 / #371 are done, the portal-side block (routes and server actions) is the only stop for other modules' writes
  during read-only maintenance, and a disabled module's other tables are protected only by the route guard.
- Each new module table should add the two restrictive policies in its own migration (pgTAP 332 shows the pattern).
- The proxy header is a UI aid, not a security boundary: a spoofed header is overwritten, and RLS decides writes anyway.
