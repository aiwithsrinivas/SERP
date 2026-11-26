'use client';

import { useTranslations } from 'next-intl';

// No stack traces or SQL errors reach the user; only a correlation reference (GOVERNMENT_COMPLIANCE §3).
export default function DistrictError({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  const t = useTranslations('common');
  return (
    <div role="alert" className="card grid gap-3 p-6">
      <h1 className="text-xl font-semibold">{t('errorTitle')}</h1>
      <p className="text-sm text-muted">{t('errorBody')}</p>
      {error.digest ? <p className="tabular text-xs text-muted">{t('errorReference')}: {error.digest}</p> : null}
      <button type="button" onClick={reset} className="btn btn-primary w-fit">{t('retry')}</button>
    </div>
  );
}
