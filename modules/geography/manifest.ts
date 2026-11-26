import { defineModule } from '@serp/module-sdk';

/**
 * geography (ARCHITECTURE §6 row 2; PORTAL_SCREEN_INVENTORY §2 "District & Geography"): mandals and villages of
 * the district from geo.geo_units, limited by RLS to the user's geography scope (authz.can_reach).
 */
export default defineModule({
  key: 'geography',
  version: '0.2.0',
  permissions: ['geo.unit.read'],
  nav: [
    {
      id: 'geography.units',
      group: 'administration',
      labelKey: 'nav.items.geography',
      icon: 'map',
      href: '/geography',
      permission: 'geo.unit.read',
      order: 10,
      // Interim phone tab until My tasks / Projects / Reports / Approvals / Groups exist (DESIGN_DIRECTION §5.1.1).
      tabPriority: 20,
      helpKey: 'portal.geography',
    },
  ],
});
