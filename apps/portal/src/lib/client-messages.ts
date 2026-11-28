/**
 * Which message namespaces reach the BROWSER (performance, OPEN_DECISIONS #166). Server components translate with the
 * whole catalogue on the server; only client components need messages in the page payload. The root layout sends the
 * base set, and each section's layout adds what its client components use (forms, actions, the collection toolbar).
 * Before this, every page carried both full catalogues' worth of one locale (en ≈ 135 KB, te ≈ 258 KB of JSON).
 * Pure: unit-tested in test/collection.test.ts.
 */

/** Used on every page: shell bits, sign-in, error pages and the collection toolbar. */
export const BASE_NAMESPACES = ['common', 'auth', 'nav', 'shell', 'portal', 'collection'] as const;

/** Per section (route segment under /d/[district]): the namespaces (or dotted sub-trees) its client components use. */
export const SECTION_NAMESPACES = {
  chc: ['chc', 'website.form'],
  ifc: ['chc', 'ifc', 'website.form'],
  institutions: ['institutions', 'chc.shared', 'website.form'],
  market: ['market', 'chc.shared', 'website.form'],
  projects: ['projects', 'chc.shared', 'website.form'],
  entrepreneurs: ['entrepreneurs', 'projects', 'chc.shared', 'website.form'],
  exchange: ['exchange', 'website.form'],
  website: ['website', 'chc.shared.link', 'recycleBin.productDelete', 'recycleBin.errors'],
  figures: ['programmes', 'website.form'],
  schemes: ['schemes', 'programmes', 'chc.shared', 'website.form'],
  staff: ['invite', 'staff', 'users'],
  settings: ['settings'],
  // Field visits and reports: the form renderer (forms), pickers (chc.shared) and the review / upload forms (field).
  field: ['field', 'forms', 'chc.shared', 'website.form'],
  tasks: ['tasks', 'chc.shared', 'website.form'],
  // Outside /d/[district]: the forced password change after Add user / Reset password ((auth)/password).
  password: ['users.change'],
  // The installable field app (/f/[district], route group (field-app)): outbox, sync status, update, visit and report
  // forms, My tasks, sign-out guard; the shared form renderer (forms) and the field vocabulary (field: purposes, subjects).
  fieldApp: ['fieldApp', 'forms', 'field'],
  // Platform Control (/d/[district]/platform; ADR-26): district, onboarding, module, flag and maintenance forms.
  platform: ['platform'],
  // Audit explorer (/d/[district]/audit) and recycle bin (/d/[district]/recycle-bin): restore / permanent-delete forms.
  audit: ['audit'],
  recycleBin: ['recycleBin'],
  // Forms (the form builder, DATABASE_DESIGN §7.4.1): the builder, its dialogs and the live preview with the real FormRenderer (forms).
  forms: ['formBuilder', 'forms'],
  // Dashboard designer (/d/[district]/dashboards): the action buttons and the widget settings form.
  dashboards: ['dashboardDesigner'],
} as const satisfies Record<string, readonly string[]>;

export type Section = keyof typeof SECTION_NAMESPACES;

type Tree = { [key: string]: string | Tree };

/** A copy of the catalogue with only the given namespaces / dotted sub-trees (unknown paths are skipped). */
export function pickMessages(messages: Tree, paths: readonly string[]): Tree {
  const out: Tree = {};
  for (const path of paths) {
    const parts = path.split('.');
    let src: string | Tree | undefined = messages;
    for (const p of parts) src = typeof src === 'object' && src !== null ? src[p] : undefined;
    if (src === undefined) continue;
    let dst = out;
    parts.slice(0, -1).forEach((p) => {
      const next = dst[p];
      if (typeof next !== 'object') dst[p] = {};
      dst = dst[p] as Tree;
    });
    const last = parts[parts.length - 1]!;
    const existing = dst[last];
    dst[last] = typeof existing === 'object' && typeof src === 'object' ? { ...existing, ...src } : src;
  }
  return out;
}
