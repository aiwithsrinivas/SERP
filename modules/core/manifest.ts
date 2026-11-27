import { defineModule } from '@serp/module-sdk';

/**
 * core (ARCHITECTURE §6 row 1): the district home. The dashboard shows an honest empty state until business
 * modules contribute widgets (DESIGN_DIRECTION §5.2). Permission codes come from iam.permissions.
 * Settings (DATABASE_DESIGN §7.1-§7.3): the district's settings, platform defaults (shown only when the database says the
 * user may write them), designations and the delegation overview (core.delegation.read). Which setting a role may change is
 * data (config.setting_definitions + core.delegation_policies), decided by authz.can_write_setting.
 */
export default defineModule({
  key: 'core',
  version: '0.3.0',
  permissions: ['core.district.read', 'core.setting.read', 'core.delegation.read'],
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
    {
      id: 'core.settings',
      group: 'administration',
      labelKey: 'nav.items.settings',
      icon: 'settings',
      href: '/settings',
      permission: 'core.setting.read',
      order: 90,
      helpKey: 'core.settings',
    },
    {
      id: 'core.delegation',
      group: 'administration',
      labelKey: 'nav.items.delegation',
      icon: 'shield',
      href: '/settings/delegation',
      permission: 'core.delegation.read',
      order: 95,
      helpKey: 'core.delegation',
    },
  ],
});
