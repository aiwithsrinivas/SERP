'use client';

import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';

/**
 * A temporary password shown ONCE to the administrator who created it (Add user, Reset password), with a copy button
 * and the hand-over warning. The value lives only in this page's memory: it is not stored, logged or put in the URL,
 * and it disappears when the administrator leaves the page.
 */
export function TemporaryPassword({ value }: { value: string }) {
  const t = useTranslations('users.created');
  const [copy, setCopy] = useState<'idle' | 'ok' | 'failed'>('idle');
  async function onCopy() {
    try {
      await navigator.clipboard.writeText(value);
      setCopy('ok');
    } catch {
      setCopy('failed');
    }
  }
  return (
    <div className="grid gap-3">
      <p id="temporary-password-label" className="text-sm font-medium">{t('passwordLabel')}</p>
      <div className="flex flex-wrap items-center gap-2">
        <output aria-labelledby="temporary-password-label" data-testid="temporary-password"
          className="tabular select-all rounded-[var(--radius-control)] border border-border-subtle px-3 py-2 font-mono text-lg tracking-wide">
          {value}
        </output>
        <button type="button" className="btn btn-ghost" onClick={onCopy}>{t('copy')}</button>
      </div>
      <p role="status" aria-live="polite" className="min-h-[1.25rem] text-xs text-muted">
        {copy === 'ok' ? t('copied') : copy === 'failed' ? t('copyFailed') : ''}
      </p>
      <Notice tone="warn">{t('warning')}</Notice>
    </div>
  );
}
