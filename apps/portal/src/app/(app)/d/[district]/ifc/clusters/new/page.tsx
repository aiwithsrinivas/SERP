import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_FPO_LINK_ROLE } from '@serp/db/ifc';
import { ClusterForm } from '@/components/agri/ifc-forms';
import { IFC_PERMISSIONS } from '@/lib/agri-view';
import { linkPicker } from '@/server/agri-links';
import { mandalOptions } from '@/server/agri-places';
import { requireIfc } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('clusters.new') };
}

/** Register a cluster. Needs ifc.cluster.create (else 403); only the mandals the user reaches are offered. */
// helpKey: ifc.clusters
export default async function NewClusterPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireIfc(district, IFC_PERMISSIONS.create);
  const [t, tc, locale] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale()]);
  const [mandals, fpo] = await Promise.all([
    mandalOptions(s.be, district, locale), linkPicker(s.be, district, locale, IFC_FPO_LINK_ROLE, null, tc('shared.link.notVisible')),
  ]);
  const back = `/d/${district}/ifc/clusters`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={tc('breadcrumb')} className="text-sm"><Link href={back} className="link">{tc('backTo', { section: t('tabs.clusters') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('clusters.new')}</h1>
      <div className="card p-4">
        <ClusterForm district={district} item={null} mandals={mandals} cancelHref={back} fpo={fpo} />
      </div>
    </div>
  );
}
