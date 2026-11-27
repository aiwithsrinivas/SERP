import type { Metadata } from 'next';
import { getLocale, getTranslations } from 'next-intl/server';
import { SUBJECT_TYPES, VISIT_PURPOSES } from '@serp/db/field';
import { VisitForm } from '@/components/field/field-forms';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { todayIST } from '@/lib/field-forms';
import { fieldPlaceProps, requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('visits.new') };
}

/** Record a visit (field.visit.create; the database checks the place again). */
// helpKey: field.reports
export default async function NewVisitPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireField(district, FIELD_PERMISSIONS.visitCreate);
  const [t, locale] = await Promise.all([getTranslations('field'), getLocale()]);
  const place = await fieldPlaceProps(s.be, district, locale, null);
  const today = todayIST();
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('visits.new')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('visits.newIntro')}</p>
      </div>
      <VisitForm district={district} place={place} today={today} cancelHref={`/d/${district}/field/visits`}
        purposes={VISIT_PURPOSES.map((p) => ({ value: p, label: t(`purpose.${p}`) }))}
        subjectTypes={SUBJECT_TYPES.map((x) => ({ value: x, label: t(`subject.types.${x}`) }))}
        values={{ id: null, rowVersion: null, visitedOn: today, purpose: '', notes: null, subject: { type: null, id: null, label: null } }} />
    </div>
  );
}
