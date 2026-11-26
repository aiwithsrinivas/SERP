import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_FPO_LINK_ROLE } from '@serp/db/ifc';
import { ClusterForm } from '@/components/agri/ifc-forms';
import { IFC_PERMISSIONS, linkedInstitution } from '@/lib/agri-view';
import { linkPicker } from '@/server/agri-links';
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
  const [t, tc, locale, c] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale(), oneCluster(s.be, district, id)]);
  if (!c) notFound();
  const linked = linkedInstitution(locale, {
    id: c.linked_fpo_institution_id, name_en: c.linked_fpo_name_en, name_te: c.linked_fpo_name_te, type: c.linked_fpo_type,
    official_code: c.linked_fpo_official_code, status: c.linked_fpo_status,
  });
  const [mandals, fpo] = await Promise.all([
    mandalOptions(s.be, district, locale), linkPicker(s.be, district, locale, IFC_FPO_LINK_ROLE, linked, tc('shared.link.notVisible')),
  ]);
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('record.edit')}</h2>
      <ClusterForm district={district} item={c} mandals={mandals} cancelHref={`/d/${district}/ifc/clusters/${id}`} fpo={fpo} />
    </section>
  );
}
