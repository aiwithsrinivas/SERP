import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { formatNumber } from '@serp/i18n';
import { MODULE_KINDS, MODULE_STATUSES, type DistrictModule, type RegistryModule } from '@serp/db/platform';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColDistribution, ColFact, ColStats } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { ModuleForm } from '@/components/platform/platform-forms';
import { localName } from '@/lib/names';
import { moduleMoves, moduleStatusTone } from '@/lib/platform-view';
import { canManageRegistry, districtModules, registryModules, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('modules.title') };
}

/**
 * Modules (PLATFORM_CONTROL_INTEGRATIONS_AI §1.2; DATABASE_DESIGN §3.5): the lifecycle of every module in one district
 * (enabled → disabled: hidden, data kept → archived: read-only) with what each needs and what needs it, and, for the
 * Super Admin, the global registry from the manifests (read-only metadata). Changes need core.module.enable and the
 * delegated module.enable (State Admin by default); the database checks dependencies and keeps core modules on.
 */
// helpKey: core.platform
export default async function ModulesPage({ params, searchParams }: {
  params: Promise<{ district: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ district }, sp] = await Promise.all([params, searchParams]);
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'modules');
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  const wanted = typeof sp.d === 'string' ? sp.d : district;
  const target = s.ctx.districts.find((d) => d.code === wanted) ?? s.district;
  const options = s.ctx.districts.map((d) => ({ code: d.code, name: localName(locale, d.name_en, d.name_te) }));
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('modules.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('modules.intro')}</p>
      </div>
      {options.length > 1 ? (
        <form method="get" className="pc-row-form" aria-label={t('modules.pickLabel')}>
          <label htmlFor="pc-mod-district" className="text-sm font-medium">{t('modules.district')}</label>
          <select id="pc-mod-district" name="d" className="input" defaultValue={target.code}>
            {options.map((o) => <option key={o.code} value={o.code}>{o.name}</option>)}
          </select>
          <button type="submit" className="btn btn-ghost">{t('modules.show')}</button>
        </form>
      ) : null}
      <Suspense fallback={<LoadingBlock />}>
        <DistrictModules s={s} ctx={district} target={target.code} targetName={localName(locale, target.name_en, target.name_te)} />
      </Suspense>
      {canManageRegistry(s.permissions) ? (
        <Suspense fallback={<LoadingBlock />}>
          <Registry s={s} />
        </Suspense>
      ) : null}
    </div>
  );
}

