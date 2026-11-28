import { defineModule } from '@serp/module-sdk';

/**
 * core (ARCHITECTURE §6 row 1): the district home. The dashboard shows an honest empty state until business
 * modules contribute widgets (DESIGN_DIRECTION §5.2). Permission codes come from iam.permissions.
 * Settings (DATABASE_DESIGN §7.1-§7.3): the district's settings, platform defaults (shown only when the database says the
 * user may write them), designations and the delegation overview (core.delegation.read). Audit explorer (audit.event.read) and
 * recycle bin (core.recycle.restore), DATABASE_DESIGN §11.1-§11.2: what each reader sees is decided by audit.reader_mode and
 * each table's RLS and guards. Which setting a role may change is
 * data (config.setting_definitions + core.delegation_policies), decided by authz.can_write_setting.
 * Platform Control (DATABASE_DESIGN §3.5, ADR-26): districts, modules per district, feature flags and maintenance mode.
 */
export default defineModule({
  key: 'core',
  version: '0.5.0',
  permissions: [
    'core.district.read', 'core.setting.read', 'core.delegation.read', 'core.module.enable', 'audit.event.read', 'core.recycle.restore',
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
    {
      id: 'core.audit',
      group: 'administration',
      labelKey: 'nav.items.audit',
      icon: 'clipboard',
      href: '/audit',
      permission: 'audit.event.read',
      order: 96,
      helpKey: 'core.audit',
    },
    {
      id: 'core.recycle_bin',
      group: 'administration',
      labelKey: 'nav.items.recycleBin',
      icon: 'folder',
      href: '/recycle-bin',
      permission: 'core.recycle.restore',
      order: 97,
      helpKey: 'core.recycle_bin',
    },
  ],
});
