import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { stagesOf } from '@serp/db/projects';
import { EmptyState } from '@/components/empty-state';
import { ProjectForm } from '@/components/projects/project-forms';
import { labelOf, PROJ_PERMISSIONS } from '@/lib/projects-view';
import { mandalOptions } from '@/server/agri-places';
import { districtGeo } from '@/server/data';
import { programmeOptions, staffOptions } from '@/server/projects-options';
import { projTypes, projVocab, requireProjects } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('new.title') };
}

/**
 * Create a project from a template: first pick a published template (state or this district), then fill in the project.
 * Needs proj.project.create (else 403). Legs, stages and milestones come from the template version, which the project pins.
 */
// helpKey: projects.register
export default async function NewProjectPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ type?: string }> }) {
  const { district } = await params;
  const { type } = await searchParams;
  const s = await requireProjects(district, PROJ_PERMISSIONS.create);
  const [t, locale, types] = await Promise.all([getTranslations('projects'), getLocale(), projTypes(s.be, district)]);
  const back = `/d/${district}/projects`;
  const chosen = types.find((x) => x.id === type) ?? null;
  const head = (
    <>
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo', { section: t('tabs.projects') })}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('new.title')}</h1>
    </>
  );
  if (!chosen) {
    return (
      <div className="grid max-w-5xl gap-5">
        {head}
        <p className="max-w-prose text-sm text-muted">{t('new.pickIntro')}</p>
        {types.length === 0 ? <EmptyState title={t('new.noTypes')}><p>{t('new.noTypesHint')}</p></EmptyState> : (
          <ul className="grid gap-3 md:grid-cols-2" data-testid="type-list">
            {types.map((x) => (
              <li key={x.id} className="card grid content-start gap-2 p-4">
                <h2 className="font-semibold">{labelOf(locale, x.name_en, x.name_te)}</h2>
                <p className="text-xs text-muted">{t('new.version', { v: x.version })} · {x.is_state ? t('new.state') : t('new.district')}</p>
                {x.description_en ? <p className="text-sm">{locale === 'te' && x.description_te ? x.description_te : x.description_en}</p> : null}
                <p className="text-xs text-muted">
                  {t('new.stages', { stages: stagesOf(x.template, 'project').map((st) => labelOf(locale, st.name_en, st.name_te)).join(' → ') })}
                </p>
                <Link href={`${back}/new?type=${x.id}`} className="btn btn-primary btn-sm w-fit"
                  aria-label={t('new.useLabel', { name: labelOf(locale, x.name_en, x.name_te) })}>{t('new.use')}</Link>
              </li>
            ))}
          </ul>
        )}
      </div>
    );
  }
  const [mandals, vocab, staff, geo] = await Promise.all([
    mandalOptions(s.be, district, locale), projVocab(s.be), staffOptions(s.be, district, locale), districtGeo(s.be, district, null),
  ]);
  const programmes = await programmeOptions(vocab, locale);
  const districtUnit = geo[0]?.parent_id ?? ''; // the mandals' parent: the district unit (portal.district_geo)
  return (
    <div className="grid max-w-5xl gap-5">
      {head}
      <p className="text-sm"><span className="font-medium">{t('fields.type')}:</span> {labelOf(locale, chosen.name_en, chosen.name_te)} ({t('new.version', { v: chosen.version })})</p>
      <div className="card p-4">
        <ProjectForm district={district} locale={locale} item={null} typeId={chosen.id} template={chosen.template} programmes={programmes}
          mandals={mandals} villages={[]} placeMandalId={null} placeVillageId={null} districtUnitId={districtUnit} staff={staff}
          cancelHref={`${back}/new`} />
      </div>
    </div>
  );
}
