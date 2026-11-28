import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { FormListRow } from '@serp/db/form-builder';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { STATUS_TONE as TONE, statusOf } from '@/lib/form-builder-view';
import { formatDay, localName } from '@/lib/names';
import type { DistrictSession } from '@/server/session';
import { formList, formOptions, requireForms } from '@/server/form-builder';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('formBuilder'))('title') };
}

/**
 * Forms list (collection): this district's own forms and the state forms, with status, newest version, how many task
 * templates and submissions use each, and whether the user may change it (the database's answer per row). "New form"
 * appears only when the database says the user builds forms here.
 */
// helpKey: field.forms
export default async function FormsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireForms(district);
  return <Suspense fallback={<LoadingBlock />}><FormsList s={s} district={district} /></Suspense>;
}

async function FormsList({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('formBuilder'), getLocale()]);
  let rows: FormListRow[];
  let canCreate = false;
  try {
    const [list, options] = await Promise.all([formList(s.be, district), formOptions(s.be, district)]);
    rows = list;
    canCreate = options.can_manage_district || options.can_manage_state;
  } catch {
    return <Notice tone="error">{t('unavailable')}</Notice>;
  }
  const root = `/d/${district}/forms`;
  const items: CollectionItem[] = rows.map((r) => {
    const title = localName(locale, r.title_en, r.title_te);
    const href = `${root}/${encodeURIComponent(r.key)}`;
    const status = statusOf(r);
    return {
      id: r.key,
      group: r.scope,
      search: `${r.title_en} ${r.title_te ?? ''} ${r.key}`,
      facets: { status, scope: r.scope },
      sort: { title, updated: r.updated_at },
      card: (
        <ColCard testId="form-card" data={{ key: r.key, status }} title={title} href={href}
          titleNote={r.published_version !== null ? t('card.published', { v: r.published_version }) : t('card.noPublished')}
          chips={<>
            <span className="pill" data-tone={TONE[status]} data-testid="form-status">{t(`status.${status}`)}</span>
            {r.draft_version !== null && status !== 'draft' ? <span className="pill" data-tone="warn">{t('card.draft', { v: r.draft_version })}</span> : null}
            {r.is_sample ? <span className="pill" data-tone="warn">{t('sample')}</span> : null}
          </>}
          meta={<>
            <span>{t(`purpose.${r.purpose}`)}</span>
            <span data-testid="form-usage">{t('card.usage', { templates: r.task_templates, submissions: r.submissions })}</span>
            <span>{t('card.changed', { date: formatDay(locale, r.updated_at) })}</span>
          </>}
          footer={!r.can_manage ? <span className="text-muted">{t('card.readOnly')}</span> : undefined}
          actions={<>
            <ColAction href={href} label={t('card.openOf', { name: title })}>{t('card.open')}</ColAction>
            {r.can_manage && r.draft_version !== null
              ? <ColAction href={`${href}/build`} label={t('card.buildOf', { name: title })}>{t('card.build')}</ColAction> : null}
          </>} />
      ),
      cells: [
        { text: title, href, sub: r.key },
        t(`scope.${r.scope}`),
        { text: t(`status.${status}`), tone: TONE[status] },
        { text: String(r.task_templates), num: true },
        { text: String(r.submissions), num: true },
      ],
    };
  });
  const count = (g: string) => rows.filter((r) => r.scope === g).length;
  const groups = (['district', 'state'] as const).filter((g) => count(g) > 0)
    .map((g) => ({ id: g, title: t(`groups.${g}`), subtitle: t('groupCaption', { n: count(g) }) }));
  const statuses = (['published', 'draft', 'off', 'retired', 'none'] as const).filter((x) => rows.some((r) => statusOf(r) === x));
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {canCreate ? <Link href={`${root}/new`} className="btn btn-primary" data-testid="new-form"><Icon name="plus" />{t('newForm')}</Link> : null}
      </div>
      {rows.length === 0 ? <EmptyState title={t('empty')}><p>{canCreate ? t('emptyHint') : t('emptyHintReadOnly')}</p></EmptyState> : (
        <Collection id="forms" testId="forms" label={t('title')} level={2} pageSize={12} open="all" groups={groups} items={items}
          columns={[{ label: t('columns.form') }, { label: t('columns.scope') }, { label: t('columns.status') },
            { label: t('columns.templates') }, { label: t('columns.submissions') }]}
          facets={[{ id: 'status', label: t('facets.status'), options: statuses.map((x) => ({ value: x, label: t(`status.${x}`) })) }]}
          sorts={[{ id: 'title', label: t('sortTitle'), key: 'title', dir: 'asc' as const }, { id: 'updated', label: t('sortUpdated'), key: 'updated', dir: 'desc' as const }]} />
      )}
    </div>
  );
}
