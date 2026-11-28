import { defineModule } from '@serp/module-sdk';

/**
 * dashboard (ROLE_PERMISSION_MATRIX §5, DATABASE_DESIGN §14.1.1, §14.1.5): role default dashboards. The district home
 * (`core.dashboard`, href '') draws the first config.dashboards row whose view permission the user holds in the
 * district, from the published layout for that district (district variant beats the state template); slice 1 has the
 * District overview (PD template) behind dashboard.district.view. Never a role-name check: other roles keep the honest
 * empty state until their template is built.
 * Dashboard designer (Phase 6): `/dashboards` for holders of dashboard.layout.manage. Changing a layout also needs an
 * allow for the delegated capability dashboard.customise (core.delegation_policies), decided in the database.
 */
export default defineModule({
  key: 'dashboard',
  version: '0.1.0',
  permissions: ['dashboard.district.view', 'dashboard.layout.manage'],
  nav: [
    {
      id: 'dashboard.designer',
      group: 'administration',
      labelKey: 'nav.items.dashboardDesigner',
      icon: 'chart',
      href: '/dashboards',
      permission: 'dashboard.layout.manage',
      order: 85,
      helpKey: 'dashboard.designer',
    },
  ],
});
