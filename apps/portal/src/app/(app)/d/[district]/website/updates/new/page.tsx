import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { PostForm } from '@/components/website/post-form';
import { localName } from '@/lib/names';
import { todayIST } from '@/lib/website-forms';
import { WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { districtGeo } from '@/server/data';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('updates.new') };
}

/** Add a notice, tender, news item, event or story (content.page.create; an area-scoped user picks their mandal). */
// helpKey: content.website
export default async function NewUpdatePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district, WEBSITE_PERMISSIONS.create);
  const [t, locale, units] = await Promise.all([getTranslations('website'), getLocale(), districtGeo(s.be, district, null)]);
  const mandals = units.filter((u) => u.level === 'mandal').map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) }));
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/website/updates`} className="link">{t('form.back', { section: t('tabs.updates') })}</Link>
      </nav>
      <h1 className="text-2xl font-semibold">{t('updates.new')}</h1>
      <div className="card p-4">
        <PostForm district={district} item={null} readOnly={false} areaOnly={!s.overview.can.create_district} mandals={mandals} today={todayIST()} />
      </div>
    </div>
  );
}
