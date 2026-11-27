import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import type { SettingRow, SettingScope, SettingValue } from '@serp/db/settings';
import { formatDay, localName } from '@/lib/names';
import { settingInputText } from '@/lib/settings-forms';
import { choiceValues, districtWho, keySegment, rawText } from '@/lib/settings-view';
import { SettingEditor } from './setting-editor';

/**
 * One setting on the Settings screen: label, help, the value in force and where it comes from (this district's own value
 * or the platform default), who may change it (from the database: authz.can_write_setting and the roles holding
 * settings.write:<key> here) and, when allowed, the typed editor with "Reset to default".
 */
export async function SettingCard({ district, row, scope }: { district: string; row: SettingRow; scope: SettingScope }) {
  const [t, locale] = await Promise.all([getTranslations('settings'), getLocale()]);
  const seg = keySegment(row.key);
  const label = localName(locale, row.label_en, row.label_te);
  const help = localName(locale, row.help_en, row.help_te);
  const unit = row.unit_en ? localName(locale, row.unit_en, row.unit_te) : null;

  const choiceLabel = (v: string) => {
    if (row.value_type === 'boolean') return v === 'true' ? t('on') : t('off');
    return t.has(`values.${seg}.${v}`) ? t(`values.${seg}.${v}`) : v;
  };
  const show = (value: SettingValue) => {
    if (value === null) return t('notSet');
    if (typeof value === 'boolean') return value ? t('on') : t('off');
    if (typeof value === 'number') return `${value.toLocaleString(locale === 'te' ? 'te-IN' : 'en-IN')}${unit ? ` ${unit}` : ''}`;
    if (typeof value === 'string') return choiceValues(row).includes(value) ? choiceLabel(value) : value;
    return rawText(value);
  };
  const changed = (at: string | null, by: string | null) =>
    at ? (by ? t('lastChanged', { date: formatDay(locale, at), name: by }) : t('lastChangedNoName', { date: formatDay(locale, at) })) : null;

  const range = row.min_value !== null && row.max_value !== null ? t('editor.range', { min: row.min_value, max: row.max_value })
    : row.min_value !== null ? t('editor.min', { min: row.min_value }) : row.max_value !== null ? t('editor.max', { max: row.max_value }) : null;
  const hint = [range, row.nullable ? t('editor.useNull') : null].filter(Boolean).join(' ') || null;
  const options = choiceValues(row).map((v) => ({ value: v, label: choiceLabel(v) }));

  const isPlatform = scope === 'platform';
  const overridden = !isPlatform && row.district_overridden;
  const canWrite = row.defined && row.editable && (isPlatform ? row.can_write_platform : row.can_write_district);
  const who = isPlatform ? (row.can_write_platform ? 'platformYou' : 'notEditable') : districtWho(row);
  const roles = row.delegated_roles.map((r) => localName(locale, r.name_en, r.name_te));
  const json = typeof row.effective_value === 'object' && row.effective_value !== null;

  return (
    <article className="card set-card grid gap-3 p-4" data-testid="setting-card" data-key={row.key} aria-labelledby={`set-title-${seg}`}>
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div className="grid gap-1">
          <h3 id={`set-title-${seg}`} className="font-semibold">{label}</h3>
          <code className="text-xs text-muted">{row.key}</code>
        </div>
        {isPlatform ? null : (
          <span className="pill" data-tone={overridden ? 'info' : undefined} data-testid="setting-source">
            {overridden ? t('source.district') : t('source.platform')}
          </span>
        )}
      </div>
      {help ? <p className="text-sm text-muted">{help}</p> : null}
      {row.defined ? null : <p className="text-sm text-muted">{t('notDescribedHelp')}</p>}

      <dl className="set-values">
        {isPlatform ? (
          <div><dt>{t('platformDefault')}</dt><dd data-testid="setting-platform">{json ? <code className="break-all">{show(row.platform_value)}</code> : show(row.platform_value)}</dd></div>
        ) : (
          <>
            <div><dt>{t('current')}</dt><dd data-testid="setting-effective">{json ? <code className="break-all">{show(row.effective_value)}</code> : show(row.effective_value)}</dd></div>
            {overridden ? <div><dt>{t('platformDefault')}</dt><dd data-testid="setting-platform">{show(row.platform_value)}</dd></div> : null}
          </>
        )}
      </dl>

      <p className="text-sm" data-testid="setting-who">
        {who === 'superAdmin' ? <span className="pill">{t('who.superAdmin')}</span> : t(`who.${who}`)}
        {!isPlatform && row.district_override && row.district_permission ? (
          <span className="block text-xs text-muted">
            {roles.length > 0 ? t('who.delegatedTo', { roles: roles.join(', ') }) : t('who.delegatedNone')}
          </span>
        ) : null}
      </p>

      {canWrite ? (
        <SettingEditor district={district} def={row} label={label} scope={scope} hint={hint} options={options}
          text={settingInputText(isPlatform ? row.platform_value : overridden ? row.district_value : row.effective_value)}
          rowVersion={isPlatform ? row.platform_row_version : row.district_row_version}
          resetVersion={overridden ? row.district_row_version : null} />
      ) : null}

      <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-muted">
        <span>{isPlatform ? changed(row.platform_updated_at, row.platform_updated_by) : overridden ? changed(row.district_updated_at, row.district_updated_by) : changed(row.platform_updated_at, row.platform_updated_by)}</span>
        <Link className="link" href={`/d/${district}/settings/key/${encodeURIComponent(row.key)}`}>{t('history')}<span className="sr-only">: {label}</span></Link>
      </div>
    </article>
  );
}
