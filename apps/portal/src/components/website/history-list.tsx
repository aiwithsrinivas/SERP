import { getLocale, getTranslations } from 'next-intl/server';
import type { HistoryRow } from '@serp/db/website';
import { EmptyState } from '@/components/empty-state';

/** "Who did what and when" for one item, from the audit log (portal.website_history). Newest first. */
export async function HistoryList({ rows }: { rows: HistoryRow[] }) {
  const [t, locale] = await Promise.all([getTranslations('website'), getLocale()]);
  const when = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  const status = (s: string | null) => (s ? t(`status.${s}`) : '');
  return (
    <section className="card" aria-labelledby="history-title">
      <h2 id="history-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('history.title')}</h2>
      {rows.length === 0 ? <div className="p-4"><EmptyState title={t('history.empty')} /></div> : (
        <ol className="grid gap-0" data-testid="history">
          {rows.map((r, i) => (
            <li key={`${r.at}-${i}`} className="grid gap-1 border-b border-border-subtle px-4 py-3 last:border-b-0">
              <p className="text-sm">
                <span className="font-medium">
                  {r.event === 'created' ? t('history.created', { status: status(r.to_status) })
                    : r.event === 'edited' ? t('history.edited')
                      : t('history.moved', { from: status(r.from_status), to: status(r.to_status) })}
                </span>
                <span className="text-muted"> · {r.actor_name ?? t('history.someone')} · <time dateTime={r.at}>{when.format(new Date(r.at))}</time></span>
              </p>
              {r.note ? <p className="text-sm"><span className="text-muted">{t('history.note')}: </span>{r.note}</p> : null}
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
