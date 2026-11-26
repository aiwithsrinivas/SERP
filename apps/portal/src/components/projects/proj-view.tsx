import { getLocale, getTranslations } from 'next-intl/server';
import { stageName, type EventRow, type MilestoneRow, type Template } from '@serp/db/projects';
import { Notice } from '@/components/notice';
import { formatDay } from '@/lib/names';
import { projErrorParam } from '@/lib/projects-forms';
import { canonicalTone, labelOf, milestoneTone, reviewTone } from '@/lib/projects-view';

/** Canonical status chip: the configured label, with a tone (text is always shown: WCAG 1.4.1). */
export function StatusChip({ code, label, testId }: { code: string; label: string; testId?: string }) {
  return <span className="pill" data-tone={canonicalTone(code)} data-canonical={code} data-testid={testId}>{label}</span>;
}

/** The outcome of the last save or step, from the query string (only known keys are shown). */
export async function ProjNotices({ saved, done, error }: { saved?: string; done?: string; error?: string }) {
  const t = await getTranslations('projects.shared');
  const tAll = await getTranslations();
  const refused = projErrorParam(error);
  const known = ['recorded', 'pending', 'accepted', 'returned', 'ended'];
  return (
    <>
      {saved === '1' ? <Notice tone="ok">{t('saved')}</Notice> : null}
      {done && known.includes(done) ? <Notice tone={done === 'pending' ? 'info' : 'ok'}>{t(`done.${done}`)}</Notice> : null}
      {refused ? <Notice tone="error">{tAll(refused)}</Notice> : null}
    </>
  );
}

/** Horizontal milestone tracker (planned vs actual), one step per milestone, as an ordered list (keyboard and screen-reader friendly). */
export async function MilestoneTrack({ rows, testId }: { rows: MilestoneRow[]; testId?: string }) {
  const [t, locale] = await Promise.all([getTranslations('projects'), getLocale()]);
  if (rows.length === 0) return <p className="text-sm text-muted">{t('milestones.none')}</p>;
  return (
    <ol className="proj-track" data-testid={testId}>
      {rows.map((m) => (
        <li key={m.id} className="proj-track-step" data-state={m.state}>
          <span className="proj-track-dot" aria-hidden="true" />
          <span className="font-medium">{labelOf(locale, m.name_en, m.name_te)}</span>
          <span className="pill w-fit" data-tone={milestoneTone(m.state)}>{t(`vocab.milestone.${m.state}`)}</span>
          <span className="text-xs text-muted">
            {m.planned_on ? t('milestones.planned', { date: formatDay(locale, m.planned_on) }) : t('milestones.noPlan')}
          </span>
          {m.actual_on ? <span className="text-xs text-muted">{t('milestones.actual', { date: formatDay(locale, m.actual_on) })}</span> : null}
          {m.days_late ? <span className="text-xs">{t('milestones.daysLate', { n: m.days_late })}</span> : null}
        </li>
      ))}
    </ol>
  );
}

/** Vertical event timeline: what happened, when, who, review state and the reviewer's note. */
export async function EventTimeline({ rows, template, testId }: { rows: EventRow[]; template: Template; testId?: string }) {
  const [t, locale] = await Promise.all([getTranslations('projects'), getLocale()]);
  if (rows.length === 0) return <p className="text-sm text-muted">{t('timeline.empty')}</p>;
  const level = (e: EventRow) => (e.unit_id ? 'unit' : 'project');
  return (
    <ol className="proj-timeline" data-testid={testId}>
      {rows.map((e) => (
        <li key={e.id} className="proj-timeline-item">
          <div className="flex flex-wrap items-center gap-2">
            <span className="font-medium">{t(`vocab.eventKind.${e.kind}`)}</span>
            {e.kind === 'status_change' ? (
              <span>{t('timeline.move', { from: stageName(template, level(e), e.from_stage, locale), to: stageName(template, level(e), e.to_stage, locale) })}</span>
            ) : null}
            {e.kind === 'handover' ? (
              <span>{t('timeline.handover', { from: labelOf(locale, e.leg_name_en, e.leg_name_te), to: labelOf(locale, e.to_leg_name_en, e.to_leg_name_te) })}</span>
            ) : null}
            {e.unit_code ? <span className="text-xs text-muted">{e.unit_code}</span> : null}
            <span className="pill" data-tone={reviewTone(e.review_state)}>{t(`vocab.review.${e.review_state}`)}</span>
          </div>
          <p className="text-xs text-muted">
            {t('timeline.when', { date: formatDay(locale, e.occurred_at), name: e.author_name ?? t('timeline.someone') })}
            {e.reviewed_at ? ` · ${t('timeline.reviewed', { date: formatDay(locale, e.reviewed_at), name: e.reviewed_by_name ?? t('timeline.someone') })}` : ''}
          </p>
          {e.reason_code ? <p className="text-sm">{t('timeline.reason', { reason: labelOf(locale, e.reason_name_en, e.reason_name_te) || e.reason_code })}</p> : null}
          {e.note ? <p className="whitespace-pre-line text-sm">{e.note}</p> : null}
          {Object.keys(e.quantities).length > 0 ? (
            <p className="text-sm">{Object.entries(e.quantities).map(([k, v]) => `${k.replaceAll('_', ' ')}: ${v}`).join(' · ')}</p>
          ) : null}
          {e.review_note ? <p className="text-sm"><span className="font-medium">{t('timeline.reviewNote')}</span> {e.review_note}</p> : null}
        </li>
      ))}
    </ol>
  );
}
