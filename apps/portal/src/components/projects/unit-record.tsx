import { randomUUID } from 'node:crypto';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { stagesOf, type ProjectRow, type ProjVocab, type UnitRow } from '@serp/db/projects';
import { Notice } from '@/components/notice';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { DelayReasonForm } from '@/components/projects/proj-actions';
import { EventForm } from '@/components/projects/project-forms';
import { EventTimeline, StatusChip } from '@/components/projects/proj-view';
import { rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { labelOf, milestoneTone, PROJ_PERMISSIONS } from '@/lib/projects-view';
import type { Backend } from '@/server/backend';
import { canonicalLabel, reasonOptions, stageChoices } from '@/server/projects-options';
import { listEvents, listMilestones } from '@/server/projects';

/**
 * A unit's record (shared by the project's unit page and the entrepreneur page): stage tracker of its template, details
 * (no personal data exists), SHG link, milestones with delay reasons, "record an update" and the unit's timeline.
 */
export async function UnitRecord({ be, district, permissions, project, unit, vocab, base, editHref, returnTo }: {
  be: Backend; district: string; permissions: ReadonlySet<string>; project: ProjectRow; unit: UnitRow; vocab: ProjVocab; base: string;
  editHref: string | null; returnTo: 'unit' | 'entrepreneur';
}) {
  const [t, locale] = await Promise.all([getTranslations('projects'), getLocale()]);
  const [milestones, events] = await Promise.all([listMilestones(be, district, project.id, unit.id), listEvents(be, district, project.id, unit.id)]);
  const dash = '—';
  const stages = stagesOf(project.template, 'unit');
  const exceptions = new Set(vocab.canonical.filter((c) => c.reason_required).map((c) => c.code));
  const normal = stages.filter((s) => !exceptions.has(s.canonical));
  const progress = normal.findIndex((s) => s.code === unit.progress_stage_code);
  const canEvent = permissions.has(PROJ_PERMISSIONS.eventCreate);
  const choices = canEvent ? await stageChoices(project.template, 'unit', unit.stage_code, unit.progress_stage_code, vocab, locale) : [];
  const canReason = permissions.has(PROJ_PERMISSIONS.unitUpdate) || permissions.has(PROJ_PERMISSIONS.update);
  return (
    <div className="grid gap-5">
      <section className="card grid gap-3 p-4" aria-labelledby="stage-title">
        <div className="flex flex-wrap items-center gap-3">
          <h2 id="stage-title" className="font-semibold">{t('unit.stageTitle')}</h2>
          <StatusChip code={unit.canonical_status} label={canonicalLabel(vocab, unit.canonical_status, locale)} testId="unit-status" />
          {unit.pending_events > 0 ? <span className="pill" data-tone="warn">{t('unit.pending', { n: unit.pending_events })}</span> : null}
        </div>
        <ol className="proj-steps" data-testid="unit-stages">
          {normal.map((s, i) => (
            <li key={s.code} data-state={i < progress ? 'done' : i === progress ? (exceptions.has(unit.canonical_status) ? 'held' : 'current') : 'todo'}
              aria-current={i === progress ? 'step' : undefined}>
              <span className="font-medium">{labelOf(locale, s.name_en, s.name_te)}</span>
              {s.description_en ? <span className="block text-xs text-muted">{s.description_en}</span> : null}
            </li>
          ))}
        </ol>
        {exceptions.has(unit.canonical_status)
          ? <Notice tone="warn">{t('unit.exception', { stage: labelOf(locale, unit.stage_name_en, unit.stage_name_te) || unit.stage_code })}</Notice> : null}
      </section>
      <section className="card grid gap-4 p-4" aria-labelledby="unit-details-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="unit-details-title" className="font-semibold">{t('record.details')}</h2>
          {editHref ? <Link href={editHref} className="btn btn-ghost btn-sm">{t('unit.edit')}</Link> : null}
        </div>
        <dl className="dl-grid" data-testid="unit-details">
          <div><dt>{t('fields.code')}</dt><dd className="tabular">{unit.code}</dd></div>
          <div><dt>{t('fields.unitKind')}</dt><dd>{t(`vocab.unitKind.${unit.unit_kind}`)}</dd></div>
          {unit.label ? <div><dt>{t('fields.label')}</dt><dd>{unit.label}</dd></div> : null}
          <div><dt>{t('fields.project')}</dt><dd><Link className="link" href={`/d/${district}/projects/${project.id}`}>{labelOf(locale, project.name_en, project.name_te)}</Link></dd></div>
          {unit.unit_kind === 'individual_enterprise' ? (
            <div><dt>{t('fields.shg')}</dt><dd data-testid="unit-shg">{unit.shg_id ? (unit.shg_name_en ? (
              permissions.has(permissionOf('institutions.registry'))
                ? <Link className="link" href={`/d/${district}/institutions/${unit.shg_id}`}>{labelOf(locale, unit.shg_name_en, unit.shg_name_te)}</Link>
                : labelOf(locale, unit.shg_name_en, unit.shg_name_te)) : t('links.notVisible')) : dash}
              {unit.shg_code ? <span className="block text-xs text-muted">{unit.shg_code}</span> : null}</dd></div>
          ) : null}
          <div><dt>{t('fields.mandal')}</dt><dd>{labelOf(locale, unit.mandal_name_en, unit.mandal_name_te) || dash}</dd></div>
          <div><dt>{t('fields.village')}</dt><dd>{unit.place_level === 'village' ? labelOf(locale, unit.place_name_en, unit.place_name_te) : t('record.wholeMandal')}</dd></div>
          {unit.sector_code ? <div><dt>{t('fields.sector')}</dt><dd>{labelOf(locale, unit.sector_name_en, unit.sector_name_te)}{unit.sector_group ? ` · ${t(`vocab.sectorGroup.${unit.sector_group}`)}` : ''}</dd></div> : null}
          <div><dt>{t('fields.activity')}</dt><dd>{labelOf(locale, unit.activity_en, unit.activity_te) || dash}</dd></div>
          {unit.unit_kind === 'individual_enterprise' ? (
            <div><dt>{t('fields.enterpriseStatus')}</dt><dd>{unit.is_new_enterprise === null ? dash : t(`vocab.enterprise.${unit.is_new_enterprise ? 'new' : 'existing'}`)}</dd></div>
          ) : null}
          <div><dt>{t('fields.investmentAmount')}</dt><dd className="tabular">{rupees(locale, unit.investment_amount)}</dd></div>
          <div><dt>{t('fields.creditAmount')}</dt><dd className="tabular">{rupees(locale, unit.credit_amount)}</dd></div>
          <div><dt>{t('fields.creditProgramme')}</dt><dd>{unit.credit_programme_id ? labelOf(locale, unit.credit_programme_name_en, unit.credit_programme_name_te) : dash}</dd></div>
          <div><dt>{t('fields.unitStart')}</dt><dd>{formatDay(locale, unit.start_date)}</dd></div>
        </dl>
        {unit.unit_kind === 'individual_enterprise' ? <p className="text-xs text-muted">{t('unit.noPersonalData')}</p> : null}
      </section>
      <section className="card" aria-labelledby="unit-ms-title">
        <h2 id="unit-ms-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('record.milestones')}</h2>
        {milestones.length === 0 ? <p className="p-4 text-sm text-muted">{t('milestones.none')}</p> : (
          <ScrollRegion label={t('record.milestones')} card={false}>
            <table className="data-table" data-testid="unit-milestones">
              <thead><tr><th scope="col">{t('fields.milestone')}</th><th scope="col">{t('milestones.plannedCol')}</th><th scope="col">{t('milestones.actualCol')}</th><th scope="col">{t('fields.status')}</th></tr></thead>
              <tbody>
                {milestones.map((m) => (
                  <tr key={m.id}>
                    <td>{labelOf(locale, m.name_en, m.name_te)}</td>
                    <td>{m.planned_on ? formatDay(locale, m.planned_on) : t('milestones.noPlan')}</td>
                    <td>{m.actual_on ? formatDay(locale, m.actual_on) : dash}</td>
                    <td>
                      <span className="pill" data-tone={milestoneTone(m.state)}>{t(`vocab.milestone.${m.state}`)}</span>
                      {m.delay_reason_code ? <span className="block text-xs">{labelOf(locale, m.delay_reason_name_en, m.delay_reason_name_te)}</span> : null}
                      {(m.state === 'overdue' || m.state === 'reached_late') && canReason ? (
                        <DelayReasonForm district={district} milestoneId={m.id} back={base} title={labelOf(locale, m.name_en, m.name_te)}
                          reasons={reasonOptions(vocab, locale)} current={m.delay_reason_code} note={m.delay_note} />
                      ) : null}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </ScrollRegion>
        )}
      </section>
      {canEvent ? (
        <section className="card grid gap-3 p-4" aria-labelledby="unit-event-title">
          <h2 id="unit-event-title" className="font-semibold">{t('event.add')}</h2>
          <EventForm district={district} projectId={project.id} unitId={unit.id} kinds={['status_change', 'progress_update', 'issue']} stages={choices}
            reasons={reasonOptions(vocab, locale)} legs={[]} clientUuid={randomUUID()} returnTo={returnTo} cancelHref={base} compact />
        </section>
      ) : null}
      <section className="card grid gap-3 p-4" aria-labelledby="unit-tl-title">
        <h2 id="unit-tl-title" className="font-semibold">{t('record.tabs.timeline')}</h2>
        <EventTimeline rows={events} template={project.template} testId="unit-timeline" />
      </section>
    </div>
  );
}
