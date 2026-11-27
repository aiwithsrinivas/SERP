import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import type { SettingHistoryRow, SettingRow, SettingValue } from '@serp/db/settings';
import { EmptyState } from '@/components/empty-state';
import { Notice } from '@/components/notice';
import { localName } from '@/lib/names';
import { keySegment, rawText } from '@/lib/settings-view';
import { requireSettings, settingsHistory, settingsList } from '@/server/settings';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('settings'))('history') };
}

const KEY = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/;

/** Change history of one setting (from the audit trail): the platform default and this district's value, who and when. */
// helpKey: core.settings
export default async function SettingHistoryPage({ params }: { params: Promise<{ district: string; key: string }> }) {
  const { district, key: rawKey } = await params;
  const key = decodeURIComponent(rawKey);
  const s = await requireSettings(district);
  if (!KEY.test(key)) notFound();
  const [t, locale] = await Promise.all([getTranslations('settings'), getLocale()]);
  let row: SettingRow | undefined;
  let history: SettingHistoryRow[];
  try {
    [row, history] = await Promise.all([
      settingsList(s.be, district).then((r) => r.find((x) => x.key === key)),
      settingsHistory(s.be, district, key),
    ]);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (!row) notFound();
  const seg = keySegment(key);
  const show = (v: SettingValue) => {
    if (v === null) return t('notSet');
    if (typeof v === 'boolean') return v ? t('on') : t('off');
    if (typeof v === 'string' && t.has(`values.${seg}.${v}`)) return t(`values.${seg}.${v}`);
    return rawText(v);
  };
  const label = localName(locale, row.label_en, row.label_te);
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  return (
    <div className="grid max-w-3xl gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link className="link" href={`/d/${district}/settings`}>{t('back')}</Link></nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('historyTitle', { label })}</h1>
        <p className="mt-1 text-xs text-muted"><code>{key}</code></p>
      </div>
      {history.length === 0 ? <EmptyState title={t('historyEmpty')} /> : (
        <ol className="card grid" data-testid="setting-history">
          {history.map((h, i) => (
            <li key={`${h.at}-${i}`} className="grid gap-1 border-b border-border-subtle px-4 py-3 last:border-b-0">
              <div className="flex flex-wrap items-center gap-2 text-sm">
                <span className="font-medium">{t(`historyEvent.${h.event}`)}</span>
                <span className="pill">{t(`historyScope.${h.scope}`)}</span>
                <time className="text-muted" dateTime={h.at}>{fmt.format(new Date(h.at))}</time>
              </div>
              <p className="text-sm">
                {h.event === 'changed' ? `${show(h.before_value)} → ${show(h.after_value)}` : h.event === 'set' ? show(h.after_value) : t('historyResetNote')}
              </p>
              <p className="text-xs text-muted">{h.actor_name ?? t('historyActorHidden')}</p>
            </li>
          ))}
        </ol>
      )}
    </div>
  );
}
