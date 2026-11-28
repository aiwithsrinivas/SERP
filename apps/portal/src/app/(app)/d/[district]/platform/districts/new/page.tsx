import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { formatNumber } from '@serp/i18n';
import type { OnboardOption, RegistryModule } from '@serp/db/platform';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { OnboardForm } from '@/components/platform/platform-forms';
import { localName } from '@/lib/names';
import { onboardOptions, registryModules, requirePlatformTab } from '@/server/platform';
import { settingsList } from '@/server/settings';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('onboard.title') };
}

/**
 * Onboard a district (DATABASE_DESIGN §3.5): pick a district of the LGD list that is registered as planned and not
 * onboarded yet, set its Telugu name and language and its starting modules. It stays planned: nothing is public until the
 * Super Admin moves it to pilot or live. Super Admin only.
 */
// helpKey: core.platform
export default async function OnboardPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'districts');
  const t = await getTranslations('platform');
  return (
    <div className="grid max-w-4xl gap-5">
      <div>
        <p className="text-sm"><Link href={`/d/${district}/platform/districts`} className="link">{t('districts.back')}</Link></p>
        <h1 className="text-2xl font-semibold">{t('onboard.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('onboard.intro')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Onboard s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function Onboard({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let options: OnboardOption[];
  let modules: RegistryModule[];
  let defaults: string[] = [];
  try {
    [options, modules] = await Promise.all([onboardOptions(s.be), registryModules(s.be)]);
    const row = (await settingsList(s.be, district)).find((r) => r.key === 'platform.onboarding.default_modules');
    if (Array.isArray(row?.platform_value)) defaults = row.platform_value.filter((v): v is string => typeof v === 'string');
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (options.length === 0) return <EmptyState title={t('onboard.empty')}><p>{t('onboard.emptyHint')}</p></EmptyState>;
  const n = (v: number) => formatNumber(v, locale === 'te' ? 'te' : 'en');
  const moduleName = (m: RegistryModule) => localName(locale, m.name_en, m.name_te);
  const byKey = new Map(modules.map((m) => [m.key, m]));
  return (
    <OnboardForm ctx={district}
      districts={options.map((o) => ({
        code: o.code,
        label: `${localName(locale, o.name_en, o.name_te)} · LGD ${o.lgd_code} · ${t('onboard.counts', { mandals: n(o.mandals), villages: n(o.villages) })}`,
      }))}
      modules={modules.filter((m) => !m.is_core).map((m) => ({
        key: m.key, label: moduleName(m),
        dependsOn: m.depends_on.filter((d) => !byKey.get(d)?.is_core).map((d) => (byKey.get(d) ? moduleName(byKey.get(d)!) : d)).join(', '),
      }))}
      defaults={defaults} />
  );
}
