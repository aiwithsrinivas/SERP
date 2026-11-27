import type { ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { typePlural } from '@serp/db/institutions';
import { InstNav } from '@/components/institutions/inst-nav';
import { requireInstitutions } from '@/server/institutions';
import { SectionMessages } from '@/components/client-messages';

/**
 * Institution Registry (PORTAL_SCREEN_INVENTORY #4-9, slice 1). Needs inst.institution.read in this district (else 403);
 * one tab per configured institution type. The database decides every row (DATABASE_DESIGN §4.5).
 */
// helpKey: institutions.registry
export default async function InstitutionsLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireInstitutions(district);
  const [t, locale] = await Promise.all([getTranslations('institutions'), getLocale()]);
  const root = `/d/${district}/institutions`;
  const tabs = [
    { key: 'overview', label: t('tabs.overview'), href: root },
    ...s.types.map((ty) => ({ key: ty.code, label: typePlural(ty, locale), href: `${root}/list/${ty.code}` })),
  ];
  return (
    <SectionMessages section="institutions">
      <div className="grid gap-5" data-help-key="institutions.registry">
        <InstNav district={district} tabs={tabs} />
        {children}
      </div>
    </SectionMessages>
  );
}
