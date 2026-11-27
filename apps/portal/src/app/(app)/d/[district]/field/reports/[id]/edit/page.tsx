import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { SUBJECT_TYPES } from '@serp/db/field';
import { Notice } from '@/components/notice';
import { ReportForm } from '@/components/field/field-forms';
import { FIELD_PERMISSIONS, labelOf, monthLabel, monthOf, recentMonths } from '@/lib/field-view';
import { todayIST } from '@/lib/field-forms';
import { fieldPlaceProps, oneReport, reportDetail, requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('record.edit') };
}

/**
 * Continue a draft or fix a returned report: the same form with the answers filled in and the reviewer's reason on top
 * (MOBILE_ARCHITECTURE §6 "Fixing a returned report"). Sending again makes a new version linked to the original.
 */
// helpKey: field.reports
export default async function EditReportPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.reportCreate);
  const [t, locale, r, d] = await Promise.all([getTranslations('field'), getLocale(), oneReport(s.be, district, id), reportDetail(s.be, district, id)]);
  if (!r || !d || !r.is_mine || (r.status !== 'draft' && r.status !== 'returned')) notFound();
  const place = await fieldPlaceProps(s.be, district, locale, r);
  const months = [...new Set([monthOf(r.period_start), ...recentMonths(todayIST())])];
  const root = `/d/${district}/field`;
  return (
    <div className="grid gap-5">
      <div>
        <p className="text-sm text-muted"><Link href={`${root}/reports/${r.id}`} className="link">{t('record.back')}</Link></p>
        <h1 className="text-2xl font-semibold">{labelOf(locale, r.form_title_en, r.form_title_te)}</h1>
      </div>
      {r.status === 'returned' && d.last_return_note ? <Notice tone="warn">{t('record.returnedNote', { note: d.last_return_note })}</Notice> : null}
      <ReportForm district={district} place={place} locale={locale} definition={d.definition} ifc={r.kind === 'ifc_consolidated'}
        months={months.map((m) => ({ value: m, label: monthLabel(locale, m) }))}
        subjectTypes={SUBJECT_TYPES.map((x) => ({ value: x, label: t(`subject.types.${x}`) }))} cancelHref={`${root}/reports/${r.id}`}
        values={{ id: r.id, rowVersion: r.row_version, formVersionId: null, month: monthOf(r.period_start),
          subject: { type: r.subject_type, id: r.subject_id, label: r.subject_name_en ? labelOf(locale, r.subject_name_en, r.subject_name_te) : null },
          answers: d.answers, visitId: null, taskId: null }} />
    </div>
  );
}
