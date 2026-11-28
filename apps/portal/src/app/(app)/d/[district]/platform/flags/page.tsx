import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { FlagRow } from '@serp/db/platform';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColFact } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { FlagForm, FlagResetForm } from '@/components/platform/platform-forms';
import { formatDay, localName } from '@/lib/names';
import { platformFlags, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('flags.title') };
}

/**
 * Feature flags (core.feature_flags; DATABASE_DESIGN §3.5): the global value and, for one district, its own value where
 * the flag allows it. Every change needs a reason and is audited. Super Admin only (platform.feature_flag.manage).
 */
// helpKey: core.platform
export default async function FlagsPage({ params, searchParams }: {
  params: Promise<{ district: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ district }, sp] = await Promise.all([params, searchParams]);
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'flags');
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  const wanted = typeof sp.d === 'string' ? sp.d : district;
  const target = s.ctx.districts.find((d) => d.code === wanted) ?? s.district;
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('flags.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('flags.intro')}</p>
      </div>
      <form method="get" className="pc-row-form" aria-label={t('modules.pickLabel')}>
        <label htmlFor="pc-flag-district" className="text-sm font-medium">{t('modules.district')}</label>
        <select id="pc-flag-district" name="d" className="input" defaultValue={target.code}>
          {s.ctx.districts.map((o) => <option key={o.code} value={o.code}>{localName(locale, o.name_en, o.name_te)}</option>)}
        </select>
        <button type="submit" className="btn btn-ghost">{t('modules.show')}</button>
      </form>
      <Suspense fallback={<LoadingBlock />}>
        <Flags s={s} ctx={district} target={target.code} targetName={localName(locale, target.name_en, target.name_te)} />
      </Suspense>
    </div>
  );
}

async function Flags({ s, ctx, target, targetName }: { s: DistrictSession; ctx: string; target: string; targetName: string }) {
  const [t, locale, mn] = await Promise.all([getTranslations('platform'), getLocale(), getTranslations('platform.moduleNames')]);
  let rows: FlagRow[];
  try {
    rows = await platformFlags(s.be, target);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const onOff = (v: boolean) => (v ? t('flags.on') : t('flags.off'));
  const items: CollectionItem[] = rows.map((r) => {
    const name = localName(locale, r.name_en, r.name_te);
    const description = localName(locale, r.description_en, r.description_te);
    const inactive = r.record_status !== 'active';
    return {
      id: r.key,
      group: r.module_key ?? 'other',
      search: [r.key, r.name_en, r.name_te ?? '', r.description_en ?? ''].join(' '),
      facets: { effective: r.effective ? 'on' : 'off' },
      sort: { name },
      card: (
        <ColCard testId="pc-flag-card" data={{ key: r.key, effective: r.effective ? 'on' : 'off' }} title={name} titleNote={r.key}
          tone={r.effective ? 'ok' : 'muted'}
          chips={<>
            <ColChip tone={r.effective ? 'ok' : 'muted'} testId="pc-flag-effective">{t('flags.effectiveIn', { district: targetName, value: onOff(r.effective) })}</ColChip>
            {inactive ? <ColChip tone="bad">{t('flags.inactive')}</ColChip> : null}
          </>}
          meta={<span className="text-sm">{description}</span>}
          footer={<div className="grid gap-3">
            <div className="grid gap-1">
              <p className="text-sm"><ColFact label={t('flags.global')}><b data-testid="pc-flag-global">{onOff(r.global_enabled)}</b></ColFact></p>
              {r.global_reason ? <p className="text-xs text-muted">{t('flags.why', { reason: r.global_reason })}
                {r.global_updated_at ? ` · ${formatDay(locale, r.global_updated_at)}` : ''}{r.global_updated_by ? ` · ${r.global_updated_by}` : ''}</p> : null}
              <FlagForm ctx={ctx} district={target} flagKey={r.key} scope="platform" enabled={r.global_enabled} rowVersion={r.global_row_version}
                label={`${name} (${t('flags.global')})`} />
            </div>
            {r.district_override ? (
              <div className="grid gap-1">
                <p className="text-sm"><ColFact label={t('flags.district', { district: targetName })}>
                  <b>{r.district_enabled === null ? t('flags.followsGlobal') : onOff(r.district_enabled)}</b></ColFact></p>
                {r.district_reason ? <p className="text-xs text-muted">{t('flags.why', { reason: r.district_reason })}</p> : null}
                <FlagForm ctx={ctx} district={target} flagKey={r.key} scope="district" enabled={r.effective} rowVersion={r.district_row_version}
                  label={`${name} (${targetName})`} />
                {r.district_enabled !== null && r.district_row_version !== null
                  ? <FlagResetForm ctx={ctx} district={target} flagKey={r.key} rowVersion={r.district_row_version} label={`${name} (${targetName})`} />
                  : null}
              </div>
            ) : <p className="text-xs text-muted">{t('flags.sameEverywhere')}</p>}
          </div>} />
      ),
    };
  });
  const groups = [...new Set(rows.map((r) => r.module_key ?? 'other'))].map((g) => {
    const first = rows.find((r) => (r.module_key ?? 'other') === g);
    if (locale === 'te' && !first?.module_name_te && mn.has(g)) return { id: g, title: mn(g) };
    return { id: g, title: first?.module_name_en ? localName(locale, first.module_name_en, first.module_name_te) : g };
  });
  return (
    <Collection id="platform-flags" testId="pc-flags" label={t('flags.title')} level={2} groups={groups} items={items} pageSize={12} open="all"
      facets={[{ id: 'effective', label: t('flags.effectiveLabel'), options: [{ value: 'on', label: t('flags.on') }, { value: 'off', label: t('flags.off') }] }]}
      sorts={[{ id: 'name', label: t('modules.sortName'), key: 'name', dir: 'asc' }]}
      empty={<EmptyState title={t('flags.empty')} />} />
  );
}
