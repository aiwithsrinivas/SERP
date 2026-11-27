import 'server-only';
import { getTranslations } from 'next-intl/server';
import { stageName, stageOptions, type ProjVocab, type StageLevel, type Template } from '@serp/db/projects';
import { localName } from '@/lib/names';
import type { Backend } from './backend';
import { districtStaff } from './data';

export interface Option {
  value: string;
  label: string;
}

/** Programmes and fund lines (configuration), labelled with their category from the programmes catalogue messages. */
export async function programmeOptions(vocab: ProjVocab, locale: string): Promise<Option[]> {
  const t = await getTranslations('programmes.categories');
  const cat = (code: string) => (t.has(code) ? t(code) : code);
  return vocab.programmes.map((p) => ({ value: p.id, label: `${localName(locale, p.name_en, p.name_te)} (${cat(p.category_code)})` }));
}

/** People with a current role in the district the caller may see (portal.district_staff), once each. */
export async function staffOptions(be: Backend, district: string, locale: string): Promise<Option[]> {
  const rows = await districtStaff(be, district).catch(() => []);
  const seen = new Map<string, Option>();
  for (const r of rows) {
    if (r.state !== 'active' || seen.has(r.user_id)) continue;
    const role = localName(locale, r.role_name_en, r.role_name_te);
    seen.set(r.user_id, { value: r.user_id, label: [r.full_name ?? r.email ?? '—', role].filter(Boolean).join(' · ') });
  }
  return [...seen.values()].sort((a, b) => a.label.localeCompare(b.label));
}

export const reasonOptions = (vocab: ProjVocab, locale: string): Option[] =>
  vocab.reasons.map((r) => ({ value: r.code, label: localName(locale, r.name_en, r.name_te) }));

export const exceptionCanonicals = (vocab: ProjVocab) => new Set(vocab.canonical.filter((c) => c.reason_required).map((c) => c.code));

export function canonicalLabel(vocab: ProjVocab, code: string, locale: string): string {
  const c = vocab.canonical.find((x) => x.code === code);
  return c ? localName(locale, c.name_en, c.name_te) : code;
}

/** The stage moves the template allows from here, labelled "Next: …", "Back to … (reason)", "… (reason)". */
export async function stageChoices(template: Template, level: StageLevel, current: string, progress: string, vocab: ProjVocab, locale: string) {
  const t = await getTranslations('projects.event');
  return stageOptions(template, level, current, progress, exceptionCanonicals(vocab)).map((o) => {
    const name = stageName(template, level, o.code, locale);
    const label = o.kind === 'next' ? t('choice.next', { stage: name })
      : o.kind === 'resume' ? t('choice.resume', { stage: name })
        : o.kind === 'back' ? t('choice.back', { stage: name }) : t('choice.exception', { stage: name });
    return { code: o.code, label, needsReason: o.needsReason };
  });
}
