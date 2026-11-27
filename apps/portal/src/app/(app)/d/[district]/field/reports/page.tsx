import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { ReportList } from '@/components/field/report-list';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('reports.title') };
}

/** Field reports the user can read (field.report.read over the place), grouped by status (collection). */
// helpKey: field.reports
export default async function ReportsPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.reportRead);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <ReportList s={s} district={district} scope="all" done={(await searchParams).done} />
    </Suspense>
  );
}
