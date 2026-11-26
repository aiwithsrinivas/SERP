import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { CHC_MANAGER_LINK_ROLE } from '@serp/db/chc';
import { CentreForm } from '@/components/agri/chc-forms';
import { CHC_PERMISSIONS, linkedInstitution } from '@/lib/agri-view';
import { linkPicker } from '@/server/agri-links';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { oneCentre, requireChc } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('record.edit') };
}

/** Change a centre's details. Needs chc.centre.update (else 403); saving puts the centre back to reported. */
// helpKey: chc.centres
export default async function EditCentrePage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireChc(district, CHC_PERMISSIONS.update);
  const [t, locale, c] = await Promise.all([getTranslations('chc'), getLocale(), oneCentre(s.be, district, id)]);
  if (!c) notFound();
  const linked = linkedInstitution(locale, {
    id: c.managed_by_institution_id, name_en: c.managed_by_name_en, name_te: c.managed_by_name_te, type: c.managed_by_type,
    official_code: c.managed_by_official_code, status: c.managed_by_status,
  });
  const [mandals, villages, manager] = await Promise.all([
    mandalOptions(s.be, district, locale), villageOptions(s.be, district, c.mandal_id, locale),
    linkPicker(s.be, district, locale, CHC_MANAGER_LINK_ROLE, linked, t('shared.link.notVisible')),
  ]);
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('record.edit')}</h2>
      <CentreForm district={district} item={c} mandals={mandals} villages={villages} placeMandalId={c.mandal_id}
        placeVillageId={c.place_level === 'village' ? c.geo_unit_id : null} cancelHref={`/d/${district}/chc/centres/${id}`} manager={manager} />
    </section>
  );
}
