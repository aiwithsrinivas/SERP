import { defineModule } from '@serp/module-sdk';

/**
 * field (DATABASE_DESIGN §7.4, §8.2; MOBILE_ARCHITECTURE §6.1): field visits, field reports filled in from versioned forms
 * (the minimal form registry), IFC consolidated reports, evidence files and the review of reports. Three sidebar entries,
 * each shown by its permission code: Field work (field.report.read: supervisors and reviewers), My field reports
 * (field.report.create: CRPs and IFC Anchors, who see only their own reports and visits) and Field reports to review
 * (field.report.verify). Inside, every action checks its own code and the database decides (RLS + the field guards).
 * Forms (Wave 4 form builder, DATABASE_DESIGN §7.4.1): the district's own forms and the state forms, built and published
 * on the Forms screens; shown with field.form.manage (who may change which form is decided by the database:
 * authz.can_manage_forms, i.e. the permission plus the delegated forms.manage). Never a role-name check.
 */
export default defineModule({
  key: 'field',
  version: '0.1.0',
  permissions: [
    'field.visit.read', 'field.visit.create', 'field.report.read', 'field.report.create', 'field.report.verify', 'field.evidence.read',
    'field.evidence.create', 'config.form.manage', 'field.form.manage',
  ],
  nav: [
    {
      id: 'field.overview',
      group: 'field_ops',
      labelKey: 'field.navLabel',
      icon: 'clipboard',
      href: '/field',
      permission: 'field.report.read',
      order: 10,
      helpKey: 'field.reports',
    },
    {
      id: 'field.mine',
      group: 'field_ops',
      labelKey: 'field.mineNavLabel',
      icon: 'clipboard',
      href: '/field/mine',
      permission: 'field.report.create',
      order: 20,
      tabPriority: 30,
      helpKey: 'field.reports',
    },
    {
      id: 'field.review',
      group: 'approvals',
      labelKey: 'field.reviewNavLabel',
      icon: 'shield',
      href: '/field/review',
      permission: 'field.report.verify',
      order: 20,
      helpKey: 'field.reports',
    },
    {
      id: 'field.forms',
      group: 'administration',
      labelKey: 'nav.items.forms',
      icon: 'checklist',
      href: '/forms',
      permission: 'field.form.manage',
      order: 85,
      helpKey: 'field.forms',
    },
  ],
});
