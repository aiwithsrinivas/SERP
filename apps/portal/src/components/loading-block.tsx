import { getTranslations } from 'next-intl/server';

/**
 * Loading state for data sections. Used as a Suspense fallback INSIDE pages, after the access checks, so an
 * access-denied response is decided before anything streams (HTTP 403, not 200).
 */
export async function LoadingBlock() {
  const t = await getTranslations('common');
  return (
    <div aria-busy="true" className="grid gap-3">
      <p role="status" className="text-sm text-muted">{t('loading')}</p>
      <div className="card h-24 animate-pulse" />
    </div>
  );
}