async function DistrictModules({ s, ctx, target, targetName }: { s: DistrictSession; ctx: string; target: string; targetName: string }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let rows: DistrictModule[];
  try {
    rows = await districtModules(s.be, target);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const n = (v: number) => formatNumber(v, locale === 'te' ? 'te' : 'en');
  const mn = await getTranslations('platform.moduleNames');
  const nameOf = new Map(rows.map((r) => [r.module_key, locale === 'te' && !r.name_te && mn.has(r.module_key) ? mn(r.module_key) : localName(locale, r.name_en, r.name_te)]));
  const names = (keys: string[]) => keys.map((k) => nameOf.get(k) ?? k).join(', ');
  const canManage = rows.some((r) => r.can_manage);
  const items: CollectionItem[] = rows.map((r) => {
    const name = nameOf.get(r.module_key) ?? r.module_key;
    return {
      id: r.module_key,
      group: r.is_core ? 'core' : r.kind,
      search: [r.module_key, r.name_en, r.name_te ?? ''].join(' '),
      facets: { status: r.status },
      sort: { name },
      card: (
        <ColCard testId="pc-module-card" data={{ module: r.module_key, status: r.status }} title={name} titleNote={r.module_key}
          tone={moduleStatusTone(r.status)}
          chips={<>
            <ColChip tone={moduleStatusTone(r.status)} testId="pc-module-status">{t(`moduleStatus.${r.status}`)}</ColChip>
            {r.is_core ? <ColChip tone="info">{t('modules.core')}</ColChip> : null}
          </>}
          meta={<>
            {r.depends_on.length > 0 ? <ColFact label={t('modules.needs')}>{names(r.depends_on)}</ColFact> : null}
            {r.required_by.length > 0 ? <ColFact label={t('modules.neededBy')}>{names(r.required_by)}</ColFact> : null}
          </>}
          footer={r.missing.length > 0
            ? <span className="text-xs">{t('modules.missing', { modules: names(r.missing) })}</span>
            : r.updated_by_name ? <span className="text-xs text-muted">{t('modules.changedBy', { name: r.updated_by_name })}</span> : null}
          actions={r.can_manage
            ? <ModuleForm ctx={ctx} district={target} module={r.module_key} label={name} rowVersion={r.has_row ? r.row_version : null}
                moves={moduleMoves(r.status, r.is_core)} />
            : null} />
      ),
    };
  });
  const groupIds = ['core', ...MODULE_KINDS].filter((g) => items.some((i) => i.group === g));
  const groups = groupIds.map((g) => {
    const inGroup = rows.filter((r) => (r.is_core ? 'core' : r.kind) === g);
    return {
      id: g,
      title: t(`modules.kind.${g}`),
      subtitle: t('modules.groupSub', { n: n(inGroup.length) }),
      summary: <ColDistribution label={t('modules.byStatus', { group: t(`modules.kind.${g}`) })}
        parts={MODULE_STATUSES.map((st) => ({ label: t(`moduleStatus.${st}`), n: inGroup.filter((r) => r.status === st).length, tone: moduleStatusTone(st) }))} />,
    };
  });
  return (
    <section className="grid gap-3" aria-labelledby="pc-mod-dist" data-testid="pc-district-modules" data-district={target}>
      <h2 id="pc-mod-dist" className="text-lg font-semibold">{t('modules.inDistrict', { district: targetName })}</h2>
      {canManage ? null : <p className="text-sm"><span className="pill" data-testid="pc-modules-read-only">{t('modules.readOnly')}</span></p>}
      <Collection id="platform-modules" testId="pc-modules" label={t('modules.inDistrict', { district: targetName })} level={3}
        groups={groups} items={items} pageSize={12} open="all"
        facets={[{ id: 'status', label: t('modules.statusLabel'), options: MODULE_STATUSES.map((v) => ({ value: v, label: t(`moduleStatus.${v}`) })) }]}
        sorts={[{ id: 'name', label: t('modules.sortName'), key: 'name', dir: 'asc' }]}
        stats={<ColStats items={MODULE_STATUSES.map((st) => ({ label: t(`moduleStatus.${st}`), value: n(rows.filter((r) => r.status === st).length) }))} />}
        empty={<EmptyState title={t('modules.empty')} />} />
    </section>
  );
}

async function Registry({ s }: { s: DistrictSession }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let rows: RegistryModule[];
  try {
    rows = await registryModules(s.be);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const n = (v: number) => formatNumber(v, locale === 'te' ? 'te' : 'en');
  return (
    <section className="card" aria-labelledby="pc-mod-reg" data-testid="pc-registry">
      <h2 id="pc-mod-reg" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('modules.registry')}</h2>
      <p className="px-4 pt-3 text-xs text-muted">{t('modules.registryHelp')}</p>
      <div className="table-wrap" tabIndex={0} role="region" aria-label={t('modules.registry')}>
        <table className="data-table">
          <thead>
            <tr>
              <th scope="col">{t('modules.name')}</th><th scope="col">{t('modules.kindLabel')}</th><th scope="col">{t('modules.version')}</th>
              <th scope="col">{t('modules.needs')}</th><th scope="col">{t('modules.neededBy')}</th><th scope="col">{t('modules.districtsCol')}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((m) => (
              <tr key={m.key} data-module={m.key}>
                <th scope="row" className="font-medium">{localName(locale, m.name_en, m.name_te)}<code className="block text-xs text-muted">{m.key}</code></th>
                <td>{m.is_core ? t('modules.core') : t(`modules.kind.${m.kind}`)}</td>
                <td><code>{m.version}</code></td>
                <td>{m.depends_on.join(', ') || '—'}</td>
                <td>{m.required_by.join(', ') || '—'}</td>
                <td className="tabular">{t('modules.districtsCount', { on: n(m.districts_enabled), off: n(m.districts_disabled), archived: n(m.districts_archived) })}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}
