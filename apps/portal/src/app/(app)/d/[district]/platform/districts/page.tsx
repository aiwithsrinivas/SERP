import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { formatNumber } from '@serp/i18n';
import { DISTRICT_STATUSES, type PlatformDistrictRow } from '@serp/db/platform';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip, ColDistribution, ColFact, ColStats } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { localName } from '@/lib/names';
import { districtStatusTone, maintenanceTone, publiclyVisible } from '@/lib/platform-view';
import { platformDistricts, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('districts.title') };
}

/**
 * Platform Control → Districts: every registered district (from LGD) with its status, domains, module counts and
 * maintenance, grouped by status (collection cards). Super Admin only (platform.district.manage).
 */
// helpKey: core.platform
export default async function PlatformDistrictsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'districts');
  const t = await getTranslations('platform');
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('districts.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('districts.intro')}</p>
        </div>
        <Link href={`/d/${district}/platform/districts/new`} className="btn btn-primary"><Icon name="plus" />{t('onboard.title')}</Link>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Districts s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function Districts({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let rows: PlatformDistrictRow[];
  try {
    rows = await platformDistricts(s.be);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const n = (v: number) => formatNumber(v, locale === 'te' ? 'te' : 'en');
  const root = `/d/${district}/platform/districts`;
  const items: CollectionItem[] = rows.map((r) => {
    const name = localName(locale, r.name_en, r.name_te);
    return {
      id: r.id,
      group: r.status,
      search: [r.name_en, r.name_te ?? '', r.code, r.lgd_code, r.primary_hostname ?? ''].join(' '),
      facets: { onboarded: r.onboarded ? 'yes' : 'no', maintenance: r.maintenance },
      sort: { name, modules: r.modules_enabled },
      card: (
        <ColCard testId="pc-district-card" data={{ code: r.code, status: r.status }} title={name} href={`${root}/${r.code}`}
          titleNote={locale === 'te' && r.name_te ? r.name_en : null} tone={districtStatusTone(r.status)}
          chips={<>
            <ColChip tone={districtStatusTone(r.status)}>{t(`districtStatus.${r.status}`)}</ColChip>
            {r.onboarded ? <ColChip tone="info">{t('districts.onboarded')}</ColChip> : null}
            {r.maintenance !== 'off' ? <ColChip tone={maintenanceTone(r.maintenance)}>{t(`maintenance.modes.${r.maintenance}`)}</ColChip> : null}
          </>}
          meta={<><ColFact label={t('districts.lgd')}>{r.lgd_code}</ColFact> · <ColFact label={t('districts.code')}>{r.code}</ColFact></>}
          value={n(r.modules_enabled)} valueNote={t('districts.modulesOn', { off: n(r.modules_off) })}
          footer={<span>{t('districts.domains', { active: n(r.domains_active), total: n(r.domains_total) })}
            {r.primary_hostname ? <> · <code>{r.primary_hostname}</code></> : null}
            {' · '}{publiclyVisible(r.status) ? t('districts.publicYes') : t('districts.publicNo')}</span>}
          actions={<ColAction href={`${root}/${r.code}`} label={t('districts.openLabel', { name })}>{t('districts.open')}</ColAction>} />
      ),
      cells: [
        { text: name, href: `${root}/${r.code}`, sub: r.code },
        r.lgd_code,
        { text: t(`districtStatus.${r.status}`), tone: districtStatusTone(r.status) === 'muted' ? 'muted' : districtStatusTone(r.status) },
        r.onboarded ? t('districts.onboarded') : '—',
        { text: n(r.modules_enabled), num: true },
        { text: `${n(r.domains_active)} / ${n(r.domains_total)}`, num: true },
      ],
    };
  });
  const groups = DISTRICT_STATUSES.filter((st) => rows.some((r) => r.status === st)).map((st) => {
    const inGroup = rows.filter((r) => r.status === st);
    return {
      id: st,
      title: t(`districtStatus.${st}`),
      subtitle: t('districts.groupSub', { n: n(inGroup.length), onboarded: n(inGroup.filter((r) => r.onboarded).length) }),
      summary: (
        <ColDistribution label={t('districts.byOnboarding', { group: t(`districtStatus.${st}`) })} parts={[
          { label: t('districts.onboarded'), n: inGroup.filter((r) => r.onboarded).length, tone: 'info' },
          { label: t('districts.notOnboarded'), n: inGroup.filter((r) => !r.onboarded).length, tone: 'muted' },
        ]} />
      ),
    };
  });
  return (
    <Collection id="platform-districts" testId="pc-districts" label={t('districts.title')} level={2} groups={groups} items={items}
      pageSize={9} open={['pilot', 'live', 'onboarding', 'suspended']}
      columns={[
        { label: t('districts.name') }, { label: t('districts.lgd') }, { label: t('districts.status') }, { label: t('districts.onboarded') },
        { label: t('districts.modulesCol') }, { label: t('districts.domainsCol') },
      ]}
      sorts={[
        { id: 'name', label: t('districts.sortName'), key: 'name', dir: 'asc' },
        { id: 'modules', label: t('districts.sortModules'), key: 'modules', dir: 'desc' },
      ]}
      facets={[
        { id: 'onboarded', label: t('districts.onboarded'), options: [{ value: 'yes', label: t('districts.onboarded') }, { value: 'no', label: t('districts.notOnboarded') }] },
        { id: 'maintenance', label: t('tabs.maintenance'), options: (['off', 'banner', 'read_only'] as const).map((m) => ({ value: m, label: t(`maintenance.modes.${m}`) })) },
      ]}
      stats={<ColStats items={[
        { label: t('districts.total'), value: n(rows.length) },
        { label: t('districts.publicCount'), value: n(rows.filter((r) => publiclyVisible(r.status)).length) },
        { label: t('districts.onboarded'), value: n(rows.filter((r) => r.onboarded).length) },
      ]} />}
      empty={<EmptyState title={t('districts.empty')} />} />
  );
}
