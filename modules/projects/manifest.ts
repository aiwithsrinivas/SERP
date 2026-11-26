import { defineModule } from '@serp/module-sdk';

/**
 * projects (ADR-17; CORE_FOUNDATION §1-§13; DATABASE_DESIGN §14.1.2, slice 1): the project spine (projects from versioned
 * templates, legs, units, the tracking history with its review queue, milestones, assignments and typed links) and the
 * women-entrepreneur pipeline, which is DATA on the same spine (a template whose units are individual enterprises), not a
 * module of its own. Three sidebar entries, each shown by its permission code; inside, every action checks its own code
 * and the database decides (RLS + the spine's guards). Never a role-name check.
 */
export default defineModule({
  key: 'projects',
  version: '0.1.0',
  permissions: [
    'proj.project.read', 'proj.project.create', 'proj.project.update', 'proj.unit.read', 'proj.unit.create', 'proj.unit.update',
    'proj.event.create', 'proj.event.review',
  ],
  nav: [
    {
      id: 'projects.projects',
      group: 'overview',
      labelKey: 'projects.navLabel',
      icon: 'folder',
      href: '/projects',
      permission: 'proj.project.read',
      order: 20,
      helpKey: 'projects.register',
    },
    {
      id: 'projects.entrepreneurs',
      group: 'livelihoods',
      labelKey: 'entrepreneurs.navLabel',
      icon: 'briefcase',
      href: '/entrepreneurs',
      permission: 'proj.unit.read',
      order: 30,
      helpKey: 'entrepreneurs.pipeline',
    },
    {
      id: 'projects.review',
      group: 'approvals',
      labelKey: 'projects.reviewNavLabel',
      icon: 'shield',
      href: '/projects/review',
      permission: 'proj.event.review',
      order: 10,
      helpKey: 'projects.register',
    },
  ],
});
