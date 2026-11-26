import { defineModule } from '@serp/module-sdk';

/**
 * content (ARCHITECTURE §6; PORTAL_SCREEN_INVENTORY §2 #19 "Public Website Manager", slice 1): the district public
 * website's offices, who's who, pages, updates, published figures, approval queue, preview and site details.
 * One sidebar entry, shown with content.page.read; inside the section every action checks its own permission code and
 * the database decides (RLS + content.tg_workflow_guard, DATABASE_DESIGN §10.2). Never a role-name check.
 */
export default defineModule({
  key: 'content',
  version: '0.1.0',
  permissions: [
    'content.page.read', 'content.page.create', 'content.page.update', 'content.page.approve', 'content.publish',
    'analytics.figure.read', 'analytics.figure.publish', 'core.district.update',
  ],
  nav: [
    {
      id: 'content.website',
      group: 'public_site',
      labelKey: 'nav.items.website',
      icon: 'globe',
      href: '/website',
      permission: 'content.page.read',
      order: 10,
      helpKey: 'content.website',
    },
  ],
});
