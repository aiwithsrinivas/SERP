import { defineModule } from '@serp/module-sdk';

/**
 * institutions (ARCHITECTURE §6; PORTAL_SCREEN_INVENTORY §2 #4-9, slice 1): the Institution Registry of a district (SHG,
 * VO, CLF, MS, ZS, FPO, FPG). One sidebar entry shown with inst.institution.read; the per-type lists inside the section
 * come from configuration (inst.institution_types), never from code. Every action checks its own permission code and the
 * database decides (RLS + rule triggers, DATABASE_DESIGN §4.5). Never a role-name check.
 */
export default defineModule({
  key: 'institutions',
  version: '0.1.0',
  permissions: ['inst.institution.read', 'inst.institution.create', 'inst.institution.update', 'inst.institution.verify'],
  nav: [
    {
      id: 'institutions.registry',
      group: 'institutions',
      labelKey: 'institutions.navLabel',
      icon: 'users',
      href: '/institutions',
      permission: 'inst.institution.read',
      order: 10,
      tabPriority: 40,
      helpKey: 'institutions.registry',
    },
  ],
});
