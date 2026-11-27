import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { ENTERPRISE_SHG_ROLE, ENTERPRISE_UNIT_KIND, institutionLinkRole } from '@serp/db/projects';
import { EmptyState } from '@/components/empty-state';
import { UnitForm } from '@/components/projects/project-forms';
import { labelOf, PROJ_PERMISSIONS } from '@/lib/projects-view';
import { linkPicker } from '@/server/agri-links';
import { mandalOptions } from '@/server/agri-places';
import { programmeOptions } from '@/server/projects-options';
import { pipeline, projTypes, projVocab, requireEntrepreneurs } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('entrepreneurs'))('add') };
}

/**
 * Add an entrepreneur: an individual-enterprise unit on an open pipeline project, with her SHG from the Institution Registry,
 * place, sector, activity and amounts. There is no name, phone, Aadhaar or bank field (OPEN_DECISIONS #10, #100); the unit is
 * known by its generated code. Needs proj.unit.create (else 403).
 */
// helpKey: entrepreneurs.pipeline
export default async function NewEntrepreneurPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ type?: string; project?: string }> }) {
  const { district } = await params;
  const q = await searchParams;
  const s = await requireEntrepreneurs(district, PROJ_PERMISSIONS.unitCreate);
  const [t, locale, types, vocab] = await Promise.all([getTranslations('entrepreneurs'), getLocale(), projTypes(s.be, district), projVocab(s.be)]);
  const back = `/d/${district}/entrepreneurs`;
  const pipelines = types.filter((x) => x.enterprise_pipeline);
  const type = pipelines.find((x) => x.code === q.type) ?? pipelines[0] ?? null;
  const pipe = type ? await pipeline(s.be, district, type.code, null) : null;
  const head = (
    <>
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={back} className="link">{t('backTo')}</Link></nav>
      <h1 className="text-2xl font-semibold">{t('add')}</h1>
    </>
  );
  if (!type || !pipe || pipe.projects.length === 0) {
    return <div className="grid max-w-5xl gap-5">{head}<EmptyState title={t('noProject')}><p>{t('noProjectHint')}</p></EmptyState></div>;
  }
  const role = institutionLinkRole(ENTERPRISE_SHG_ROLE);
  const [mandals, programmes, shg] = await Promise.all([
    mandalOptions(s.be, district, locale), programmeOptions(vocab, locale), linkPicker(s.be, district, locale, role, null, t('shgNotVisible')),
  ]);
  const projectId = pipe.projects.find((p) => p.id === q.project)?.id ?? pipe.projects[0]!.id;
  return (
    <div className="grid max-w-5xl gap-5">
      {head}
      <p className="max-w-prose text-sm text-muted">{t('addIntro')}</p>
      <div className="card p-4">
        <UnitForm district={district} locale={locale} projectId={projectId} template={type.template} kinds={[ENTERPRISE_UNIT_KIND]} item={null}
          mandals={mandals} villages={[]} placeMandalId={null} placeVillageId={null} programmes={programmes} shg={shg} shgRole={role}
          returnTo="entrepreneurs" cancelHref={back}
          projects={pipe.projects.map((p) => ({ value: p.id, label: `${labelOf(locale, p.name_en, p.name_te)} · ${p.code}` }))} />
      </div>
    </div>
  );
}
