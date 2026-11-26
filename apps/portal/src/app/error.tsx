'use client';

import { useTranslations } from 'next-intl';

// No stack traces or SQL errors reach the user; only a correlation reference (GOVERNMENT_COMPLIANCE §3).
export default function ErrorPage({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  const t = useTranslations('common');
  return (
    <main id="main" className="mx-auto flex min-h-screen max-w-xl flex-col justify-center gap-3 px-4" role="alert">
      <h1 className="text-xl font-semibold text-fg">{t('errorTitle')}</h1>
      <p className="text-sm text-muted">{t('errorBody')}</p>
      {error.digest ? <p className="tabular text-xs text-muted">{t('errorReference')}: {error.digest}</p> : null}
      <button type="button" onClick={reset} className="w-fit rounded-[var(--radius-control)] bg-primary-solid px-4 py-2 text-sm font-medium text-black">
        {t('retry')}
      </button>
    </main>
  );
}
