import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { SUBJECT_TYPES, VISIT_PURPOSES } from '@serp/db/field';
import { VisitForm } from '@/components/field/field-forms';
import { FIELD_PERMISSIONS, labelOf } from '@/lib/field-view';
import { todayIST } from '@/lib/field-forms';
import { fieldPlaceProps, listVisits, requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('visits.edit') };
}

/** Correct your own visit (only the visitor; the database refuses anyone else). */
// helpKey: field.reports
export default async function EditVisitPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.visitCreate);
  const [t, locale, rows] = await Promise.all([getTranslations('field'), getLocale(), listVisits(s.be, district, id)]);
  const v = rows[0];
  if (!v || !v.is_mine) notFound();
  const place = await fieldPlaceProps(s.be, district, locale, v);
  return (
    <div className="grid gap-5">
      <h1 className="text-2xl font-semibold">{t('visits.edit')}</h1>
      <VisitForm district={district} place={place} today={todayIST()} cancelHref={`/d/${district}/field/visits/${v.id}`}
        purposes={VISIT_PURPOSES.map((p) => ({ value: p, label: t(`purpose.${p}`) }))}
        subjectTypes={SUBJECT_TYPES.map((x) => ({ value: x, label: t(`subject.types.${x}`) }))}
        values={{ id: v.id, rowVersion: v.row_version, visitedOn: v.visited_on, purpose: v.purpose, notes: v.notes,
          subject: { type: v.subject_type, id: v.subject_id, label: v.subject_name_en ? labelOf(locale, v.subject_name_en, v.subject_name_te) : null } }} />
    </div>
  );
}
