import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import type { TaskRow } from '@serp/db/work';
import type { CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip } from '@/components/collection/parts';
import { Notice } from '@/components/notice';
import { formatDay, localName } from '@/lib/names';
import { workErrorParam } from '@/lib/work-forms';
import { bucketTone, priorityTone, statusTone, taskTitle } from '@/lib/work-view';

type T = (key: string, values?: Record<string, string | number>) => string;

const DONE = ['saved', 'in_progress', 'blocked', 'done', 'cancelled', 'assigned', 'watcher', 'unwatched', 'reminded', 'escalated', 'acknowledged',
  'enabled', 'disabled'] as const;

/** Confirmation (?done=) and refusal (?error=) after a redirect. Only known keys are shown. */
export async function WorkNotices({ done, error }: { done?: string; error?: string }) {
  const t = await getTranslations('tasks.done');
  const tAll = await getTranslations();
  const refused = workErrorParam(error);
  return (
    <>
      {done && (DONE as readonly string[]).includes(done) ? <Notice tone="ok">{t(done)}</Notice> : null}
      {refused ? <Notice tone="error">{tAll(refused)}</Notice> : null}
    </>
  );
}

/** Who owns a task, in words: you, a person (name when readable), or the group of a permission's holders. */
export function ownerLabel(t: T, r: Pick<TaskRow, 'owner_user_id' | 'owner_name' | 'owner_permission' | 'my_part'>, me: string): string {
  if (r.owner_user_id === me) return t('owner.you');
  if (r.owner_user_id) return r.owner_name ?? t('owner.someone');
  return t('owner.group', { permission: r.owner_permission ?? '' });
}

export function placeLabel(t: T, locale: string, r: Pick<TaskRow, 'place_level' | 'place_name_en' | 'place_name_te'>): string {
  return r.place_level === 'district' ? t('fields.districtWide') : localName(locale, r.place_name_en ?? '', r.place_name_te);
}

/** One task as a collection card + table cells (My tasks and the team board). */
export function taskItem(t: T, locale: string, r: TaskRow, root: string, me: string, group: string): CollectionItem {
  const title = taskTitle(locale, r);
  const due = formatDay(locale, r.due_on);
  const owner = ownerLabel(t, r, me);
  const place = placeLabel(t, locale, r);
  return {
    id: r.id,
    group,
    search: [title, r.title_en, r.project_code, owner].filter(Boolean).join(' '),
    sort: { due: r.due_on, priority: ['urgent', 'high', 'normal', 'low'].indexOf(r.priority), title },
    facets: { status: r.status, priority: r.priority },
    card: (
      <ColCard testId="task-card" data={{ status: r.status, bucket: r.bucket }} title={title} href={`${root}/${r.id}`}
        titleNote={r.project_code ? `${r.project_code} · ${t(`vocab.source.${r.source_type}`)}` : t(`vocab.source.${r.source_type}`)}
        tone={bucketTone(r.bucket)}
        chips={<>
          <ColChip tone={statusTone(r.status)}>{t(`vocab.status.${r.status}`)}</ColChip>
          {r.priority !== 'normal' ? <ColChip tone={priorityTone(r.priority)}>{t(`vocab.priority.${r.priority}`)}</ColChip> : null}
          {r.escalated_to_me ? <ColChip tone="bad" testId="task-escalated-to-me">{t('cards.escalatedToYou')}</ColChip> : null}
        </>}
        meta={<><span>{owner}</span><span>{place}</span></>}
        value={t('cards.due', { date: due })}
        valueNote={r.days_overdue > 0 ? t('cards.overdueBy', { n: r.days_overdue }) : undefined}
        footer={<>
          {r.escalation_level > 0 ? <span className="pill" data-tone={r.escalation_open ? 'bad' : 'warn'}>{t('cards.level', { n: r.escalation_level })}</span> : null}
          {r.form_key ? <span>{t('cards.byForm')}</span> : null}
          {r.status === 'blocked' && r.blocked_reason ? <span>{t('cards.blocked', { reason: r.blocked_reason })}</span> : null}
        </>}
        actions={<ColAction href={`${root}/${r.id}`} label={t('cards.openOf', { title })}>{t('cards.open')}</ColAction>} />
    ),
    cells: [
      { text: title, href: `${root}/${r.id}`, sub: r.project_code ?? t(`vocab.source.${r.source_type}`) },
      { text: t(`vocab.status.${r.status}`), tone: statusTone(r.status) },
      { text: due, sub: r.days_overdue > 0 ? t('cards.overdueBy', { n: r.days_overdue }) : undefined, tone: bucketTone(r.bucket) },
      owner,
      place,
      { text: r.escalation_level > 0 ? t('cards.level', { n: r.escalation_level }) : '—', tone: r.escalation_open ? 'bad' : 'muted' },
    ],
  };
}

export function taskColumns(t: T) {
  return [
    { label: t('fields.title') }, { label: t('fields.status') }, { label: t('fields.due') }, { label: t('fields.owner') },
    { label: t('fields.place') }, { label: t('fields.escalation') },
  ];
}

export function BackLink({ href, label }: { href: string; label: string }) {
  return <nav aria-label={label} className="text-sm"><Link href={href} className="link">{label}</Link></nav>;
}
