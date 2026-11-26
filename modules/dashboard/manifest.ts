import { defineModule } from '@serp/module-sdk';

/**
 * dashboard (ROLE_PERMISSION_MATRIX §5, DATABASE_DESIGN §14.1.1): role default dashboards. The district home
 * (`core.dashboard`, href '') draws the first config.dashboards row whose view permission the user holds in the
 * district; slice 1 has the District overview (PD template) behind dashboard.district.view. No nav item of its own and
 * never a role-name check: other roles keep the honest empty state until their template is built.
 */
export default defineModule({
  key: 'dashboard',
  version: '0.1.0',
  permissions: ['dashboard.district.view'],
  nav: [],
});
