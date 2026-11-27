'use client';

import { usePathname } from 'next/navigation';
import { useEffect, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { Icon } from '@/components/icon';
import { syncTime } from '@/lib/fieldapp/status';
import { useFieldApp } from './fa-provider';

/** Top bar status (MOBILE_ARCHITECTURE §6.2): one tappable line; tapping syncs now. */
export function FaStatusBar() {
  const t = useTranslations('fieldApp.status');
  const locale = useLocale();
  const app = useFieldApp();
  const s = app.status;
  const time = s.at ? syncTime(s.at, locale, app.now) : '';
  const text = app.syncing ? t('syncing')
    : s.kind === 'attention' ? t('attention', { n: s.n })
      : s.kind === 'offline' ? (s.n > 0 ? t('offlineWaiting', { n: s.n }) : t('offline'))
        : s.kind === 'waiting' ? t('waiting', { n: s.n })
          : s.kind === 'never' ? t('never')
            : t(s.kind === 'stale' ? 'stale' : 'synced', { time });
  return (
    <button type="button" className="fa-status" data-tone={s.tone} data-kind={s.kind} data-testid="fa-status"
      onClick={() => void app.syncNow()} disabled={app.syncing} aria-label={`${t('label')}: ${text}. ${t('tapToSync')}`}>
      <Icon name={s.kind === 'offline' ? 'wifiOff' : s.kind === 'attention' ? 'alert' : s.kind === 'synced' ? 'check' : 'sync'} />
      <span aria-live="polite">{text}</span>
    </button>
  );
}

/** Result of the last sync in plain words ("Synced: 1 sent", "No signal. Will sync when there is signal."). */
export function FaSyncResult() {
  const t = useTranslations('fieldApp.result');
  const { lastResult: r } = useFieldApp();
  if (!r) return null;
  const text = r.error === 'offline' ? t('offline') : r.error === 'signed_out' ? t('signedOut') : r.error ? t('server')
    : r.failed > 0 ? t('refused', { n: r.pushed, failed: r.failed }) : r.pushed > 0 ? t('sent', { n: r.pushed }) : t('upToDate');
  return <p className="fa-note" role="status" data-testid="fa-sync-result">{text}</p>;
}

/** Bottom tabs: Today · Update · Sent · Me (plain links: each page also opens from the phone's cache without signal). */
export function FaTabs({ base }: { base: string }) {
  const t = useTranslations('fieldApp.tabs');
  const path = usePathname();
  const { counts } = useFieldApp();
  const tabs = [
    { href: base, label: t('today'), icon: 'home' as const, exact: true },
    { href: `${base}/update`, label: t('update'), icon: 'plus' as const, exact: false },
    { href: `${base}/sync`, label: t('sent'), icon: 'sync' as const, exact: false, badge: counts.queued + counts.attention },
    { href: `${base}/settings`, label: t('me'), icon: 'users' as const, exact: false },
  ];
  return (
    <nav className="fa-tabs" aria-label={t('label')}>
      {tabs.map((tab) => {
        const active = tab.exact ? path === tab.href : path === tab.href || path.startsWith(`${tab.href}/`);
        return (
          <a key={tab.href} href={tab.href} className="fa-tab" aria-current={active ? 'page' : undefined} data-testid={`fa-tab-${tab.icon}`}>
            <Icon name={tab.icon} />
            <span>{tab.label}</span>
            {tab.badge ? <span className="fa-badge" aria-hidden="true">{tab.badge}</span> : null}
          </a>
        );
      })}
    </nav>
  );
}

/** Cards on Today that depend on the phone: not synced for too long, needs attention, waiting, signed out. */
export function FaTodayCards({ base }: { base: string }) {
  const t = useTranslations('fieldApp.home');
  const locale = useLocale();
  const app = useFieldApp();
  if (!app.ready) return null;
  const s = app.status;
  return (
    <>
      {app.signedOut ? (
        <section className="fa-card" data-tone="bad" data-testid="fa-card-signed-out">
          <h2>{t('signedOutTitle')}</h2>
          <p>{t('signedOutBody')}</p>
          <a className="fa-btn fa-btn-primary" href={`/login`}>{t('signIn')}</a>
        </section>
      ) : null}
      {s.stale ? (
        <section className="fa-card" data-tone="warn" data-testid="fa-card-stale">
          <h2>{s.at ? t('staleTitle', { time: syncTime(s.at, locale, app.now) }) : t('staleNever')}</h2>
          <p>{t('staleBody')}</p>
          <button type="button" className="fa-btn" onClick={() => void app.syncNow()} disabled={app.syncing}>{t('syncNow')}</button>
        </section>
      ) : null}
      {app.counts.attention > 0 ? (
        <section className="fa-card" data-tone="bad" data-testid="fa-card-attention">
          <h2>{t('attentionTitle', { n: app.counts.attention })}</h2>
          <p>{t('attentionBody')}</p>
          <a className="fa-btn" href={`${base}/sync`}>{t('openSent')}</a>
        </section>
      ) : null}
      {app.counts.queued > 0 ? (
        <section className="fa-card" data-tone="warn" data-testid="fa-card-waiting">
          <h2>{t('waitingTitle', { n: app.counts.queued })}</h2>
          <p>{t('waitingBody')}</p>
        </section>
      ) : null}
    </>
  );
}

interface InstallEvent extends Event {
  prompt(): Promise<void>;
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>;
}

/** Install hint: the browser's install prompt when it offers one, else how to add the app to the home screen. */
export function FaInstall() {
  const t = useTranslations('fieldApp.me');
  const [evt, setEvt] = useState<InstallEvent | null>(null);
  const [installed, setInstalled] = useState(false);
  useEffect(() => {
    setInstalled(window.matchMedia?.('(display-mode: standalone)').matches ?? false);
    const onPrompt = (e: Event) => {
      e.preventDefault();
      setEvt(e as InstallEvent);
    };
    const onInstalled = () => setInstalled(true);
    window.addEventListener('beforeinstallprompt', onPrompt);
    window.addEventListener('appinstalled', onInstalled);
    return () => {
      window.removeEventListener('beforeinstallprompt', onPrompt);
      window.removeEventListener('appinstalled', onInstalled);
    };
  }, []);
  if (installed) return <p className="fa-note" data-testid="fa-installed">{t('installDone')}</p>;
  return (
    <div className="grid gap-2" data-testid="fa-install">
      {evt ? (
        <button type="button" className="fa-btn fa-btn-primary" onClick={() => void evt.prompt().then(() => setEvt(null))}>
          <Icon name="download" />{t('installButton')}
        </button>
      ) : null}
      <p className="fa-note">{t('installHint')}</p>
      <p className="fa-note">{t('installIos')}</p>
    </div>
  );
}
