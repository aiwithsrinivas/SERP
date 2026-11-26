import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { ClusterForm } from '@/components/agri/ifc-forms';
import { IFC_PERMISSIONS } from '@/lib/agri-view';
import { mandalOptions } from '@/server/agri-places';
import { oneCluster, requireIfc } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('record.edit') };
}

/** Change a cluster. Needs ifc.cluster.update (else 403); saving puts it back to reported. */
// helpKey: ifc.clusters
export default async function EditClusterPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireIfc(district, IFC_PERMISSIONS.update);
  const [t, locale, c] = await Promise.all([getTranslations('ifc'), getLocale(), oneCluster(s.be, district, id)]);
  if (!c) notFound();
  const mandals = await mandalOptions(s.be, district, locale);
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('record.edit')}</h2>
      <ClusterForm district={district} item={c} mandals={mandals} cancelHref={`/d/${district}/ifc/clusters/${id}`} />
    </section>
  );
}
