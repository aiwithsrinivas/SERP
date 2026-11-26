import { getLocale, getTranslations } from 'next-intl/server';
import { locales } from '@serp/i18n';
import { getMessages } from '@serp/i18n';
import { setLocaleAction } from '@/app/actions/locale';

/** తెలుగు / English toggle (a form per language; works without JavaScript). */
export async function LanguageSwitch({ back }: { back: string }) {
  const current = await getLocale();
  const t = await getTranslations('common');
  return (
    <div role="group" aria-label={t('language')} className="inline-flex overflow-hidden rounded-[var(--radius-control)] border border-border-subtle">
      {locales.map((l) => (
        <form key={l} action={setLocaleAction}>
          <input type="hidden" name="locale" value={l} />
          <input type="hidden" name="back" value={back} />
          <button type="submit" lang={l} aria-pressed={current === l}
            className={`min-h-[36px] px-3 text-sm font-semibold ${current === l ? 'bg-primary-soft text-fg' : 'text-muted hover:text-fg'}`}>
            {getMessages(l).common.languageName}
          </button>
        </form>
      ))}
    </div>
  );
}
