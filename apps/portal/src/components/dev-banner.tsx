import { getTranslations } from 'next-intl/server';
import { authMode } from '@/server/config';

/** Visible on every page while the local stand-in is in use (ADR-22). */
export async function DevBanner() {
  if (authMode() !== 'local') return null;
  const t = await getTranslations('common');
  return (
    <div role="note" data-dev-banner className="sticky top-0 z-40 flex h-7 items-center justify-center overflow-hidden whitespace-nowrap border-b border-border-subtle px-4 text-xs"
      style={{ background: 'color-mix(in srgb, var(--serp-warning) 16%, var(--serp-canvas))' }}>
      <span className="truncate" title={t('devModeBanner')}>{t('devModeBanner')}</span>
    </div>
  );
}
