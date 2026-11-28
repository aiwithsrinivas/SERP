import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { FORM_PURPOSES } from '@serp/db/form-builder';
import { NewFormForm } from '@/components/form-builder/new-form';
import { Notice } from '@/components/notice';
import { formOptions, requireForms } from '@/server/form-builder';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('formBuilder'))('new.title') };
}

/**
 * New form: scope (this district, or every district for the Super Admin), short name, kind of report, te + en title and
 * description, and who fills it in / reads the answers (permission codes of the form's module, defaults from the state
 * forms of that purpose). Creates the form with a first draft and opens the builder. Only when the database says the user
 * builds forms here (form_options), else 403.
 */
// helpKey: field.forms
export default async function NewFormPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireForms(district);
  const t = await getTranslations('formBuilder');
  let options;
  try {
    options = await formOptions(s.be, district);
  } catch {
    return <Notice tone="error">{t('unavailable')}</Notice>;
  }
  if (!options.can_manage_district && !options.can_manage_state) forbidden();
  const scopes = [...(options.can_manage_district ? ['district' as const] : []), ...(options.can_manage_state ? ['state' as const] : [])];
  const perm = (action: string) => options.permissions.filter((p) => p.action === action)
    .map((p) => ({ value: p.code, label: p.description ? `${p.code} · ${p.description}` : p.code }));
  return (
    <div className="grid max-w-3xl gap-5">
      <div>
        <p className="text-sm text-muted"><Link href={`/d/${district}/forms`} className="link">{t('record.back')}</Link></p>
        <h1 className="text-2xl font-semibold">{t('new.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('new.intro')}</p>
      </div>
      <NewFormForm district={district} scopes={scopes} segment={options.segment ?? ''} purposes={[...FORM_PURPOSES]}
        submitOptions={perm('create')} readOptions={perm('read')} defaults={options.defaults} />
    </div>
  );
}
