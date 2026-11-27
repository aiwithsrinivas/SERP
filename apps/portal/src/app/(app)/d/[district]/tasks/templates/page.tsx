import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip } from '@/components/collection/parts';
import { WorkNotices } from '@/components/work/work-view';
import { formatDay, localName } from '@/lib/names';
import { recurrenceText, templateTitle } from '@/lib/work-view';
import { listTemplates, requireTasks } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('templates.title') };
}

/**
 * Task templates (the reporting calendar, DATABASE_DESIGN §8.1.1): the district's templates and the platform's configuration
 * examples (read-only; Copy to use one). Readable by supervisors (work.task.read) and template managers; New / Copy / Edit
 * only with work.template.manage and the delegated task_templates.manage. Nothing official is seeded (OPEN_DECISIONS #222).
 */
// helpKey: tasks.templates
export default async function TemplatesPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district } = await params;
  const s = await requireTasks(district);
  if (!s.overview.can.templates_read) forbidden();
  const [t, locale, rows, f] = await Promise.all([getTranslations('tasks'), getLocale(), listTemplates(s.be, district), searchParams]);
  const root = `/d/${district}/tasks/templates`;
  const manage = s.overview.can.templates;
  const groups = [
    { id: 'district', title: t('templates.district'), subtitle: t('list.count', { n: rows.filter((r) => !r.is_example).length }) },
    { id: 'examples', title: t('templates.examples'), subtitle: t('templates.examplesSub') },
  ].filter((g) => rows.some((r) => (g.id === 'examples') === r.is_example));
  const items: CollectionItem[] = rows.map((r) => {
    const title = templateTitle(locale, r);
    return {
      id: r.id,
      group: r.is_example ? 'examples' : 'district',
      search: `${title} ${r.code}`,
      card: (
        <ColCard testId="template-card" data={{ enabled: r.enabled, example: r.is_example }} title={title} href={`${root}/${r.id}`}
          titleNote={r.code} tone={r.is_example ? 'ref' : r.enabled ? 'ok' : 'muted'}
          chips={r.is_example ? <ColChip tone="ref">{t('templates.example')}</ColChip>
            : <ColChip tone={r.enabled ? 'ok' : 'muted'}>{r.enabled ? t('templates.on') : t('templates.off')}</ColChip>}
          meta={<>
            <span>{recurrenceText(t, r, (d) => formatDay(locale, d))}</span>
            <span>{t(`vocab.ownerKind.${r.owner_kind}`)}: <code>{r.owner_permission}</code></span>
            {r.place_level ? <span>{r.place_level === 'district' ? t('fields.districtWide') : localName(locale, r.place_name_en ?? '', r.place_name_te)}</span> : null}
          </>}
          value={r.next_due ? t('templates.nextDue', { date: formatDay(locale, r.next_due) }) : null}
          footer={<>
            {r.form_key ? <span>{t('cards.byForm')}</span> : null}
            {!r.is_example ? <span>{t('templates.openTasks', { n: r.open_tasks })}</span> : null}
          </>}
          actions={<>
            <ColAction href={`${root}/${r.id}`} label={t('cards.openOf', { title })}>{t('cards.open')}</ColAction>
            {manage && r.is_example ? <ColAction href={`${root}/new?from=${r.id}`} testId="template-copy" label={t('templates.copyOf', { title })}>{t('templates.copy')}</ColAction> : null}
          </>} />
      ),
    };
  });
  return (
    <div className="grid gap-5">
      <WorkNotices done={f.done} error={f.error} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('templates.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('templates.intro')}</p>
        </div>
        {manage ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('templates.new')}</Link> : null}
      </div>
      {rows.length === 0 ? <EmptyState title={t('templates.empty')}><p>{t('templates.emptyHint')}</p></EmptyState> : (
        <div data-testid="template-list">
          <Collection id="task-templates" testId="templates" label={t('templates.title')} level={2} pageSize={12} open="all" groups={groups} items={items} />
        </div>
      )}
    </div>
  );
}
