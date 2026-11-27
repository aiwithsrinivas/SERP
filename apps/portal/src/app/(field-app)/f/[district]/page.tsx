import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { Icon } from '@/components/icon';
import { FaSyncResult, FaTodayCards } from '@/components/fieldapp/fa-ui';
import { requireFieldApp } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('tabs.today') };
}

/**
 * Today (MOBILE_ARCHITECTURE §6): greeting, the phone's own cards (not synced for too long, needs attention, waiting,
 * signed out), My tasks only when the tasks module is installed (capability check), and big quick actions.
 */
export default async function FieldHome({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const t = await getTranslations('fieldApp.home');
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
          {s.caps.modules.tasks ? (
            <a href={`/d/${district}/tasks`} data-testid="fa-tasks-card"><Icon name="clock" /><b>{t('tasks')}</b><span>{t('tasksHint')}</span></a>
          ) : null}
          {s.caps.kinds.proj_event ? (
            <a href={`${base}/update`} data-testid="fa-quick-update"><Icon name="plus" /><b>{t('record')}</b><span>{t('recordHint')}</span></a>
          ) : null}
          <a href={`${base}/sync`}><Icon name="sync" /><b>{t('sync')}</b><span>{t('syncHint')}</span></a>
          <a href={`${base}/settings`}><Icon name="settings" /><b>{t('settings')}</b><span>{t('settingsHint')}</span></a>
        </div>
      </section>
      <a className="fa-link" href={`/d/${district}`}>{t('portal')}</a>
    </>
  );
}
