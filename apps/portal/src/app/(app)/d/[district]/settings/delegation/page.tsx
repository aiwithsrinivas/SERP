import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { effectiveDelegation, type DelegationOption, type DelegationRow } from '@serp/db/settings';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { DelegationAddForm, DelegationRowForms } from '@/components/settings/delegation-forms';
import { formatDay, localName } from '@/lib/names';
import type { DistrictSession } from '@/server/session';
import { delegationOptions, delegationOverview, requireSettings } from '@/server/settings';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('settings'))('delegation.title') };
}

/**
 * Delegation (DATABASE_DESIGN §7.2; ADR-11): which manageable powers each role holds in this district, from
 * core.delegation_policies (the district exception wins over the all-district row). Read for core.delegation.read; the
 * Super Admin (platform.delegation.manage, answered by the database per row) changes, adds and removes rows.
 */
// helpKey: core.delegation
export default async function DelegationPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSettings(district, 'core.delegation');
  const t = await getTranslations('settings.delegation');
  return (
    <div className="grid max-w-6xl gap-5" data-help-key="core.delegation">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('intro')}</p>
        <p className="mt-1 text-sm text-muted">{t('superAdminNote')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Delegation s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function Delegation({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('settings.delegation'), getLocale()]);
  let rows: DelegationRow[];
  let options: DelegationOption[] = [];
  try {
    rows = await delegationOverview(s.be, district);
    if (rows.some((r) => r.can_manage)) options = await delegationOptions(s.be);
  } catch {
    return <Notice tone="error">{(await getTranslations('settings'))('errors.unavailable')}</Notice>;
  }
  const canManage = rows.some((r) => r.can_manage);
  const capName = (r: Pick<DelegationRow, 'capability' | 'capability_name_en' | 'capability_name_te' | 'capability_kind'>) => {
    const name = r.capability_name_en ? localName(locale, r.capability_name_en, r.capability_name_te) : r.capability;
    return r.capability_kind === 'setting' ? t('settingCapability', { name }) : name;
  };

  // Matrix: capabilities × roles (roles that appear in rows, highest level first).
  const roles = [...new Map(rows.map((r) => [r.role_key, r])).values()].sort((a, b) => b.role_level - a.role_level || a.role_key.localeCompare(b.role_key));
  const capabilities = [...new Map(rows.map((r) => [r.capability, r])).values()];
  const effective = effectiveDelegation(rows);
  const tone = (e: string) => (e === 'allow' ? 'ok' : e === 'request' ? 'warn' : 'bad');

  return (
    <>
      {canManage ? null : <p className="text-sm"><span className="pill" data-testid="delegation-read-only">{t('readOnly')}</span></p>}
      {canManage ? (
        <DelegationAddForm district={district}
          capabilities={options.filter((o) => o.kind === 'capability').map((o) => ({
            value: o.code, label: o.code.startsWith('settings.write:') ? t('settingCapability', { name: localName(locale, o.name_en, o.name_te) }) : localName(locale, o.name_en, o.name_te),
          }))}
          roles={options.filter((o) => o.kind === 'role' && o.id).map((o) => ({ value: o.id!, label: localName(locale, o.name_en, o.name_te) }))} />
      ) : null}

      {rows.length === 0 ? <EmptyState title={t('empty')} /> : (
        <>
          <section className="card" aria-labelledby="set-deleg-matrix">
            <h2 id="set-deleg-matrix" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('matrixTitle')}</h2>
            <p className="px-4 pt-3 text-xs text-muted">{t('matrixHelp')}</p>
            <div className="table-wrap">
              <table className="data-table" data-testid="delegation-matrix">
                <thead>
                  <tr>
                    <th scope="col">{t('capability')}</th>
                    {roles.map((r) => <th key={r.role_key} scope="col">{localName(locale, r.role_name_en, r.role_name_te)}</th>)}
                  </tr>
                </thead>
                <tbody>
                  {capabilities.map((c) => (
                    <tr key={c.capability} data-capability={c.capability}>
                      <th scope="row" className="font-medium">{capName(c)}<code className="block text-xs text-muted">{c.capability}</code></th>
                      {roles.map((r) => {
                        const e = effective.get(c.capability)?.get(r.role_key);
                        return (
                          <td key={r.role_key}>
                            {e ? (
                              <span className="pill" data-tone={tone(e.effect)}>
                                {t(`effect.${e.effect}`)}{e.exception ? ` · ${t('exceptionShort')}` : ''}
                              </span>
                            ) : <span className="text-muted">{t('notDelegated')}</span>}
                          </td>
                        );
                      })}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>

          <section className="card" aria-labelledby="set-deleg-rows">
            <h2 id="set-deleg-rows" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('rowsTitle')}</h2>
            <ul className="grid">
              {rows.map((r) => {
                const label = `${capName(r)} · ${localName(locale, r.role_name_en, r.role_name_te)}`;
                const limits = Object.entries(r.limits);
                return (
                  <li key={r.id} className="grid gap-2 border-b border-border-subtle px-4 py-3 last:border-b-0" data-testid="delegation-row"
                    data-capability={r.capability} data-role={r.role_key} data-scope={r.scope}>
                    <div className="flex flex-wrap items-center gap-2 text-sm">
                      <span className="font-medium">{label}</span>
                      <span className="pill" data-tone={tone(r.effect)}>{t(`effect.${r.effect}`)}</span>
                      <span className="pill">{t(`scope.${r.scope}`)}</span>
                      {r.overridden ? <span className="pill" data-tone="info">{t('overridden')}</span> : null}
                      {r.in_force ? null : <span className="pill" data-tone="warn">{t('notInForce')}</span>}
                    </div>
                    {limits.length > 0 ? (
                      <p className="text-xs text-muted">{t('limits')}: {limits.map(([k, v]) => `${k} = ${typeof v === 'string' ? v : JSON.stringify(v)}`).join(' · ')}</p>
                    ) : null}
                    {r.valid_from || r.valid_to ? (
                      <p className="text-xs text-muted">{t('validity', { from: r.valid_from ? formatDay(locale, r.valid_from) : '—', to: r.valid_to ? formatDay(locale, r.valid_to) : '—' })}</p>
                    ) : null}
                    {r.reason ? <p className="text-xs text-muted">{t('reason')}: {r.reason}</p> : null}
                    {r.can_manage ? <DelegationRowForms district={district} id={r.id} rowVersion={r.row_version} effect={r.effect} label={label} /> : null}
                  </li>
                );
              })}
            </ul>
          </section>
        </>
      )}
    </>
  );
}
