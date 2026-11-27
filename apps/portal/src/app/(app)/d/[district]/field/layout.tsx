import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { SectionMessages } from '@/components/client-messages';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { requireField } from '@/server/field';

/**
 * Field work (DATABASE_DESIGN §8.2, MOBILE_ARCHITECTURE §6.1). Needs one of the field codes in this district (else 403);
 * tabs and buttons follow the user's permission codes and the database decides every row and step. The client components
 * (form renderer, pickers, review panel) get the `field` and `forms` messages through SectionMessages.
 */
// helpKey: field.reports
export default async function FieldLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireField(district);
  const t = await getTranslations('field');
  const root = `/d/${district}/field`;
  const has = (p: string) => s.permissions.has(p);
  const items = [{ href: root, label: t('tabs.overview'), exact: true }];
  if (has(FIELD_PERMISSIONS.visitRead) || has(FIELD_PERMISSIONS.visitCreate)) items.push({ href: `${root}/visits`, label: t('tabs.visits'), exact: false });
  if (has(FIELD_PERMISSIONS.reportRead)) items.push({ href: `${root}/reports`, label: t('tabs.reports'), exact: false });
  if (has(FIELD_PERMISSIONS.reportCreate)) items.push({ href: `${root}/mine`, label: t('tabs.mine', { n: s.overview.mine.returned }), exact: false });
  if (has(FIELD_PERMISSIONS.reportVerify)) items.push({ href: `${root}/review`, label: t('tabs.review', { n: s.overview.to_review }), exact: false });
  return (
    <SectionMessages section="field">
      <div className="grid gap-5" data-help-key="field.reports">
        <SectionNav label={t('tabsLabel')} items={items} testId="field-tabs" />
        {children}
      </div>
    </SectionMessages>
  );
}
