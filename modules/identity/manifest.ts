import { defineModule } from '@serp/module-sdk';

/**
 * identity (ARCHITECTURE §6 row 3; PORTAL_SCREEN_INVENTORY §2 "Staff & Users"): role assignments in scope and
 * invitations. Inviting needs iam.user.invite plus the delegated capability user.manage, both checked in the
 * database (iam.invitations RLS); the portal only hides what the user cannot do.
 */
export default defineModule({
  key: 'identity',
  version: '0.2.0',
  permissions: ['iam.assignment.read', 'iam.user.read', 'iam.user.invite'],
  nav: [
    {
      id: 'identity.staff',
      group: 'administration',
      labelKey: 'nav.items.staff',
      icon: 'users',
      href: '/staff',
      permission: 'iam.assignment.read',
      order: 20,
      tabPriority: 30,
      helpKey: 'portal.staff',
    },
    {
      id: 'identity.invite',
      group: 'administration',
      labelKey: 'nav.items.invite',
      icon: 'userPlus',
      href: '/staff/invite',
      permission: 'iam.user.invite',
      order: 30,
      tabPriority: 10,
      helpKey: 'portal.invite',
    },
  ],
});
