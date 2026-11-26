# Module: geography (`@serp/module-geography`)

District, mandal and village browser over the LGD geography master (ARCHITECTURE §6 row 2; DATABASE_DESIGN §3.1).

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `geography.units` (`/geography`, permission `geo.unit.read`; interim phone tab) |
| **Tables** | `geo.geo_units` (RLS `authz.can_reach('geo.unit.read', …)`: own scope plus its ancestors) |
| **RPC** | `portal.district_geo(code, parent_id)`, `portal.geo_unit(code, id)` (security invoker) |
| **Screens** | `/d/[district]/geography` (mandals), `/d/[district]/geography/[mandal]` (villages; a mandal outside scope = 403) |
| **helpKey** | `portal.geography` |
| **Data** | LGD snapshot, `trust_level = reference`, shown with its source line |
| **Tests** | pgTAP `040_rls_geo`, `110_portal_rpc`; Playwright `e2e/access.spec.ts` (APM sees only own mandal) |
