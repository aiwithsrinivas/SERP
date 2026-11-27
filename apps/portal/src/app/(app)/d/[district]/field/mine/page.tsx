import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { ReportList } from '@/components/field/report-list';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('mine.title') };
}

/**
 * My field reports (field.report.create): drafts, sent, returned and accepted, returned ones first, like the field app's
 * "Sent" tab (MOBILE_ARCHITECTURE §6). A CRP sees only their own reports (RLS).
 */
// helpKey: field.reports
export default async function MinePage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.reportCreate);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <ReportList s={s} district={district} scope="mine" done={(await searchParams).done} />
    </Suspense>
  );
}
