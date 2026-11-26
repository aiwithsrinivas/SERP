import { defineModule } from '@serp/module-sdk';

/**
 * schemes (ADR-17; PORTAL_SCREEN_INVENTORY §2 #14 "Scheme registry · Scheme detail · Targets setting"; DATABASE_DESIGN
 * §14.1.3): the scheme catalogue (state master, CLAUDE.md principle 5: schemes are data), which schemes the district runs,
 * and targets per scheme × place × period with achievement computed from figures or units (never typed).
 * The district entry needs proj.programme.read; the state master view (Administration) needs proj.programme.manage, and
 * editing it also the delegated programme.catalogue.manage (Super Admin only until delegated). Delegable capabilities (DATABASE_DESIGN §7.2), checked in the database with
 * authz.delegated next to the permission: `programme.enable` (proj.programme_district.manage), `target.set`
 * (proj.target.set) and `programme.catalogue.manage` (proj.programme.manage). Never a role-name check.
 */
export default defineModule({
  key: 'schemes',
  version: '0.1.0',
  permissions: [
    'proj.programme.read', 'proj.programme.manage', 'proj.programme_district.manage',
    'proj.target.read', 'proj.target.set', 'proj.target.verify',
  ],
  nav: [
    {
      id: 'schemes.catalogue',
      group: 'livelihoods',
      labelKey: 'schemes.nav.catalogue',
      icon: 'sprout',
      href: '/schemes',
      permission: 'proj.programme.read',
      order: 15,
      helpKey: 'schemes.catalogue',
    },
    {
      id: 'schemes.state',
      group: 'administration',
      labelKey: 'schemes.nav.state',
      icon: 'settings',
      href: '/schemes/catalogue',
      permission: 'proj.programme.manage',
      order: 50,
      helpKey: 'schemes.catalogue',
    },
  ],
});
