import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { SUBJECT_TYPES } from '@serp/db/field';
import { EmptyState } from '@/components/empty-state';
import { ReportForm } from '@/components/field/field-forms';
import { FIELD_PERMISSIONS, labelOf, monthLabel, monthOf, recentMonths } from '@/lib/field-view';
import { todayIST } from '@/lib/field-forms';
import { fieldForms, fieldPlaceProps, requireField } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('reports.new') };
}

/**
 * Send a report: first choose the form (published versions of the form registry the user may fill in), then the period,
 * place and the form's questions, rendered from the version's definition (FormRenderer). Save a draft or send.
 */
// helpKey: field.reports
export default async function NewReportPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ form?: string; visit?: string; task?: string }>;
}) {
  const { district } = await params;
  const q = await searchParams;
  const s = await requireField(district, FIELD_PERMISSIONS.reportCreate);
  const [t, locale, forms] = await Promise.all([getTranslations('field'), getLocale(), fieldForms(s.be, district)]);
  const offered = forms.filter((f) => f.can_submit);
  const form = offered.find((f) => f.form_key === q.form);
  const root = `/d/${district}/field`;
  if (!form) {
    return (
      <div className="grid gap-5">
        <div>
          <h1 className="text-2xl font-semibold">{t('reports.new')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('reports.chooseIntro')}</p>
        </div>
        {offered.length === 0 ? <EmptyState title={t('reports.noForms')}><p>{t('reports.noFormsHint')}</p></EmptyState> : (
          <ul className="grid gap-3 sm:grid-cols-2" data-testid="form-chooser">
            {offered.map((f) => {
              const title = labelOf(locale, f.title_en, f.title_te);
              const extra = [q.visit ? `&visit=${encodeURIComponent(q.visit)}` : '', q.task ? `&task=${encodeURIComponent(q.task)}` : ''].join('');
              return (
                <li key={f.form_key} className="card grid gap-2 p-4">
                  <div className="flex flex-wrap items-center gap-2">
                    <h2 className="font-semibold">{title}</h2>
                    {f.is_sample ? <span className="pill" data-tone="warn">{t('reports.sample')}</span> : null}
                  </div>
                  {f.description_en ? <p className="text-sm text-muted">{labelOf(locale, f.description_en, f.description_te)}</p> : null}
                  <p className="text-xs text-muted">{t('reports.version', { v: f.version })}</p>
                  <Link href={`${root}/reports/new?form=${encodeURIComponent(f.form_key)}${extra}`} className="btn btn-primary w-fit"
                    aria-label={t('reports.useLabel', { name: title })}>{t('reports.use')}</Link>
                </li>
              );
            })}
          </ul>
        )}
      </div>
    );
  }
  const today = todayIST();
  const place = await fieldPlaceProps(s.be, district, locale, null);
  const uuid = /^[0-9a-f-]{36}$/i;
  return (
    <div className="grid gap-5">
      <div>
        <p className="text-sm text-muted"><Link href={`${root}/reports/new`} className="link">{t('reports.otherForm')}</Link></p>
        <h1 className="text-2xl font-semibold">{labelOf(locale, form.title_en, form.title_te)}</h1>
        {form.is_sample ? <p className="mt-1"><span className="pill" data-tone="warn">{t('reports.sample')}</span></p> : null}
      </div>
      <ReportForm district={district} place={place} locale={locale} definition={form.definition} ifc={form.purpose === 'ifc_consolidated'}
        months={recentMonths(today).map((m) => ({ value: m, label: monthLabel(locale, m) }))}
        subjectTypes={SUBJECT_TYPES.map((x) => ({ value: x, label: t(`subject.types.${x}`) }))} cancelHref={root}
        values={{ id: null, rowVersion: null, formVersionId: form.version_id, month: monthOf(today), subject: { type: null, id: null, label: null },
          answers: {}, visitId: q.visit && uuid.test(q.visit) ? q.visit : null, taskId: q.task && uuid.test(q.task) ? q.task : null }} />
    </div>
  );
}
