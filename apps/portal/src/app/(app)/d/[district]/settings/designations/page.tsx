import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { DESIGNATION_OFFICES, type DesignationRow, type RoleOption } from '@serp/db/settings';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { DesignationConfirm } from '@/components/settings/designation-confirm';
import { formatDay, localName } from '@/lib/names';
import type { DistrictSession } from '@/server/session';
import { designationRoleOptions, designationsList, requireSettings } from '@/server/settings';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('settings'))('designations.title') };
}

/**
 * Designations of the DRDA-Velugu offices (config.designations, DATABASE_DESIGN §7.3) with the role template suggested
 * for each, its status and who confirmed it (OPEN_DECISIONS #209). The Super Admin, or a State Admin once delegated
 * designation.confirm, confirms or changes a suggestion; everyone else reads. A designation never gives access.
 */
// helpKey: core.settings
export default async function DesignationsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSettings(district);
  const t = await getTranslations('settings.designations');
  return (
    <div className="grid max-w-5xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('intro')}</p>
        <p className="mt-1 text-sm text-muted">{t('accessNote')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Designations s={s} district={district} />
      </Suspense>
    </div>
  );
}

async function Designations({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('settings.designations'), getLocale()]);
  let rows: DesignationRow[];
  let roles: RoleOption[] = [];
  try {
    rows = await designationsList(s.be);
    if (rows.some((r) => r.can_confirm)) roles = await designationRoleOptions(s.be);
  } catch {
    return <Notice tone="error">{(await getTranslations('settings'))('errors.unavailable')}</Notice>;
  }
  if (rows.length === 0) return <EmptyState title={t('empty')} />;
  const canConfirm = rows.some((r) => r.can_confirm);
  const options = roles.map((r) => ({ value: r.key, label: localName(locale, r.name_en, r.name_te) }));
  const confirmed = rows.filter((r) => r.suggestion_status === 'confirmed').length;
  return (
    <>
      <p className="text-sm" data-testid="designation-summary">{t('summary', { count: rows.length, confirmed })}</p>
      {canConfirm ? null : <p className="text-sm"><span className="pill">{t('readOnly')}</span></p>}
      {DESIGNATION_OFFICES.map((office) => {
        const list = rows.filter((r) => r.office === office);
        if (list.length === 0) return null;
        return (
          <section key={office} className="card" aria-labelledby={`set-office-${office}`}>
            <h2 id={`set-office-${office}`} className="border-b border-border-subtle px-4 py-3 font-semibold">{t(`office.${office}`)}</h2>
            <div className="table-wrap">
              <table className="data-table" data-testid="designation-table">
                <thead>
                  <tr>
                    <th scope="col">{t('designation')}</th>
                    <th scope="col">{t('level')}</th>
                    <th scope="col">{t('suggested')}</th>
                    <th scope="col">{t('status')}</th>
                  </tr>
                </thead>
                <tbody>
                  {list.map((r) => {
                    const name = localName(locale, r.name_en, r.name_te);
                    return (
                      <tr key={r.code} data-testid="designation-row" data-code={r.code}>
                        <td>
                          <span className="font-medium">{name}</span>
                          {r.short_en ? <span className="block text-xs text-muted">{r.short_en}</span> : null}
                        </td>
                        <td>{t(`workLevel.${r.work_level}`)}</td>
                        <td>
                          {canConfirm ? (
                            <DesignationConfirm district={district} code={r.code} name={name} roleKey={r.suggested_role_key}
                              rowVersion={r.row_version} options={options} />
                          ) : r.role_name_en ? localName(locale, r.role_name_en, r.role_name_te) : t('noRole')}
                        </td>
                        <td data-testid="designation-status">
                          <span className="pill" data-tone={r.suggestion_status === 'confirmed' ? 'ok' : 'warn'}>{t(`statusLabel.${r.suggestion_status}`)}</span>
                          {r.suggestion_status === 'confirmed' && r.confirmed_at ? (
                            <span className="block text-xs text-muted">
                              {r.confirmed_by ? t('confirmedBy', { date: formatDay(locale, r.confirmed_at), name: r.confirmed_by })
                                : t('confirmedOn', { date: formatDay(locale, r.confirmed_at) })}
                            </span>
                          ) : null}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          </section>
        );
      })}
    </>
  );
}
