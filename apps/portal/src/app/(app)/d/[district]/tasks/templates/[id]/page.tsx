import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { formatDayList } from '@serp/db/work';
import { ColChip } from '@/components/collection/parts';
import { TemplateToggle } from '@/components/work/task-actions';
import { TemplateForm } from '@/components/work/task-forms';
import { BackLink, WorkNotices } from '@/components/work/work-view';
import { formatDay, localName } from '@/lib/names';
import { recurrenceText, templateTitle } from '@/lib/work-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { oneTemplate, permissionOptions, requireTasks, templatePreview } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('templates.record') };
}

/**
 * One template: what it creates, the next occurrences (preview, with the district's Sunday shift), switch on / off and the
 * edit form for template managers. A platform example is read-only here (Copy it from the list). 404 if not visible.
 */
// helpKey: tasks.templates
export default async function TemplatePage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireTasks(district);
  const [t, locale, tpl, f] = await Promise.all([getTranslations('tasks'), getLocale(), oneTemplate(s.be, district, id), searchParams]);
  if (!tpl) notFound();
  const editable = s.overview.can.templates && !tpl.is_example;
  const mandalOf = tpl.place_level === 'mandal' ? tpl.geo_unit_id : null;
  const [preview, mandals, perms, villages] = await Promise.all([
    templatePreview(s.be, district, id, 6),
    editable ? mandalOptions(s.be, district, locale) : Promise.resolve([]),
    editable ? permissionOptions(s.be, district) : Promise.resolve([]),
    editable && mandalOf ? villageOptions(s.be, district, mandalOf, locale) : Promise.resolve([]),
  ]);
  const back = `/d/${district}/tasks/templates`;
  const title = templateTitle(locale, tpl);
  const permissions = perms.map((p) => ({ value: p.code, label: p.role_names.length > 0 ? `${p.code} (${p.role_names.join(', ')})` : p.code }));
  return (
    <div className="grid gap-5">
      <BackLink href={back} label={t('backTo', { section: t('tabs.templates') })} />
      <WorkNotices done={f.done} error={f.error} />
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{title}</h1>
        <span data-testid="template-state">
          {tpl.is_example ? <ColChip tone="ref">{t('templates.example')}</ColChip>
            : <ColChip tone={tpl.enabled ? 'ok' : 'muted'}>{tpl.enabled ? t('templates.on') : t('templates.off')}</ColChip>}
        </span>
      </div>
      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="tpl-head">
          <h2 id="tpl-head" className="text-lg font-semibold">{t('record.details')}</h2>
          <dl className="kv">
            <dt>{t('fields.code')}</dt><dd><code>{tpl.code}</code></dd>
            <dt>{t('fields.recurrence')}</dt><dd>{recurrenceText(t, tpl, (d) => formatDay(locale, d))}</dd>
            <dt>{t('fields.leadDays')}</dt><dd>{tpl.lead_days}</dd>
            <dt>{t('fields.ownerRule')}</dt><dd>{t(`vocab.ownerKind.${tpl.owner_kind}`)}: <code>{tpl.owner_permission}</code></dd>
            <dt>{t('fields.formKey')}</dt><dd>{tpl.form_key ? <code>{tpl.form_key}</code> : t('templates.noForm')}</dd>
            <dt>{t('fields.reminderDays')}</dt><dd>{tpl.reminder_before_days ? formatDayList(tpl.reminder_before_days) : t('templates.ruleDays')}</dd>
            {tpl.place_level ? <><dt>{t('fields.place')}</dt>
              <dd>{tpl.place_level === 'district' ? t('fields.districtWide') : localName(locale, tpl.place_name_en ?? '', tpl.place_name_te)}</dd></> : null}
            {tpl.note_en ? <><dt>{t('fields.source')}</dt><dd>{tpl.note_en}</dd></> : null}
            {!tpl.is_example ? <><dt>{t('templates.openTasksLabel')}</dt><dd>{tpl.open_tasks}</dd></> : null}
          </dl>
          {editable ? <TemplateToggle district={district} id={tpl.id} enabled={tpl.enabled} /> : null}
          {tpl.is_example ? <p className="text-sm text-muted">{t('templates.exampleNote')}</p> : null}
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="prev-head" data-testid="template-preview">
          <h2 id="prev-head" className="text-lg font-semibold">{t('templates.preview')}</h2>
          {preview.length === 0 ? <p className="text-sm text-muted">{t('templates.noOccurrence')}</p> : (
            <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="prev-head">
              <table className="table">
                <thead><tr><th scope="col">{t('templates.period')}</th><th scope="col">{t('fields.due')}</th><th scope="col">{t('templates.createdOn')}</th></tr></thead>
                <tbody>
                  {preview.map((p) => (
                    <tr key={p.period_key + p.due_on}><td>{p.period_key}</td><td>{formatDay(locale, p.due_on)}</td><td>{formatDay(locale, p.created_on)}</td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </section>
      </div>
      {editable ? (
        <section className="card grid gap-3 p-4" aria-labelledby="edit-head">
          <h2 id="edit-head" className="text-lg font-semibold">{t('templates.edit')}</h2>
          <p className="text-sm text-muted">{t('templates.editNote')}</p>
          <TemplateForm district={district} item={tpl} prefill={null} permissions={permissions} mandals={mandals} villages={villages}
            placeMandalId={mandalOf} placeVillageId={null} districtUnitId={s.overview.district_unit_id ?? ''} cancelHref={back} />
        </section>
      ) : null}
    </div>
  );
}
