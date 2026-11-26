import { getLocale, getTranslations } from 'next-intl/server';
import type { HistoryEvent } from '@serp/db/chc';
import { EmptyState } from '@/components/empty-state';

/** "Who did what and when" for one centre or cluster and its registers, from the audit log. Newest first; no values. */
export async function AgriHistory({ rows, typeLabel }: { rows: HistoryEvent[]; typeLabel: (type: string) => string }) {
  const [t, locale] = await Promise.all([getTranslations('chc.shared.history'), getLocale()]);
  const when = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  return (
    <section className="card" aria-labelledby="history-title">
      <h2 id="history-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('title')}</h2>
      {rows.length === 0 ? <div className="p-4"><EmptyState title={t('empty')} /></div> : (
        <ol data-testid="history">
          {rows.map((r, i) => (
            <li key={`${r.at}-${r.item_id}-${i}`} className="grid gap-1 border-b border-border-subtle px-4 py-3 last:border-b-0">
              <p className="text-sm">
                <span className="font-medium">{t(r.event, { type: typeLabel(r.item_type) })}</span>
                <span className="text-muted"> · {r.actor_name ?? t('someone')} · <time dateTime={r.at}>{when.format(new Date(r.at))}</time></span>
              </p>
              {r.fields.length > 0 ? <p className="text-xs text-muted">{t('fields', { fields: r.fields.join(', ') })}</p> : null}
              {r.note ? <p className="text-sm"><span className="text-muted">{t('reason')}: </span>{r.note}</p> : null}
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
