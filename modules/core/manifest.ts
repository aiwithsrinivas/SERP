import { defineModule } from '@serp/module-sdk';

/**
 * core (ARCHITECTURE §6 row 1): the district home. The dashboard shows an honest empty state until business
 * modules contribute widgets (DESIGN_DIRECTION §5.2). Permission codes come from iam.permissions.
 */
export default defineModule({
  key: 'core',
  version: '0.2.0',
  permissions: ['core.district.read'],
  nav: [
    {
      id: 'core.dashboard',
      group: 'overview',
      labelKey: 'nav.items.dashboard',
      icon: 'dashboard',
      href: '',
      permission: 'core.district.read',
      order: 10,
      home: true,
      helpKey: 'portal.dashboard',
    },
  ],
});
