import { getLocale, getTranslations } from 'next-intl/server';
import type { Backend } from '@/server/backend';
import { maintenanceStatus } from '@/server/platform';

/**
 * Maintenance banner on every page of a district while Platform Control maintenance is on (settings
 * platform.maintenance.*, the stronger of the platform and district values; portal.maintenance_status). Read-only
 * maintenance also says that changes cannot be saved (the Super Admin is exempt). Server component; a failed read shows no
 * banner (the page itself still loads and handles its own states).
 */
export async function MaintenanceBanner({ be, district }: { be: Backend; district: string }) {
  const m = await maintenanceStatus(be, district);
  if (!m || m.mode === 'off') return null;
  const [t, locale] = await Promise.all([getTranslations('platform.banner'), getLocale()]);
  const custom = locale === 'te' ? (m.message_te ?? m.message_en) : m.message_en;
  const colour = m.mode === 'read_only' ? 'var(--serp-danger)' : 'var(--serp-warning)';
  return (
    <div role="note" aria-label={t('label')} data-maintenance-banner={m.mode}
      className="mb-4 grid gap-1 rounded-[var(--radius-control)] border px-3 py-2 text-sm text-fg"
      style={{ borderColor: `color-mix(in srgb, ${colour} 60%, transparent)`, background: `color-mix(in srgb, ${colour} 14%, var(--serp-canvas))` }}>
      <p className="font-medium">{custom ?? t(m.mode === 'read_only' ? 'readOnly' : 'notice')}</p>
      {m.mode === 'read_only' ? <p className="text-xs">{m.read_only_for_me ? t('readOnlyYou') : t('readOnlyExempt')}</p> : null}
    </div>
  );
}
