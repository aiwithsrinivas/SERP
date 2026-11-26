import Link from 'next/link';
import { Suspense, type ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { CONTENT_STATUSES, WORKFLOW_ACTIONS, type ContentStatus, type WebsiteItemType } from '@serp/db/website';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { errorParam } from '@/lib/website-forms';
import { ITEM_SECTION, workflowCan } from '@/lib/website-view';
import { websiteHistory, type WebsiteSession } from '@/server/website';
import { HistoryList } from './history-list';
import { StatusChip } from './status-chip';
import { WorkflowBar } from './workflow-bar';

async function History({ s, district, type, id }: { s: WebsiteSession; district: string; type: WebsiteItemType; id: string }) {
  return <HistoryList rows={await websiteHistory(s.be, district, type, id)} />;
}

/** One item: title and status, the result of the last save or step, the workflow bar, the form and the history. */
export async function ItemDetail({ s, district, type, id, title, status, saved, done, error, form }: {
  s: WebsiteSession; district: string; type: WebsiteItemType; id: string; title: string; status: ContentStatus;
  saved?: string; done?: string; error?: string; form: ReactNode;
}) {
  const [t, tr] = await Promise.all([getTranslations('website'), getTranslations()]);
  const refused = errorParam(error);
  const section = ITEM_SECTION[type];
  const root = `/d/${district}/website`;
  const savedStatus = (CONTENT_STATUSES as readonly string[]).includes(saved ?? '') ? saved : null;
  const doneAction = (WORKFLOW_ACTIONS as readonly string[]).includes(done ?? '') ? done : null;
  return (
    <div className="grid gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`${root}/${section}`} className="link">{t('form.back', { section: t(`tabs.${section}`) })}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{title || t('list.untitled')}</h1>
        <StatusChip status={status} label={t(`status.${status}`)} />
      </div>
      {savedStatus && (savedStatus === 'draft' || savedStatus === 'in_review' || savedStatus === 'published')
        ? <Notice tone="ok">{t(`form.saved.${savedStatus}`)}</Notice> : null}
      {doneAction ? <Notice tone="ok">{t(`workflow.done.${doneAction}`)}</Notice> : null}
      {refused ? <Notice tone="error">{tr(refused)}</Notice> : null}

      <section className="card grid gap-3 p-4" aria-labelledby="next-step">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="next-step" className="font-semibold">{t('workflow.title')}</h2>
          <Link href={`${root}/preview/${type}/${id}`} className="btn btn-ghost btn-sm"><Icon name="eye" />{t('preview.title')}</Link>
        </div>
        <WorkflowBar district={district} itemType={type} id={id} title={title} status={status} can={workflowCan(s.permissions)}
          back={`${root}/${section}/${id}`} />
      </section>

      <section className="card grid gap-4 p-4" aria-labelledby="details">
        <h2 id="details" className="font-semibold">{t('form.edit')}</h2>
        {form}
      </section>

      <Suspense fallback={<LoadingBlock />}>
        <History s={s} district={district} type={type} id={id} />
      </Suspense>
    </div>
  );
}
