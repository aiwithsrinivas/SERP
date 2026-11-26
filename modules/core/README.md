# Module: core (`@serp/module-core`)

The district home (ARCHITECTURE §6 row 1). Until business modules contribute widgets, the dashboard shows an honest
empty state and no figures (CLAUDE.md principle 7).

| | |
|---|---|
| **Manifest** | `manifest.ts`: nav `core.dashboard` (`''` = `/d/[district]`, permission `core.district.read`, `home: true`) |
| **RPC** | `portal.my_context()` (profile, assignments, districts and effective permissions for this session) |
| **helpKey** | `portal.dashboard` |
