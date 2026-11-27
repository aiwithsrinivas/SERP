import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { ReportList } from '@/components/field/report-list';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('review.title') };
}

/**
 * Review queue (MOBILE_ARCHITECTURE §6.1): sent reports in the reviewer's geography that are not their own, oldest first,
 * with days waiting and an overdue flag (core.settings field.report.review_due_days). Needs field.report.verify.
 */
// helpKey: field.reports
export default async function ReviewPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.reportVerify);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <ReportList s={s} district={district} scope="review" done={(await searchParams).done} />
    </Suspense>
  );
}
