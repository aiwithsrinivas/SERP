import { defineModule } from '@serp/module-sdk';

/**
 * identity (ARCHITECTURE §6 row 3; PORTAL_SCREEN_INVENTORY §2 "Staff & Users"): role assignments in scope, Add user
 * (the administrator creates the account with a temporary password; ROLE_PERMISSION_MATRIX §1.3) and invitations (now
 * the secondary option, reached from Staff & users). Adding and inviting need iam.user.invite plus the delegated
 * capability user.manage and a grantable role, all checked in the database (iam.invitations RLS); managing an account
 * (reset password, deactivate) needs iam.user.update over the user (authz.can_update_profile). The portal only hides
 * what the user cannot do.
 */
export default defineModule({
  key: 'identity',
  version: '0.3.0',
  permissions: ['iam.assignment.read', 'iam.user.read', 'iam.user.invite', 'iam.user.update'],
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
      id: 'identity.add_user',
      group: 'administration',
      labelKey: 'nav.items.addUser',
      icon: 'userPlus',
      href: '/staff/new',
      permission: 'iam.user.invite',
      order: 30,
      tabPriority: 10,
      helpKey: 'portal.add-user',
    },
  ],
});
