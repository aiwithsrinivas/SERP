# @serp/module-sdk

`defineModule` and navigation composition from module manifests (ARCHITECTURE §5.2, ADR-17).

- `defineModule(manifest)` validates a manifest: item ids prefixed by the module key, permission codes declared by the
  module, portal-relative hrefs, known icons. A role name in place of a permission code fails.
- `buildNav(manifests, permissions)` returns groups in platform order (`NAV_GROUPS`, PORTAL_SCREEN_INVENTORY §2.2) with only
  the permitted items; empty groups disappear.
- `buildTabBar(groups, 3)` returns the phone tab bar: Home + the first three permitted tab candidates (`tabPriority`);
  the portal adds Menu (DESIGN_DIRECTION §5.1.1). Built from permissions, never role names.
- `activeItemId(groups, subPath)` returns the item owning a path (longest href wins).

Tests: `pnpm --filter @serp/module-sdk test` (synthetic manifests); the installed manifests are tested in
`apps/portal/test/manifests-nav.test.ts`.
