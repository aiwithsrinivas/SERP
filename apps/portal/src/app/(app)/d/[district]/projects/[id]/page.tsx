import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { stageName } from '@serp/db/projects';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Kpi } from '@/components/agri/kpi';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { MilestoneTrack, ProjNotices } from '@/components/projects/proj-view';
import { num, rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { labelOf, PROJ_PERMISSIONS } from '@/lib/projects-view';
import { listLegs, listMilestones, oneProject, requireProjects, type ProjSession } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('record.tabs.overview') };
}

/** Project overview: details and district fields, legs, the milestone tracker (planned vs actual) and the document checklist of its template. */
// helpKey: projects.register
export default async function ProjectOverviewPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  const s = await requireProjects(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Overview({ s, district, id, q }: { s: ProjSession; district: string; id: string; q: { saved?: string; done?: string; error?: string } }) {
  const [t, locale, p] = await Promise.all([getTranslations('projects'), getLocale(), oneProject(s.be, district, id)]);
  if (!p) notFound();
  const [legs, milestones] = await Promise.all([listLegs(s.be, district, id), listMilestones(s.be, district, id, null)]);
  const base = `/d/${district}/projects/${id}`;
  const dash = '—';
  const anyStage = (c: string) => { const n = stageName(p.template, 'project', c, locale); return n === c ? stageName(p.template, 'unit', c, locale) : n; };
  const field = (key: string, kind: string) => {
    const v = p.details[key];
    if (v === undefined || v === null || v === '') return dash;
    if (kind === 'boolean') return v ? t('shared.yes') : t('shared.no');
    if (kind === 'date') return formatDay(locale, String(v));
    return String(v);
  };
  return (
    <div className="grid gap-5">
      <ProjNotices saved={q.saved} done={q.done} error={q.error} />
      <div className="flex flex-wrap gap-2">
        {s.permissions.has(PROJ_PERMISSIONS.update) ? <Link href={`${base}/edit`} className="btn btn-ghost btn-sm">{t('record.edit')}</Link> : null}
        {s.permissions.has(PROJ_PERMISSIONS.eventCreate) ? <Link href={`${base}/timeline/new`} className="btn btn-primary btn-sm">{t('event.add')}</Link> : null}
        {s.permissions.has(PROJ_PERMISSIONS.unitCreate) ? <Link href={`${base}/units/new`} className="btn btn-ghost btn-sm">{t('unit.add')}</Link> : null}
      </div>
      <div className="agri-kpi-grid">
        <Kpi label={t('list.units')} value={`${num(locale, p.units_achieved)} / ${num(locale, p.units_total)}`} sub={t('overview.unitsSub')} />
        <Kpi label={t('record.milestones')} value={`${num(locale, p.milestones_reached)} / ${num(locale, p.milestones_total)}`}
          sub={p.milestones_late > 0 ? t('list.late', { n: p.milestones_late }) : t('record.onTime')} />
        <Kpi label={t('list.next')} value={p.next_milestone_name_en ? labelOf(locale, p.next_milestone_name_en, p.next_milestone_name_te) : dash}
          sub={p.next_milestone_on ? formatDay(locale, p.next_milestone_on) : undefined} />
        <Kpi label={t('list.pending')} value={num(locale, p.pending_events)} />
      </div>
      <section className="card grid gap-4 p-4" aria-labelledby="details-title">
        <h2 id="details-title" className="font-semibold">{t('record.details')}</h2>
        <dl className="dl-grid" data-testid="project-details">
          <div><dt>{t('fields.type')}</dt><dd>{labelOf(locale, p.type_name_en, p.type_name_te)} ({t('new.version', { v: p.type_version })})</dd></div>
          <div><dt>{t('fields.programme')}</dt><dd>{p.programme_id ? labelOf(locale, p.programme_name_en, p.programme_name_te) : dash}</dd></div>
          <div><dt>{t('fields.place')}</dt><dd>{p.place_level === 'district' ? t('fields.districtWide') : labelOf(locale, p.place_name_en, p.place_name_te)}</dd></div>
          <div><dt>{t('fields.owner')}</dt><dd>{p.owner_name ?? t('record.noOwner')}</dd></div>
          <div><dt>{t('fields.sourceReference')}</dt><dd>{p.source_reference ?? dash}</dd></div>
          <div><dt>{t('fields.sanctionedOn')}</dt><dd>{p.sanctioned_on ? formatDay(locale, p.sanctioned_on) : dash}</dd></div>
          <div><dt>{t('fields.startDate')}</dt><dd>{formatDay(locale, p.start_date)}</dd></div>
          <div><dt>{t('fields.sanctionedAmount')}</dt><dd className="tabular">{rupees(locale, p.sanctioned_amount)}</dd></div>
          <div><dt>{t('fields.stage')}</dt><dd>{stageName(p.template, 'project', p.stage_code, locale)} <span className="text-xs text-muted">({formatDay(locale, p.stage_changed_at)})</span></dd></div>
          {p.template.project_fields.map((f) => (
            <div key={f.key}><dt>{labelOf(locale, f.name_en, f.name_te)}</dt><dd>{field(f.key, f.kind)}</dd></div>
          ))}
          {p.description ? <div><dt>{t('fields.description')}</dt><dd className="whitespace-pre-line">{p.description}</dd></div> : null}
        </dl>
      </section>
      <section className="card grid gap-3 p-4" aria-labelledby="track-title">
        <h2 id="track-title" className="font-semibold">{t('record.milestones')}</h2>
        <MilestoneTrack rows={milestones} testId="milestone-track" />
      </section>
      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card" aria-labelledby="legs-title">
          <h2 id="legs-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('record.legs')}</h2>
          <ScrollRegion label={t('record.legs')} card={false}>
            <table className="data-table" data-testid="leg-table">
              <thead><tr><th scope="col">{t('fields.leg')}</th><th scope="col">{t('fields.status')}</th><th scope="col">{t('fields.owner')}</th></tr></thead>
              <tbody>
                {legs.map((l) => (
                  <tr key={l.id}>
                    <td>{labelOf(locale, l.name_en, l.name_te)}{l.is_lead ? <span className="pill ml-2">{t('record.lead')}</span> : null}</td>
                    <td>{t(`vocab.legStatus.${l.status}`)}</td>
                    <td>{l.owner_name ?? dash}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </ScrollRegion>
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="docs-title">
          <h2 id="docs-title" className="font-semibold">{t('record.documents')}</h2>
          {p.template.documents.length === 0 ? <p className="text-sm text-muted">{t('record.noDocuments')}</p> : (
            <ul className="grid gap-2 text-sm" data-testid="document-checklist">
              {p.template.documents.map((d) => (
                <li key={d.code} className="flex flex-wrap justify-between gap-2">
                  <span>{labelOf(locale, d.name_en, d.name_te)}</span>
                  {d.gates_stage ? <span className="text-xs text-muted">{t('record.gates', { stage: anyStage(d.gates_stage) })}</span> : null}
                </li>
              ))}
            </ul>
          )}
          <Notice tone="info">{t('record.documentsNote')}</Notice>
        </section>
      </div>
      {p.template.sources_en ? <p className="text-xs text-muted">{t('record.sources')} {p.template.sources_en}</p> : null}
    </div>
  );
}
