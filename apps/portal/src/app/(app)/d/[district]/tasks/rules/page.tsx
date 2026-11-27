import type { Metadata } from 'next';
import { forbidden, notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { formatDayList, type ReminderRules } from '@serp/db/work';
import { RuleForm } from '@/components/work/task-forms';
import { WorkNotices } from '@/components/work/work-view';
import { reminderRules, requireTasks } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('rules.title') };
}

type Values = ReminderRules['effective'];

/**
 * Reminder and escalation rules (CORE_FOUNDATION §14.7.1): the platform default (read-only here: the Super Admin sets it), the
 * values in force in this district, and the district override of the fields the delegation reminder_rules.override allows
 * (default: reminder days, overdue reminders, Sunday shift, in-app / email). The ladder, blocked threshold and acknowledge
 * hold stay with the Super Admin. Needs work.reminder_rule.manage (else 403).
 */
// helpKey: tasks.rules
export default async function RulesPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district } = await params;
  const s = await requireTasks(district);
  if (!s.overview.can.rules_read) forbidden();
  const [t, tv, rules, f] = await Promise.all([getTranslations('tasks.rules'), getTranslations('tasks.vocab'), reminderRules(s.be, district), searchParams]);
  if (!rules) notFound();
  const yesNo = (v: boolean | null) => (v === null ? '—' : v ? tv('yes') : tv('no'));
  const values = (v: Values, testId: string) => (
    <dl className="kv" data-testid={testId}>
      <dt>{t('beforeDays')}</dt><dd>{formatDayList(v.before_days) || '—'}</dd>
      <dt>{t('overdue_daily')}</dt><dd>{yesNo(v.overdue_daily)}</dd>
      <dt>{t('holiday_shift')}</dt><dd>{yesNo(v.holiday_shift)}</dd>
      <dt>{t('channels')}</dt><dd>{(v.channels ?? []).map((c) => tv(`channel.${c}`)).join(', ') || '—'}</dd>
      <dt>{t('blockedDays')}</dt><dd>{v.blocked_days ?? '—'}</dd>
      <dt>{t('ackHold')}</dt><dd>{v.ack_hold_days ?? '—'}</dd>
    </dl>
  );
  const ladder = rules.effective.ladder ?? [];
  return (
    <div className="grid gap-5">
      <WorkNotices done={f.done} error={f.error} />
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
      </div>
      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="eff-head">
          <h2 id="eff-head" className="text-lg font-semibold">{t('effective')}</h2>
          {values(rules.effective, 'rules-effective')}
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="pl-head">
          <h2 id="pl-head" className="text-lg font-semibold">{t('platform')}</h2>
          <p className="text-xs text-muted">{t('platformNote')}</p>
          {values(rules.platform, 'rules-platform')}
        </section>
      </div>
      <section className="card grid gap-3 p-4" aria-labelledby="lad-head" data-testid="rules-ladder">
        <h2 id="lad-head" className="text-lg font-semibold">{t('ladder')}</h2>
        <p className="text-xs text-muted">{t('ladderNote')}</p>
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="lad-head">
          <table className="table">
            <thead><tr><th scope="col">{t('level')}</th><th scope="col">{t('afterDays')}</th><th scope="col">{t('targets')}</th></tr></thead>
            <tbody>
              {ladder.map((l) => (
                <tr key={l.level}>
                  <td>{l.level}</td>
                  <td>{t('afterDaysValue', { n: l.after_days })}</td>
                  <td>{l.targets.map((x) => (x.kind === 'project_owner' ? t('target.project_owner') : t(`target.${x.kind}`, { permission: x.permission ?? '' }))).join(' → ')}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
      <section className="card grid gap-3 p-4" aria-labelledby="ovr-head">
        <h2 id="ovr-head" className="text-lg font-semibold">{t('override')}</h2>
        {s.overview.can.rules && rules.limits.fields.length > 0 ? (
          <>
            <p className="text-sm text-muted">{t('overrideNote')}</p>
            <RuleForm district={district} platform={rules.platform} fields={rules.limits.fields} channels={rules.limits.channels}
              current={rules.district ? {
                before_days: rules.district.before_days, overdue_daily: rules.district.overdue_daily, holiday_shift: rules.district.holiday_shift,
                channels: rules.district.channels, note: rules.district.note, row_version: rules.district.row_version,
              } : null} />
          </>
        ) : (
          <p className="text-sm text-muted" data-testid="rules-locked">{t('notDelegated')}</p>
        )}
      </section>
    </div>
  );
}
