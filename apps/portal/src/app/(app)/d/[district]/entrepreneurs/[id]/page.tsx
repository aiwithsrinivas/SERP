import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ENTERPRISE_UNIT_KIND } from '@serp/db/projects';
import { LoadingBlock } from '@/components/loading-block';
import { ProjNotices } from '@/components/projects/proj-view';
import { UnitRecord } from '@/components/projects/unit-record';
import { PROJ_PERMISSIONS } from '@/lib/projects-view';
import { oneProject, oneUnit, projVocab, requireEntrepreneurs, type ProjSession } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('entrepreneurs'))('record') };
}

/**
 * An entrepreneur's enterprise: known by its code (no names), with her SHG, place, sector, amounts, the stage tracker and
 * "move the stage" as a tracking event (pending for review unless the author may review). Not visible (RLS) = 404.
 */
// helpKey: entrepreneurs.pipeline
export default async function EntrepreneurPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireEntrepreneurs(district);
  return <Suspense fallback={<LoadingBlock />}><Record s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Record({ s, district, id, q }: { s: ProjSession; district: string; id: string; q: { saved?: string; done?: string; error?: string } }) {
  const t = await getTranslations('entrepreneurs');
  const unit = await oneUnit(s.be, district, id);
  if (!unit || unit.unit_kind !== ENTERPRISE_UNIT_KIND) notFound();
  const [project, vocab] = await Promise.all([oneProject(s.be, district, unit.project_id), projVocab(s.be)]);
  if (!project) notFound();
  const base = `/d/${district}/entrepreneurs/${id}`;
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={`/d/${district}/entrepreneurs`} className="link">{t('backTo')}</Link></nav>
      <h1 className="text-2xl font-semibold tabular" data-testid="entrepreneur-code">{unit.code}</h1>
      <ProjNotices saved={q.saved} done={q.done} error={q.error} />
      <UnitRecord be={s.be} district={district} permissions={s.permissions} project={project} unit={unit} vocab={vocab} base={base}
        editHref={s.permissions.has(PROJ_PERMISSIONS.unitUpdate) ? `${base}/edit` : null} returnTo="entrepreneur" />
    </div>
  );
}
