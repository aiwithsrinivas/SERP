import type { Metadata } from 'next';
import { forbidden } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { TemplateForm } from '@/components/work/task-forms';
import { BackLink } from '@/components/work/work-view';
import { mandalOptions } from '@/server/agri-places';
import { oneTemplate, permissionOptions, requireTasks } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('templates.new') };
}

/** New district template, optionally copied from a platform example (?from=<id>). It starts switched off. */
// helpKey: tasks.templates
export default async function NewTemplatePage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ from?: string }>;
}) {
  const { district } = await params;
  const { from } = await searchParams;
  const s = await requireTasks(district);
  if (!s.overview.can.templates) forbidden();
  const [t, locale] = await Promise.all([getTranslations('tasks'), getLocale()]);
  const [mandals, perms, example] = await Promise.all([
    mandalOptions(s.be, district, locale), permissionOptions(s.be, district),
    from && uuidSchema.safeParse(from).success ? oneTemplate(s.be, district, from) : Promise.resolve(null),
  ]);
  const prefill = example?.is_example ? example : null;
  const back = `/d/${district}/tasks/templates`;
  const permissions = perms.map((p) => ({ value: p.code, label: p.role_names.length > 0 ? `${p.code} (${p.role_names.join(', ')})` : p.code }));
  return (
    <div className="grid max-w-4xl gap-5">
      <BackLink href={back} label={t('backTo', { section: t('tabs.templates') })} />
      <h1 className="text-2xl font-semibold">{t('templates.new')}</h1>
      {prefill ? <p className="text-sm text-muted">{t('templates.copiedFrom', { title: prefill.title_en })}</p> : null}
      <div className="card p-4">
        <TemplateForm district={district} item={null} prefill={prefill} permissions={permissions} mandals={mandals} villages={[]}
          placeMandalId={null} placeVillageId={null} districtUnitId={s.overview.district_unit_id ?? ''} cancelHref={back} />
      </div>
    </div>
  );
}
