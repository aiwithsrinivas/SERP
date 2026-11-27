import { defineModule } from '@serp/module-sdk';

/**
 * work (ADR-18; CORE_FOUNDATION §14.7; DATABASE_DESIGN §8.1, slice 1): one task model for the whole platform. Manual tasks,
 * tasks from recurring templates (the reporting calendar) and from project milestones; watchers; reminder rules (platform
 * default + delegated district override); in-app reminders and the escalation ladder, run by the job work.run_due. One sidebar
 * entry (My tasks) shown by its permission code; inside, every action checks its own code and the database decides (RLS + the
 * guards of work.*). Never a role-name check.
 */
export default defineModule({
  key: 'work',
  version: '0.1.0',
  permissions: [
    'work.task.mine', 'work.task.read', 'work.task.create', 'work.task.update', 'work.task.assign', 'work.template.manage',
    'work.reminder_rule.manage', 'work.escalation.receive', 'work.escalation.top',
  ],
  nav: [
    {
      id: 'work.tasks',
      group: 'field_ops',
      labelKey: 'tasks.navLabel',
      icon: 'checklist',
      href: '/tasks',
      permission: 'work.task.mine',
      order: 10,
      helpKey: 'tasks.my-tasks',
    },
  ],
});
