import { getTranslations } from 'next-intl/server';
import type { Backend } from '@/server/backend';

/**
 * "Demo data" banner on every page of a district while the removable demo pack is loaded there (tools/demo-data;
 * setting demo.data.present, read through portal.demo_status). Server component; a failed read shows no banner (the
 * page itself still loads and handles its own states).
 */
export async function DemoDataBanner({ be, district }: { be: Backend; district: string }) {
  let on = false;
  try {
    on = (await be.rpc('demo_status', { p_district_code: district })) === true;
  } catch {
    on = false;
  }
  if (!on) return null;
  const t = await getTranslations('demo');
  return (
    <div role="note" aria-label={t('bannerLabel')} data-demo-banner
      className="mb-4 rounded-[var(--radius-control)] border px-3 py-2 text-sm font-medium text-fg"
      style={{ borderColor: 'color-mix(in srgb, var(--serp-warning) 60%, transparent)', background: 'color-mix(in srgb, var(--serp-warning) 16%, var(--serp-canvas))' }}>
      {t('banner')}
    </div>
  );
}
