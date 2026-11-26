import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { WORKFLOW_ACTIONS, type QueueRow } from '@serp/db';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { StatusChip } from '@/components/website/status-chip';
import { WorkflowBar } from '@/components/website/workflow-bar';
import { formatDay } from '@/lib/names';
import { errorParam } from '@/lib/website-forms';
import { ITEM_SECTION, pickText, workflowCan } from '@/lib/website-view';
import { requireWebsite, websiteQueue, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('queue.title') };
}

/**
 * Approval queue: everything in review or approved in the user's area. The PD approves or sends back, the District
 * Admin publishes (buttons follow permission codes; the database decides again). Who created / approved it, and when.
 */
// helpKey: content.website
export default async function QueuePage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district } = await params;
  const s = await requireWebsite(district);
  const { done, error } = await searchParams;
  return <Suspense fallback={<LoadingBlock />}><Queue s={s} district={district} done={done} error={error} /></Suspense>;
}

async function Queue({ s, district, done, error }: { s: WebsiteSession; district: string; done?: string; error?: string }) {
  const [t, tr, locale, rows] = await Promise.all([getTranslations('website'), getTranslations(), getLocale(), websiteQueue(s.be, district)]);
  const refused = errorParam(error);
  const root = `/d/${district}/website`;
  const doneAction = (WORKFLOW_ACTIONS as readonly string[]).includes(done ?? '') ? done : null;
  const can = workflowCan(s.permissions);
  const group = (status: 'in_review' | 'approved', heading: string) => {
    const list = rows.filter((r) => r.status === status);
    return (
      <section className="card" aria-labelledby={`q-${status}`}>
        <h2 id={`q-${status}`} className="border-b border-border-subtle px-4 py-3 font-semibold">{heading} ({list.length})</h2>
        {list.length === 0 ? <div className="p-4"><EmptyState title={t('queue.empty')} /></div> : (
          <div className="table-wrap">
            <table className="data-table" data-testid={`queue-${status}`}>
              <thead>
                <tr>
                  <th scope="col">{t('queue.item')}</th><th scope="col">{t('list.area')}</th><th scope="col">{t('queue.created')}</th>
                  <th scope="col">{t('queue.approvedBy')}</th><th scope="col">{t('statusLabel')}</th><th scope="col">{t('queue.actions')}</th>
                </tr>
              </thead>
              <tbody>{list.map((r) => <Row key={`${r.item_type}-${r.id}`} r={r} />)}</tbody>
            </table>
          </div>
        )}
      </section>
    );
  };
  function Row({ r }: { r: QueueRow }) {
    const title = pickText(locale, r.title_en, r.title_te) || t('list.untitled');
    return (
      <tr>
        <td>
          <span className="block text-xs text-muted">{t(`itemType.${r.item_type}`)}</span>
          <Link href={`${root}/${ITEM_SECTION[r.item_type]}/${r.id}`} className="link font-medium">{title}</Link>
        </td>
        <td>{r.geo_name_en ? pickText(locale, r.geo_name_en, r.geo_name_te) : t('list.wholeDistrict')}</td>
        <td className="whitespace-nowrap text-sm">{r.created_by_name ? t('queue.byOn', { name: r.created_by_name, date: formatDay(locale, r.created_at) }) : formatDay(locale, r.created_at)}</td>
        <td className="whitespace-nowrap text-sm">{r.approved_at ? (r.approved_by_name ? t('queue.byOn', { name: r.approved_by_name, date: formatDay(locale, r.approved_at) }) : formatDay(locale, r.approved_at)) : '—'}</td>
        <td><StatusChip status={r.status} label={t(`status.${r.status}`)} /></td>
        <td><WorkflowBar compact district={district} itemType={r.item_type} id={r.id} title={title} status={r.status} can={can} back={`${root}/queue`} /></td>
      </tr>
    );
  }
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('queue.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('queue.intro')}</p>
      </div>
      {doneAction ? <Notice tone="ok">{t(`workflow.done.${doneAction}`)}</Notice> : null}
      {refused ? <Notice tone="error">{tr(refused)}</Notice> : null}
      {group('in_review', t('queue.inReview'))}
      {group('approved', t('queue.approved'))}
      <p className="text-sm text-muted">{t('liveNote')}</p>
    </div>
  );
}
