import { defineModule } from '@serp/module-sdk';

/**
 * core (ARCHITECTURE §6 row 1): the district home. The dashboard shows an honest empty state until business
 * modules contribute widgets (DESIGN_DIRECTION §5.2). Permission codes come from iam.permissions.
 * Settings (DATABASE_DESIGN §7.1-§7.3): the district's settings, platform defaults (shown only when the database says the
 * user may write them), designations and the delegation overview (core.delegation.read). Which setting a role may change is
 * data (config.setting_definitions + core.delegation_policies), decided by authz.can_write_setting.
 * Platform Control (DATABASE_DESIGN §3.5, ADR-26): districts, modules per district, feature flags and maintenance mode.
 */
export default defineModule({
  key: 'core',
  version: '0.4.0',
  permissions: [
    'core.district.read', 'core.setting.read', 'core.delegation.read', 'core.module.enable',
    'platform.district.manage', 'platform.module.manage', 'platform.feature_flag.manage', 'platform.maintenance.manage',
  ],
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
    {
      // Platform Control (ADR-26): Super Admin only (platform.* is never bundled into other roles). The module screen inside
      // also opens with core.module.enable (State Admin), reached from Settings.
      id: 'core.platform',
      group: 'administration',
      labelKey: 'nav.items.platform',
      icon: 'shield',
      href: '/platform',
      permission: 'platform.district.manage',
      order: 98,
      helpKey: 'core.platform',
    },
  ],
});
