import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { ProjectForm } from '@/components/projects/project-forms';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { districtGeo, geoUnit } from '@/server/data';
import { programmeOptions } from '@/server/projects-options';
import { oneProject, projVocab, requireProjects } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('record.edit') };
}

/** Change a project's details (the template and the stage are not changed here). Needs proj.project.update (else 403). */
// helpKey: projects.register
export default async function EditProjectPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireProjects(district, PROJ_PERMISSIONS.update);
  const [t, locale, p] = await Promise.all([getTranslations('projects'), getLocale(), oneProject(s.be, district, id)]);
  if (!p) notFound();
  const place = p.place_level === 'district' ? null : await geoUnit(s.be, district, p.geo_unit_id);
  const mandalId = place?.level === 'village' ? place.parent_id : place?.level === 'mandal' ? place.id : null;
  const [mandals, villages, vocab, geo] = await Promise.all([
    mandalOptions(s.be, district, locale), villageOptions(s.be, district, mandalId, locale), projVocab(s.be), districtGeo(s.be, district, null),
  ]);
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('record.edit')}</h2>
      <ProjectForm district={district} locale={locale} item={p} typeId={null} template={p.template} programmes={await programmeOptions(vocab, locale)}
        mandals={mandals} villages={villages} placeMandalId={mandalId} placeVillageId={place?.level === 'village' ? place.id : null}
        districtUnitId={p.place_level === 'district' ? p.geo_unit_id : (geo[0]?.parent_id ?? '')} staff={[]}
        cancelHref={`/d/${district}/projects/${id}`} />
    </section>
  );
}
