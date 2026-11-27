import { getLocale, getTranslations } from 'next-intl/server';
import type { SettingRow, SettingScope } from '@serp/db/settings';
import { localName } from '@/lib/names';
import { groupByModule } from '@/lib/settings-view';
import { SettingCard } from './setting-card';

/** Settings grouped by owning module (module label from i18n when present, else core.modules.name_en). */
export async function SettingGroups({ district, rows, scope }: { district: string; rows: SettingRow[]; scope: SettingScope }) {
  const [t, locale] = await Promise.all([getTranslations('settings'), getLocale()]);
  return (
    <>
      {groupByModule(rows).map((g) => (
        <section key={g.module} className="grid gap-3" aria-labelledby={`set-group-${scope}-${g.module}`} data-testid="settings-group">
          <h2 id={`set-group-${scope}-${g.module}`} className="text-lg font-semibold">
            {t.has(`modules.${g.module}`) ? t(`modules.${g.module}`) : localName(locale, g.moduleNameEn ?? g.module, null)}
          </h2>
          {g.rows.map((r) => <SettingCard key={r.key} district={district} row={r} scope={scope} />)}
        </section>
      ))}
    </>
  );
}
