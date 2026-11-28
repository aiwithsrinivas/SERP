import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { MaintenanceRow } from '@serp/db/platform';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { MaintenanceClearForm, MaintenanceForm } from '@/components/platform/platform-forms';
import { formatDay, localName } from '@/lib/names';
import { maintenanceTone } from '@/lib/platform-view';
import { platformMaintenance, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('maintenance.title') };
}

/**
 * Maintenance mode (settings platform.maintenance.*; DATABASE_DESIGN §3.5; ADR-26): for the whole platform or one
 * district: off, a banner on every portal page, or read-only (the banner, and nobody but the Super Admin can save). The
 * stronger of the platform and district values applies. Super Admin only (platform.maintenance.manage).
 */
// helpKey: core.platform
export default async function MaintenancePage({ params, searchParams }: {
  params: Promise<{ district: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ district }, sp] = await Promise.all([params, searchParams]);
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'maintenance');
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  const wanted = typeof sp.d === 'string' ? sp.d : district;
  const target = s.ctx.districts.find((d) => d.code === wanted) ?? s.district;
  return (
    <div className="grid max-w-5xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('maintenance.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('maintenance.intro')}</p>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('maintenance.enforcement')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Maintenance s={s} ctx={district} target={target.code} targetName={localName(locale, target.name_en, target.name_te)}
          districts={s.ctx.districts.map((d) => ({ code: d.code, name: localName(locale, d.name_en, d.name_te) }))} />
      </Suspense>
    </div>
  );
}

async function Maintenance({ s, ctx, target, targetName, districts }: {
  s: DistrictSession; ctx: string; target: string; targetName: string; districts: { code: string; name: string }[];
}) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let rows: MaintenanceRow[];
  try {
    rows = await platformMaintenance(s.be);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const platform = rows.find((r) => r.scope === 'platform');
  const own = rows.filter((r) => r.scope === 'district');
  const mine = own.find((r) => r.district_code === target);
  return (
    <>
      <MaintenanceForm ctx={ctx} district={ctx} scope="platform" mode={platform?.mode ?? 'off'} messageEn={platform?.message_en ?? ''}
        messageTe={platform?.message_te ?? ''} title={t('maintenance.platformTitle')} testId="pc-maintenance-platform" />

      <section className="card grid gap-3 p-4" aria-labelledby="pc-mnt-list" data-testid="pc-maintenance-districts">
        <h2 id="pc-mnt-list" className="font-semibold">{t('maintenance.districtsTitle')}</h2>
        {own.length === 0 ? <p className="text-sm text-muted">{t('maintenance.noDistricts')}</p> : (
          <ul className="grid gap-2">
            {own.map((r) => {
              const name = localName(locale, r.district_name_en, r.district_name_te);
              return (
                <li key={r.district_code} className="pc-row-form" data-testid="pc-maintenance-row" data-district={r.district_code ?? ''}>
                  <span className="font-medium">{name}</span>
                  <span className="pill" data-tone={maintenanceTone(r.mode)}>{t(`maintenance.modes.${r.mode}`)}</span>
                  {r.updated_at ? <span className="text-xs text-muted">{formatDay(locale, r.updated_at)}{r.updated_by ? ` · ${r.updated_by}` : ''}</span> : null}
                  {r.district_code ? <MaintenanceClearForm ctx={ctx} district={r.district_code} label={name} /> : null}
                </li>
              );
            })}
          </ul>
        )}
      </section>

      <form method="get" className="pc-row-form" aria-label={t('modules.pickLabel')}>
        <label htmlFor="pc-mnt-district" className="text-sm font-medium">{t('modules.district')}</label>
        <select id="pc-mnt-district" name="d" className="input" defaultValue={target}>
          {districts.map((o) => <option key={o.code} value={o.code}>{o.name}</option>)}
        </select>
        <button type="submit" className="btn btn-ghost">{t('modules.show')}</button>
      </form>
      <MaintenanceForm ctx={ctx} district={target} scope="district" mode={mine?.mode ?? 'off'} messageEn={mine?.message_en ?? ''}
        messageTe={mine?.message_te ?? ''} title={t('maintenance.districtTitle', { district: targetName })} testId="pc-maintenance-district" />
    </>
  );
}
