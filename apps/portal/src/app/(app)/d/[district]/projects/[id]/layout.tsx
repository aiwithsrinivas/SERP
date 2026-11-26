import type { ReactNode } from 'react';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { stageName } from '@serp/db/projects';
import { SectionNav } from '@/components/agri/section-nav';
import { StatusChip } from '@/components/projects/proj-view';
import { labelOf } from '@/lib/projects-view';
import { canonicalLabel } from '@/server/projects-options';
import { oneProject, projVocab, requireProjects } from '@/server/projects';

/** A project's tracking page: title, code, status and stage, and the record tabs. Not visible to the user (RLS) = 404. */
// helpKey: projects.register
export default async function ProjectLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireProjects(district);
  const [t, locale, p, vocab] = await Promise.all([getTranslations('projects'), getLocale(), oneProject(s.be, district, id), projVocab(s.be)]);
  if (!p) notFound();
  const base = `/d/${district}/projects/${id}`;
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm">
        <Link href={`/d/${district}/projects`} className="link">{t('backTo', { section: t('tabs.projects') })}</Link>
      </nav>
      <div className="grid gap-1">
        <div className="flex flex-wrap items-center gap-3">
          <h1 className="text-2xl font-semibold">{labelOf(locale, p.name_en, p.name_te)}</h1>
          <StatusChip code={p.canonical_status} label={canonicalLabel(vocab, p.canonical_status, locale)} testId="project-status" />
        </div>
        <p className="text-sm text-muted" data-testid="project-code">
          {p.code} · {t('record.stage', { stage: stageName(p.template, 'project', p.stage_code, locale) })}
        </p>
      </div>
      <SectionNav label={t('record.tabsLabel')} testId="record-tabs" items={[
        { href: base, label: t('record.tabs.overview'), exact: true },
        { href: `${base}/units`, label: t('record.tabs.units') },
        { href: `${base}/milestones`, label: t('record.tabs.milestones') },
        { href: `${base}/timeline`, label: t('record.tabs.timeline') },
        { href: `${base}/team`, label: t('record.tabs.team') },
        { href: `${base}/links`, label: t('record.tabs.links') },
      ]} />
      {children}
    </div>
  );
}
