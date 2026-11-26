import { defineModule } from '@serp/module-sdk';

/**
 * exchange (ARCHITECTURE §6; PORTAL_SCREEN_INVENTORY §2 #18, slice 1): the Data Exchange Centre of a district (templates,
 * upload -> map -> validate -> match -> preview -> commit, batch history, rollback while untouched). Shown with
 * exchange.import.read; running and committing need their own codes, checked again in the database (DATABASE_DESIGN §9.1).
 */
export default defineModule({
  key: 'exchange',
  version: '0.1.0',
  permissions: ['exchange.import.read', 'exchange.import.run', 'exchange.import.commit'],
  nav: [
    {
      id: 'exchange.centre',
      group: 'data_reports',
      labelKey: 'exchange.navLabel',
      icon: 'upload',
      href: '/exchange',
      permission: 'exchange.import.read',
      order: 30,
      helpKey: 'exchange.centre',
    },
  ],
});
