import { defineModule } from '@serp/module-sdk';

/**
 * fieldapp (MOBILE_ARCHITECTURE §1 step A, §6; ADR-09; DATABASE_DESIGN §8, slice 1): the installable field app at
 * /f/{district} (same origin, session and RLS as the portal) with an offline outbox replayed through POST /f/api/sync, and
 * the portal's Sync monitor. Two sidebar entries under Field operations: "Open the field app" (fieldapp.use) and
 * "Sync monitor" (fieldapp.sync.monitor). The database decides every row (field.sync_log RLS, portal.fieldapp_*). Never a
 * role-name check.
 */
export default defineModule({
  key: 'fieldapp',
  version: '0.1.0',
  permissions: ['fieldapp.use', 'fieldapp.sync.monitor'],
  nav: [
    {
      id: 'fieldapp.open',
      group: 'field_ops',
      labelKey: 'nav.items.fieldApp',
      icon: 'phone',
      href: '/field-app',
      permission: 'fieldapp.use',
      order: 10,
      helpKey: 'fieldapp.app',
    },
    {
      id: 'fieldapp.sync',
      group: 'field_ops',
      labelKey: 'nav.items.fieldSync',
      icon: 'sync',
      href: '/field-sync',
      permission: 'fieldapp.sync.monitor',
      order: 20,
      helpKey: 'fieldapp.monitor',
    },
  ],
});
