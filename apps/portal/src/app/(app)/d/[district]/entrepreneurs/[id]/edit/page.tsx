import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ENTERPRISE_SHG_ROLE, ENTERPRISE_UNIT_KIND, institutionLinkRole } from '@serp/db/projects';
import { UnitForm } from '@/components/projects/project-forms';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { programmeOptions } from '@/server/projects-options';
import { unitFormContext } from '@/server/projects-units';
import { oneProject, oneUnit, projVocab, requireEntrepreneurs } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('entrepreneurs'))('edit') };
}

/** Change an entrepreneur's details (SHG, place, sector, activity, amounts). Needs proj.unit.update (else 403). */
// helpKey: entrepreneurs.pipeline
export default async function EditEntrepreneurPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireEntrepreneurs(district, PROJ_PERMISSIONS.unitUpdate);
  const [t, locale, unit, vocab] = await Promise.all([getTranslations('entrepreneurs'), getLocale(), oneUnit(s.be, district, id), projVocab(s.be)]);
  if (!unit || unit.unit_kind !== ENTERPRISE_UNIT_KIND) notFound();
  const project = await oneProject(s.be, district, unit.project_id);
  if (!project) notFound();
  const ctx = await unitFormContext(s.be, district, locale, unit, t('shgNotVisible'));
  const back = `/d/${district}/entrepreneurs/${id}`;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backToRecord', { code: unit.code })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('edit')} · {unit.code}</h1>
      <div className="card p-4">
        <UnitForm district={district} locale={locale} projectId={unit.project_id} template={project.template} kinds={[ENTERPRISE_UNIT_KIND]} item={unit}
          mandals={ctx.mandals} villages={ctx.villages} placeMandalId={ctx.mandalId} placeVillageId={ctx.villageId}
          programmes={await programmeOptions(vocab, locale)} shg={ctx.shg} shgRole={institutionLinkRole(ENTERPRISE_SHG_ROLE)}
          returnTo="entrepreneurs" cancelHref={back} />
      </div>
    </div>
  );
}
