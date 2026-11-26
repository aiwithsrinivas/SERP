'use client';

import { useTranslations } from 'next-intl';

// No stack traces or SQL errors reach the visitor; only a correlation reference (GOVERNMENT_COMPLIANCE §3).
export default function ErrorPage({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  const t = useTranslations('site.error');
  return (
    <div className="pd pd-plain">
      <main id="pd-main" className="wrap plain-main" role="alert">
        <h1>{t('title')}</h1>
        <p>{t('body')}</p>
        {error.digest ? <p className="plain-ref">{t('reference')}: {error.digest}</p> : null}
        <button type="button" onClick={reset} className="pd-btn btn-forest">{t('retry')}</button>
      </main>
    </div>
  );
}
