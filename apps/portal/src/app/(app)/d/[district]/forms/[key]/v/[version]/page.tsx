import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { formDefinitionSchema } from '@serp/db/forms';
import { VersionPreview } from '@/components/form-builder/preview';
import { Notice } from '@/components/notice';
import { VERSION_TONE } from '@/lib/form-builder-view';
import { localName } from '@/lib/names';
import { formDetail, requireForms } from '@/server/form-builder';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('formBuilder'))('record.preview') };
}

/** One version as staff see it (the real FormRenderer), to try with test answers; nothing is saved. */
// helpKey: field.forms
export default async function VersionPreviewPage({ params }: { params: Promise<{ district: string; key: string; version: string }> }) {
  const { district, key, version } = await params;
  const s = await requireForms(district);
  const [t, locale] = await Promise.all([getTranslations('formBuilder'), getLocale()]);
  let f;
  try {
    f = await formDetail(s.be, district, decodeURIComponent(key));
  } catch {
    return <Notice tone="error">{t('unavailable')}</Notice>;
  }
  const v = f?.versions.find((x) => x.version === Number(version));
  if (!f || !v) notFound();
  const parsed = formDefinitionSchema.safeParse(v.definition);
  const href = `/d/${district}/forms/${encodeURIComponent(f.key)}`;
  return (
    <div className="grid max-w-3xl gap-5">
      <div>
        <p className="text-sm text-muted"><Link href={href} className="link">{localName(locale, f.title_en, f.title_te)}</Link></p>
        <h1 className="text-2xl font-semibold">{t('record.previewOf', { v: v.version })}</h1>
        <p className="mt-2"><span className="pill" data-tone={VERSION_TONE[v.status]}>{t(`status.${v.status}`)}</span></p>
        <p className="mt-1 text-sm text-muted">{t('preview.intro')}</p>
      </div>
      {parsed.success ? <VersionPreview definition={parsed.data} locale={locale} /> : <Notice tone="warn">{t('preview.oldRules')}</Notice>}
    </div>
  );
}
