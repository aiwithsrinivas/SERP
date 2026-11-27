import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ENTERPRISE_SHG_ROLE, institutionLinkRole, unitKindsOf } from '@serp/db/projects';
import { UnitForm } from '@/components/projects/project-forms';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { programmeOptions } from '@/server/projects-options';
import { unitFormContext } from '@/server/projects-units';
import { oneProject, oneUnit, projVocab, requireProjects } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('unit.edit') };
}

/** Change a unit (units/{id}/edit). Needs proj.unit.update (else 403); not visible = 404. The stage moves only through events. */
// helpKey: projects.register
export default async function UnitEditPage({ params }: { params: Promise<{ district: string; id: string; tab: string; entry: string; action: string }> }) {
  const { district, id, tab, entry, action } = await params;
  if (tab !== 'units' || action !== 'edit' || !uuidSchema.safeParse(entry).success) notFound();
  const s = await requireProjects(district, PROJ_PERMISSIONS.unitUpdate);
  const [t, locale, p, unit, vocab] = await Promise.all([
    getTranslations('projects'), getLocale(), oneProject(s.be, district, id), oneUnit(s.be, district, entry), projVocab(s.be),
  ]);
  if (!p || !unit || unit.project_id !== id) notFound();
  const ctx = await unitFormContext(s.be, district, locale, unit, t('links.notVisible'));
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="edit-title">
      <h2 id="edit-title" className="font-semibold">{t('unit.edit')} · {unit.code}</h2>
      <UnitForm district={district} locale={locale} projectId={id} template={p.template} kinds={unitKindsOf(p.template)} item={unit}
        mandals={ctx.mandals} villages={ctx.villages} placeMandalId={ctx.mandalId} placeVillageId={ctx.villageId}
        programmes={await programmeOptions(vocab, locale)} shg={ctx.shg} shgRole={institutionLinkRole(ENTERPRISE_SHG_ROLE)} returnTo="project"
        cancelHref={`/d/${district}/projects/${id}/units/${entry}`} />
    </section>
  );
}
