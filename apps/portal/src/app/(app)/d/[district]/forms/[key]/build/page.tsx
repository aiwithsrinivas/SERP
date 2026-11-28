import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden, notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { formFields, formDefinitionSchema } from '@serp/db/forms';
import { FormBuilder } from '@/components/form-builder/builder';
import { NewVersionForm } from '@/components/form-builder/record-actions';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { localName } from '@/lib/names';
import type { DistrictSession } from '@/server/session';
import { formDetail, requireForms } from '@/server/form-builder';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('formBuilder'))('builder.pageTitle') };
}

/**
 * The builder of a form's open draft. 403 unless the database says the user may change this form; without an open draft
 * it offers "Start a new version". The newest published version feeds the diff and the impact check of removed answered
 * questions; the keys of earlier versions are fixed.
 */
// helpKey: field.forms
export default async function BuildPage({ params }: { params: Promise<{ district: string; key: string }> }) {
  const { district, key } = await params;
  const s = await requireForms(district);
  return <Suspense fallback={<LoadingBlock />}><Build s={s} district={district} formKey={decodeURIComponent(key)} /></Suspense>;
}

async function Build({ s, district, formKey }: { s: DistrictSession; district: string; formKey: string }) {
  const [t, locale] = await Promise.all([getTranslations('formBuilder'), getLocale()]);
  let f;
  try {
    f = await formDetail(s.be, district, formKey);
  } catch {
    return <Notice tone="error">{t('unavailable')}</Notice>;
  }
  if (!f) notFound();
  if (!f.can_manage) forbidden();
  const href = `/d/${district}/forms/${encodeURIComponent(f.key)}`;
  const title = localName(locale, f.title_en, f.title_te);
  const draft = f.versions.find((v) => v.status === 'draft');
  const head = (v?: number) => (
    <div>
      <p className="text-sm text-muted"><Link href={href} className="link">{title}</Link></p>
      <h1 className="text-2xl font-semibold">{v ? t('builder.title', { v }) : t('builder.pageTitle')}</h1>
      <p className="mt-1 max-w-prose text-sm text-muted">{t('builder.intro')}</p>
    </div>
  );
  if (!draft) {
    return (
      <div className="grid max-w-3xl gap-5">
        {head()}
        <EmptyState title={t('builder.noDraft')}><NewVersionForm district={district} formKey={f.key} /></EmptyState>
      </div>
    );
  }
  const parsedDraft = formDefinitionSchema.safeParse(draft.definition);
  const newestPublished = f.versions.find((v) => v.status === 'published');
  const published = newestPublished ? formDefinitionSchema.safeParse(newestPublished.definition) : null;
  const earlierKeys = [...new Set(f.versions.filter((v) => v.status !== 'draft')
    .flatMap((v) => { const p = formDefinitionSchema.safeParse(v.definition); return p.success ? formFields(p.data).map((x) => x.key) : []; }))];
  return (
    <div className="grid gap-5">
      {head(draft.version)}
      {parsedDraft.success ? (
        <FormBuilder district={district} formKey={f.key} locale={locale}
          version={{ id: draft.id, version: draft.version, rowVersion: draft.row_version, definition: parsedDraft.data, changeNote: draft.change_note }}
          published={newestPublished && published?.success ? { version: newestPublished.version, definition: published.data } : null}
          answers={f.answers} earlierKeys={earlierKeys} />
      ) : <Notice tone="warn">{t('builder.oldRules')}</Notice>}
    </div>
  );
}
