import { defineModule } from '@serp/module-sdk';

/**
 * chc (ARCHITECTURE §6; PORTAL_SCREEN_INVENTORY §2 #9c "Agri operations"; DATABASE_DESIGN §14.4.1, slice 1): Custom
 * Hiring Centres with their equipment, rate card, staff-entered hire log and maintenance. One sidebar entry, shown with
 * chc.centre.read; inside, every action checks its own permission code and the database decides (RLS + the trust
 * guard core.tg_trust_verify_guard). Never a role-name check. A separate module from ifc so a district can run one
 * without the other (own schema, permissions and core.modules row).
 */
export default defineModule({
  key: 'chc',
  version: '0.1.0',
  permissions: ['chc.centre.read', 'chc.centre.create', 'chc.centre.update', 'chc.centre.verify'],
  nav: [
    {
      id: 'chc.centres',
      group: 'fpo_agri',
      labelKey: 'chc.nav',
      icon: 'tractor',
      href: '/chc',
      permission: 'chc.centre.read',
      order: 20,
      helpKey: 'chc.centres',
    },
  ],
});
