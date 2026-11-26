import { defineModule } from '@serp/module-sdk';

/**
 * programmes (ADR-17; PORTAL_SCREEN_INVENTORY §2 #12 "Strategic targets board", #14 "Aggregate report entry";
 * DATABASE_DESIGN §14.1.1): the strategic-targets board and the aggregate figures of the district, each figure with its
 * source and trust level. Both entries need proj.aggregate.read; recording needs proj.aggregate.create and verifying
 * proj.aggregate.verify, checked again by RLS and proj.tg_aggregate_guard. Never a role-name check.
 */
export default defineModule({
  key: 'programmes',
  version: '0.1.0',
  permissions: ['proj.aggregate.read', 'proj.aggregate.create', 'proj.aggregate.verify'],
  nav: [
    {
      id: 'programmes.targets',
      group: 'livelihoods',
      labelKey: 'programmes.nav.targets',
      icon: 'target',
      href: '/targets',
      permission: 'proj.aggregate.read',
      order: 20,
      helpKey: 'programmes.targets',
    },
    {
      id: 'programmes.figures',
      group: 'data_reports',
      labelKey: 'programmes.nav.figures',
      icon: 'chart',
      href: '/figures',
      permission: 'proj.aggregate.read',
      order: 20,
      helpKey: 'programmes.figures',
    },
  ],
});
