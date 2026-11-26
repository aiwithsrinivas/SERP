import { defineModule } from '@serp/module-sdk';

/**
 * ifc (ARCHITECTURE §6; PORTAL_SCREEN_INVENTORY §2 #9c "Agri operations"; DATABASE_DESIGN §14.5.1, slice 1): Integrated
 * Farming Clusters with their areas, quarterly action plan, achievements, Livelihood Service Centre and service log.
 * One sidebar entry, shown with ifc.cluster.read; every action checks its own permission code and the database decides.
 * Never a role-name check.
 */
export default defineModule({
  key: 'ifc',
  version: '0.1.0',
  permissions: ['ifc.cluster.read', 'ifc.cluster.create', 'ifc.cluster.update', 'ifc.cluster.verify'],
  nav: [
    {
      id: 'ifc.clusters',
      group: 'fpo_agri',
      labelKey: 'ifc.nav',
      icon: 'sprout',
      href: '/ifc',
      permission: 'ifc.cluster.read',
      order: 10,
      helpKey: 'ifc.clusters',
    },
  ],
});
