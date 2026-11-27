'use client';

import { useEffect, useRef, useState } from 'react';
import { useTranslations } from 'next-intl';
import { signOutAction } from '@/app/actions/session';
import { FIELD_APP_VERSION } from '@/lib/fieldapp/registry';
import { useFieldApp } from './fa-provider';

/** This phone: the random installation id and the app version (support staff ask for these first, §6.2). */
export function FaDevice() {
  const t = useTranslations('fieldApp.me');
  const app = useFieldApp();
  const [id, setId] = useState<string | null>(null);
  const { deviceId } = app;
  useEffect(() => {
    void deviceId().then(setId).catch(() => setId(null));
    // Read once: the id never changes for this installation.
  }, []);
  return (
    <div className="grid gap-1">
      <p className="fa-note" data-testid="fa-device-id">{t('deviceId', { id: id ? id.slice(0, 8) : '—' })}</p>
      <p className="fa-note">{t('version', { v: FIELD_APP_VERSION })}</p>
    </div>
  );
}

/**
 * Sign out (MOBILE_ARCHITECTURE §4, SECURITY_DESIGN): clears this app's outbox and cached pages, then ends the session. With
 * updates not yet sent it first warns and asks for an explicit confirmation; nothing unsent is lost silently.
 */
export function FaSignOut() {
  const t = useTranslations('fieldApp.me');
  const app = useFieldApp();
  const form = useRef<HTMLFormElement>(null);
  const [unsent, setUnsent] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);

  async function start(confirmed: boolean) {
    setBusy(true);
    const r = await app.signOutGuard(confirmed);
    if (!r.cleared) {
      setUnsent(r.unsent);
      setBusy(false);
      return;
    }
    form.current?.requestSubmit();
  }

  return (
    <div className="grid gap-3" data-testid="fa-signout">
      <p className="fa-note">{t('signOutIntro')}</p>
      {unsent !== null ? (
        <div className="fa-card" data-tone="bad" role="alert" data-testid="fa-signout-warning">
          <p>{t('signOutUnsent', { n: unsent })}</p>
          <div className="fa-actions">
            <button type="button" className="fa-btn fa-btn-danger" disabled={busy} onClick={() => void start(true)} data-testid="fa-signout-confirm">
              {t('signOutConfirm')}
            </button>
            <button type="button" className="fa-btn" disabled={busy} onClick={() => setUnsent(null)}>{t('signOutCancel')}</button>
          </div>
        </div>
      ) : (
        <button type="button" className="fa-btn fa-btn-block" disabled={busy} onClick={() => void start(false)} data-testid="fa-signout-start">
          {busy ? t('signingOut') : t('signOut')}
        </button>
      )}
      <form ref={form} action={signOutAction} hidden />
    </div>
  );
}
