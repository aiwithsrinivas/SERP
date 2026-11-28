import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { formatNumber } from '@serp/i18n';
import { DISTRICT_STATUSES } from '@serp/db/platform';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { districtStatusTone, maintenanceTone } from '@/lib/platform-view';
import { platformOverview, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('title') };
}

/** Platform Control overview: districts by status, modules, flags and maintenance, each linking to its screen. */
// helpKey: core.platform
export default async function PlatformOverviewPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'overview');
  const t = await getTranslations('platform');
  return (
    <div className="grid max-w-5xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Overview s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function Overview({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let o;
  try {
    o = await platformOverview(s.be);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const n = (v: number) => formatNumber(v, locale === 'te' ? 'te' : 'en');
  const root = `/d/${district}/platform`;
  const total = Object.values(o.districts).reduce((a, b) => a + b, 0);
  return (
    <div className="pc-cards">
      <section className="card grid gap-2 p-4" aria-labelledby="pc-ov-d" data-testid="pc-overview-districts">
        <h2 id="pc-ov-d" className="font-semibold"><Link href={`${root}/districts`} className="link">{t('tabs.districts')}</Link></h2>
        <p className="text-2xl font-semibold tabular">{n(total)}</p>
        <ul className="flex flex-wrap gap-2">
          {DISTRICT_STATUSES.filter((st) => (o.districts[st] ?? 0) > 0).map((st) => (
            <li key={st}><span className="pill" data-tone={districtStatusTone(st)}>{t(`districtStatus.${st}`)} · {n(o.districts[st] ?? 0)}</span></li>
          ))}
        </ul>
        <p className="text-xs text-muted">{t('overview.onboarded', { n: n(o.onboarded) })}</p>
        <Link href={`${root}/districts/new`} className="btn btn-ghost w-fit">{t('onboard.title')}</Link>
      </section>
      <section className="card grid gap-2 p-4" aria-labelledby="pc-ov-m">
        <h2 id="pc-ov-m" className="font-semibold"><Link href={`${root}/modules`} className="link">{t('tabs.modules')}</Link></h2>
        <p className="text-2xl font-semibold tabular">{n(o.modules)}</p>
        <p className="text-xs text-muted">{t('overview.modules')}</p>
      </section>
      <section className="card grid gap-2 p-4" aria-labelledby="pc-ov-f">
        <h2 id="pc-ov-f" className="font-semibold"><Link href={`${root}/flags`} className="link">{t('tabs.flags')}</Link></h2>
        <p className="text-2xl font-semibold tabular">{n(o.flags_on)} / {n(o.flags)}</p>
        <p className="text-xs text-muted">{t('overview.flagsOn')}</p>
      </section>
      <section className="card grid gap-2 p-4" aria-labelledby="pc-ov-x">
        <h2 id="pc-ov-x" className="font-semibold"><Link href={`${root}/maintenance`} className="link">{t('tabs.maintenance')}</Link></h2>
        <p><span className="pill" data-tone={maintenanceTone(o.maintenance)}>{t(`maintenance.modes.${o.maintenance}`)}</span></p>
        <p className="text-xs text-muted">{t('overview.maintenanceDistricts', { n: n(o.maintenance_districts) })}</p>
      </section>
    </div>
  );
}
