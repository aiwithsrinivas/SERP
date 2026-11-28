import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';
import { requireForms } from '@/server/form-builder';

/**
 * Forms (the form builder; DATABASE_DESIGN §7.4.1; PORTAL_SCREEN_INVENTORY "Forms"). Opens with the Forms permission of
 * the manifest nav item (field.form.manage) in this district, else 403. Which form the user may change is decided by the
 * database on every row (authz.can_manage_forms: the permission district-wide plus the delegated forms.manage; state forms
 * are the Super Admin's). The client components (builder, preview with the real FormRenderer, dialogs) get the
 * `formBuilder` and `forms` messages through SectionMessages.
 */
// helpKey: field.forms
export default async function FormsLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireForms(district);
  return (
    <SectionMessages section="forms">
      <div className="grid gap-5" data-help-key="field.forms">{children}</div>
    </SectionMessages>
  );
}
