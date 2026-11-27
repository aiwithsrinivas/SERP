import type { Metadata } from 'next';
import { getLocale, getTranslations } from 'next-intl/server';
import { Icon } from '@/components/icon';
import { FaTasks } from '@/components/fieldapp/fa-tasks';
import { FaSyncResult, FaTodayCards } from '@/components/fieldapp/fa-ui';
import { phoneTasks, requireFieldApp } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('tabs.today') };
}

/**
 * Today (MOBILE_ARCHITECTURE §6): greeting, the phone's own cards (not synced for too long, needs attention, waiting,
 * signed out), big quick actions (record an update, a visit, send a report: each only when the server offers that kind),
 * and My tasks when the tasks module is installed (capability check): Mark done for a task without a form, Send the
 * report for a form task.
 */
export default async function FieldHome({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, locale] = await Promise.all([getTranslations('fieldApp.home'), getLocale()]);
  const tasks = s.caps.modules.tasks ? await phoneTasks(s.be, district, locale) : null;
  const base = `/f/${district}`;
  const name = s.ctx.user?.full_name;
  return (
    <>
      <div className="grid gap-1">
        <h1 className="fa-h1">{name ? t('greeting', { name }) : t('greetingNoName')}</h1>
        <p className="fa-note">{t('intro')}</p>
      </div>
      <FaTodayCards base={base} />
      <FaSyncResult />
      <section aria-labelledby="fa-quick" className="grid gap-3">
        <h2 id="fa-quick" className="fa-h2">{t('quick')}</h2>
        <div className="fa-quick">
          {s.caps.kinds.proj_event ? (
            <a href={`${base}/update`} data-testid="fa-quick-update"><Icon name="plus" /><b>{t('record')}</b><span>{t('recordHint')}</span></a>
          ) : null}
          {s.caps.kinds.field_visit ? (
            <a href={`${base}/visit`} data-testid="fa-quick-visit"><Icon name="map" /><b>{t('visit')}</b><span>{t('visitHint')}</span></a>
          ) : null}
          {s.caps.kinds.field_report ? (
            <a href={`${base}/report`} data-testid="fa-quick-report"><Icon name="clipboard" /><b>{t('report')}</b><span>{t('reportHint')}</span></a>
          ) : null}
          <a href={`${base}/sync`}><Icon name="sync" /><b>{t('sync')}</b><span>{t('syncHint')}</span></a>
          <a href={`${base}/settings`}><Icon name="settings" /><b>{t('settings')}</b><span>{t('settingsHint')}</span></a>
        </div>
      </section>
      {tasks ? <FaTasks tasks={tasks} base={base} district={district} canMarkDone={s.caps.kinds.task_done} canReport={s.caps.kinds.field_report} /> : null}
      <a className="fa-link" href={`/d/${district}`}>{t('portal')}</a>
    </>
  );
}
