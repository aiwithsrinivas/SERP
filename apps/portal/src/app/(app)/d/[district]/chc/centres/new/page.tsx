import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { CHC_MANAGER_LINK_ROLE } from '@serp/db/chc';
import { CentreForm } from '@/components/agri/chc-forms';
import { CHC_PERMISSIONS } from '@/lib/agri-view';
import { linkPicker } from '@/server/agri-links';
import { mandalOptions } from '@/server/agri-places';
import { requireChc } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('centres.new') };
}

/** Register a centre. Needs chc.centre.create (else 403); the place list holds only the mandals the user reaches. */
// helpKey: chc.centres
export default async function NewCentrePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireChc(district, CHC_PERMISSIONS.create);
  const [t, locale] = await Promise.all([getTranslations('chc'), getLocale()]);
  const [mandals, manager] = await Promise.all([
    mandalOptions(s.be, district, locale), linkPicker(s.be, district, locale, CHC_MANAGER_LINK_ROLE, null, t('shared.link.notVisible')),
  ]);
  const back = `/d/${district}/chc/centres`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.centres') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('centres.new')}</h1>
      <div className="card p-4">
        <CentreForm district={district} item={null} mandals={mandals} villages={[]} placeMandalId={null} placeVillageId={null} cancelHref={back} manager={manager} />
      </div>
    </div>
  );
}
