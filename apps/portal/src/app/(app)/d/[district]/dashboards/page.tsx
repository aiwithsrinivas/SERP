import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { OverviewRow } from '@serp/db/dashboard-design';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip } from '@/components/collection/parts';
import '@/components/collection/collection.css';
import { DdAction } from '@/components/dashboard-design/designer-forms';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { formatDay, localName } from '@/lib/names';
import { designOverview, requireDesigner } from '@/server/dashboard-design';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboardDesigner'))('title') };
}

/**
 * Layouts of the role default dashboards for this district (portal.dashboard_design_overview): each dashboard's state
 * template and this district's variant, with status, which one the district's viewers see now and what the user may do.
 */
// helpKey: dashboard.designer
export default async function DashboardsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireDesigner(district);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <LayoutList district={district} />
    </Suspense>
  );
}

async function LayoutList({ district }: { district: string }) {
  const s = await requireDesigner(district);
  const [t, locale] = await Promise.all([getTranslations(), getLocale()]);
  const head = (
    <header className="grid gap-1">
      <h1 className="text-2xl font-semibold">{t('dashboardDesigner.title')}</h1>
      <p className="max-w-prose text-sm text-muted">{t('dashboardDesigner.intro')}</p>
    </header>
  );
  let rows: OverviewRow[];
  try {
    rows = await designOverview(s.be, district);
  } catch {
    return <>{head}<Notice tone="error">{t('dashboardDesigner.errors.unavailable')}</Notice></>;
  }
  if (rows.length === 0) {
    return <>{head}<EmptyState title={t('dashboardDesigner.list.emptyTitle')}><p>{t('dashboardDesigner.list.emptyBody')}</p></EmptyState></>;
  }
  const districtName = localName(locale, s.district.name_en, s.district.name_te);
  const dashboards = [...new Map(rows.map((r) => [r.dashboard_key, r])).values()];
  const items: CollectionItem[] = rows.map((r) => {
    const scopeLabel = r.scope === 'state' ? t('dashboardDesigner.scope.state') : t('dashboardDesigner.scope.district', { district: districtName });
    const name = `${localName(locale, r.dashboard_name_en, r.dashboard_name_te)} · ${scopeLabel}`;
    const href = r.layout_id ? `/d/${district}/dashboards/${r.layout_id}` : null;
    const chips = (
      <>
        {r.published_version_no !== null ? <ColChip tone="ok">{t('dashboardDesigner.status.publishedNo', { n: r.published_version_no })}</ColChip> : null}
        {r.draft_version_no !== null ? <ColChip tone="info">{t('dashboardDesigner.status.draftNo', { n: r.draft_version_no })}</ColChip> : null}
        {r.layout_id === null ? <ColChip tone="muted">{t('dashboardDesigner.status.none')}</ColChip> : null}
        {r.in_use ? <ColChip tone="ok" testId="in-use">{t('dashboardDesigner.status.inUse')}</ColChip> : null}
      </>
    );
    const meta = r.published_at
      ? t('dashboardDesigner.list.published', { date: formatDay(locale, r.published_at), name: r.published_by_name ?? t('dashboardDesigner.list.system') })
      : r.scope === 'district' && !r.layout_id ? t('dashboardDesigner.list.noVariant') : t('dashboardDesigner.list.neverPublished');
    const actions = href ? (
      <Link href={href} className="col-act col-act-primary" data-testid="open-layout">
        {r.can_edit ? t('dashboardDesigner.list.open') : t('dashboardDesigner.list.view')}<span className="sr-only">: {name}</span>
      </Link>
    ) : r.can_edit && r.scope === 'district' ? (
      <DdAction action="createVariant" fields={{ district, dashboardKey: r.dashboard_key }} tone="primary" testId="create-variant"
        label={t('dashboardDesigner.list.createVariant')} srLabel={name} />
    ) : null;
    return {
      id: `${r.dashboard_key}:${r.scope}`,
      group: r.dashboard_key,
      search: name,
      facets: { scope: r.scope },
      card: (
        <ColCard testId="layout-card" data={{ scope: r.scope, dashboard: r.dashboard_key, layout: r.layout_id }} title={name} href={href}
          tone={r.in_use ? 'ok' : 'muted'} chips={chips} meta={meta}
          value={r.layout_id ? String(r.widget_count) : null} valueNote={r.layout_id ? t('dashboardDesigner.list.widgets') : null}
          footer={!r.can_edit ? <span className="text-xs text-muted">{t('dashboardDesigner.list.readOnly')}</span> : null}
          actions={actions} />
      ),
    };
  });
  return (
    <>
      {head}
      <p className="max-w-prose text-sm text-muted">{t('dashboardDesigner.list.howItWorks')}</p>
      <Collection id="dd-layouts" testId="layouts" label={t('dashboardDesigner.list.label')} search={false} open="all"
        groups={dashboards.map((d) => ({
          id: d.dashboard_key, title: localName(locale, d.dashboard_name_en, d.dashboard_name_te),
          subtitle: t('dashboardDesigner.list.chosenBy', { permission: d.view_permission }),
        }))}
        items={items} level={2} />
    </>
  );
}
