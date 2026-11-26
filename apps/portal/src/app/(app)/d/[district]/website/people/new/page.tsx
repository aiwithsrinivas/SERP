import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { PersonForm } from '@/components/website/person-form';
import { canCreateDistrict, WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('people.new') };
}

/** Add a who's-who or team entry (content.page.create, district level). */
// helpKey: content.website
export default async function NewPersonPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district, WEBSITE_PERMISSIONS.create);
  const t = await getTranslations('website');
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/website/people`} className="link">{t('form.back', { section: t('tabs.people') })}</Link>
      </nav>
      <h1 className="text-2xl font-semibold">{t('people.new')}</h1>
      {canCreateDistrict(s.permissions, s.overview)
        ? <div className="card p-4"><PersonForm district={district} item={null} readOnly={false} /></div>
        : <EmptyState title={t('form.noCreate')}><p>{t('people.districtOnly')}</p></EmptyState>}
    </div>
  );
}
