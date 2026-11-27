'use client';

import { useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import type { OutboxItem } from '@/lib/fieldapp/outbox';
import { syncTime } from '@/lib/fieldapp/status';
import { useFieldApp } from './fa-provider';
import { FaSyncResult } from './fa-ui';

/**
 * Sent and waiting (MOBILE_ARCHITECTURE §6.2 "Me → Sync" and the Sent tab): needs attention (with the server's message,
 * Try again / Remove), waiting to send, sent (kept 30 days), the last successful sync, Sync now and the last five syncs.
 * Everything comes from the phone's own outbox; nothing is removed unless the user removes it.
 */
export function FaSent() {
  const t = useTranslations('fieldApp.sent');
  const tk = useTranslations('fieldApp');
  const locale = useLocale();
  const app = useFieldApp();
  const time = (iso: string) => syncTime(iso, locale, app.now);
  const attention = app.items.filter((i) => i.status === 'attention');
  const waiting = app.items.filter((i) => i.status === 'queued' || i.status === 'sending');
  const sent = app.items.filter((i) => i.status === 'sent').reverse();

  return (
    <div className="grid gap-5">
      <section className="fa-card" data-testid="fa-sync-panel">
        <p className="fa-lead" data-testid="fa-last-sync">{app.lastSuccessAt ? t('lastSync', { time: time(app.lastSuccessAt) }) : t('never')}</p>
        <button type="button" className="fa-btn fa-btn-primary fa-btn-block" onClick={() => void app.syncNow()} disabled={app.syncing} data-testid="fa-sync-now">
          {app.syncing ? t('syncing') : t('syncNow')}
        </button>
        <FaSyncResult />
      </section>

      {app.ready && app.items.length === 0 ? <p className="fa-note" data-testid="fa-empty">{t('emptyAll')}</p> : null}

      {attention.length > 0 ? (
        <section aria-labelledby="fa-att" className="grid gap-3" data-testid="fa-group-attention">
          <h2 id="fa-att" className="fa-h2">{t('attention', { n: attention.length })}</h2>
          <p className="fa-note">{t('attentionHelp')}</p>
          {attention.map((i) => <Item key={i.clientUuid} item={i} time={time} kindLabel={tk(`kinds.${i.kind}`)} />)}
        </section>
      ) : null}

      {waiting.length > 0 ? (
        <section aria-labelledby="fa-wait" className="grid gap-3" data-testid="fa-group-waiting">
          <h2 id="fa-wait" className="fa-h2">{t('waiting', { n: waiting.length })}</h2>
          {waiting.map((i) => <Item key={i.clientUuid} item={i} time={time} kindLabel={tk(`kinds.${i.kind}`)} />)}
        </section>
      ) : null}

      {sent.length > 0 ? (
        <section aria-labelledby="fa-sent" className="grid gap-3" data-testid="fa-group-sent">
          <h2 id="fa-sent" className="fa-h2">{t('sentGroup', { n: sent.length })}</h2>
          <p className="fa-note">{t('sentHelp')}</p>
          {sent.map((i) => <Item key={i.clientUuid} item={i} time={time} kindLabel={tk(`kinds.${i.kind}`)} />)}
        </section>
      ) : null}

      <section aria-labelledby="fa-runs" className="grid gap-2">
        <h2 id="fa-runs" className="fa-h2">{t('runs')}</h2>
        {app.runs.length === 0 ? <p className="fa-note">{t('noRuns')}</p> : (
          <ul className="fa-runs" data-testid="fa-runs">
            {app.runs.map((r) => (
              <li key={r.at}>{r.ok ? t('runOk', { time: time(r.at), pushed: r.pushed, failed: r.failed })
                : t('runFail', { time: time(r.at), reason: t(`reasons.${reasonKey(r.error)}`) })}</li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}

const REASONS = new Set(['offline', 'signed_out', 'forbidden', 'server', 'conflict', 'rejected']);
const reasonKey = (r: string | null) => (r && REASONS.has(r) ? r : 'server');

function Item({ item, time, kindLabel }: { item: OutboxItem; time: (iso: string) => string; kindLabel: string }) {
  const t = useTranslations('fieldApp.sent');
  const tk = useTranslations('fieldApp.eventKinds');
  const app = useFieldApp();
  const [confirm, setConfirm] = useState(false);
  const title = typeof item.payload.title === 'string' ? item.payload.title : kindLabel;
  const eventKind = typeof item.payload.kind === 'string' && ['progress_update', 'issue', 'status_change'].includes(item.payload.kind)
    ? tk(item.payload.kind as 'progress_update') : null;
  const note = typeof item.payload.note === 'string' ? item.payload.note : null;
  const stateKey = item.state && ['pending', 'auto_accepted', 'accepted', 'returned', 'submitted', 'done'].includes(item.state) ? item.state : null;
  return (
    <article className="fa-item" data-status={item.status} data-testid="fa-item" data-client-uuid={item.clientUuid}>
      <h3 className="fa-item-title">{title}</h3>
      <p className="fa-item-sub">{kindLabel}{eventKind ? ` · ${eventKind}` : ''}{note ? ` · ${note}` : ''}</p>
      <p className="fa-item-sub">
        {item.status === 'sent' && item.sentAt ? t('sentAt', { time: time(item.sentAt) }) : t('saved', { time: time(item.createdAt) })}
        {stateKey ? ` · ${t(`state.${stateKey}`)}` : ''}
      </p>
      {item.outcome === 'duplicate' ? <p className="fa-item-sub">{t('duplicate')}</p> : null}
      {item.status === 'attention' && item.serverMessage ? <p className="fa-error" data-testid="fa-server-message">{t('serverSays', { message: item.serverMessage })}</p> : null}
      {item.status !== 'sent' && item.lastError && item.status !== 'attention' ? (
        <p className="fa-item-sub">{t('lastTry', { reason: t(`reasons.${reasonKey(item.lastError)}`) })}</p>
      ) : null}
      <details className="fa-details">
        <summary>{t('details')}</summary>
        <dl>
          <dt>{t('kind')}</dt><dd>{kindLabel}</dd>
          <dt>{t('reference')}</dt><dd className="fa-mono">{item.clientUuid}</dd>
          <dt>{t('attempts', { n: item.attempts })}</dt><dd>{item.lastAttemptAt ? time(item.lastAttemptAt) : '—'}</dd>
        </dl>
      </details>
      {item.status === 'attention' ? (
        confirm ? (
          <div className="fa-actions" role="group">
            <p className="fa-note">{t('discardConfirm')}</p>
            <button type="button" className="fa-btn fa-btn-danger" onClick={() => void app.discard(item.clientUuid)}>{t('discardYes')}</button>
            <button type="button" className="fa-btn" onClick={() => setConfirm(false)}>{t('cancel')}</button>
          </div>
        ) : (
          <div className="fa-actions">
            <button type="button" className="fa-btn fa-btn-primary" onClick={() => void app.retry(item.clientUuid)} data-testid="fa-retry">{t('retry')}</button>
            <button type="button" className="fa-btn" onClick={() => setConfirm(true)}>{t('discard')}</button>
          </div>
        )
      ) : null}
    </article>
  );
}
