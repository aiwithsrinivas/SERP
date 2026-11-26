import { defineModule } from '@serp/module-sdk';

/**
 * market (ARCHITECTURE §6 row 33; PORTAL_SCREEN_INVENTORY §2 #9d "Produce & buyers"; DATABASE_DESIGN §14.6.1, slice 1): the
 * buyer hub. Lots with hidden producers (checked by the APM, published by the PD on the public "For buyers" pages),
 * staff-entered purchase enquiries, matching and the introduction, and the buyer registry. One sidebar entry, shown with
 * mkt.lot.read; inside, every section and action checks its own permission code and the database decides (RLS and the
 * guards mkt.tg_lot_guard / mkt.tg_enquiry_guard). Never a role-name check.
 */
export default defineModule({
  key: 'market',
  version: '0.1.0',
  permissions: [
    'mkt.lot.read', 'mkt.lot.create', 'mkt.lot.update', 'mkt.lot.check', 'mkt.lot.publish',
    'mkt.enquiry.read', 'mkt.enquiry.create', 'mkt.enquiry.update', 'mkt.enquiry.match', 'mkt.enquiry.reveal',
    'mkt.buyer.read', 'mkt.buyer.manage', 'mkt.commodity.manage',
  ],
  nav: [
    {
      id: 'market.hub',
      group: 'fpo_agri',
      labelKey: 'market.nav',
      icon: 'store',
      href: '/market',
      permission: 'mkt.lot.read',
      order: 30,
      helpKey: 'market.hub',
    },
  ],
});
