import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { PageForm } from '@/components/website/page-form';
import { canCreateDistrict, WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('pages.new') };
}

/** Add an About, policy or scheme page (content.page.create, district level). */
// helpKey: content.website
export default async function NewPagePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district, WEBSITE_PERMISSIONS.create);
  const t = await getTranslations('website');
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/website/pages`} className="link">{t('form.back', { section: t('tabs.pages') })}</Link>
      </nav>
      <h1 className="text-2xl font-semibold">{t('pages.new')}</h1>
      {canCreateDistrict(s.permissions, s.overview)
        ? <div className="card p-4"><PageForm district={district} item={null} readOnly={false} /></div>
        : <EmptyState title={t('form.noCreate')}><p>{t('pages.districtOnly')}</p></EmptyState>}
    </div>
  );
}
