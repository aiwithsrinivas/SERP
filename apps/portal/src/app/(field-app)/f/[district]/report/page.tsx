import type { Metadata } from 'next';
import { getLocale, getTranslations } from 'next-intl/server';
import { monthBounds } from '@serp/db/field';
import { FaReportForm } from '@/components/fieldapp/fa-report-form';
import { monthLabel, recentMonths } from '@/lib/field-view';
import type { MonthOption } from '@/lib/fieldapp/field-options';
import { istToday } from '@/lib/fieldapp/status';
import { phoneForms, phonePlaces, phoneTasks, requireFieldApp } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('report.title') };
}

/**
 * Send a report (offline-capable; MOBILE_ARCHITECTURE §6, §6.1): the published field-report forms the user may send, their
 * places and recent months are rendered into the page (kept by the service worker). The form is the field slice's
 * FormRenderer with layout="steps". The report goes into the outbox and is sent to portal.field_save_report (p_submit,
 * idempotent on client_uuid); with `?task=` (read on the phone) it carries the task id and closes that form task.
 */
// helpKey: fieldapp.app
export default async function FieldReport({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, locale] = await Promise.all([getTranslations('fieldApp.report'), getLocale()]);
  const on = s.caps.kinds.field_report;
  const [forms, places, tasks] = on
    ? await Promise.all([phoneForms(s.be, district, locale), phonePlaces(s, locale), s.caps.modules.tasks ? phoneTasks(s.be, district, locale) : []])
    : [[], [], []];
  const months: MonthOption[] = recentMonths(istToday(Date.now()), 3).map((m) => {
    const b = monthBounds(m)!;
    return { value: m, label: monthLabel(locale, m), start: b.start, end: b.end };
  });
  return (
    <>
      <div className="grid gap-1">
        <h1 className="fa-h1">{t('title')}</h1>
        <p className="fa-note">{t('intro')}</p>
      </div>
      {on ? <FaReportForm forms={forms} places={places} months={months} tasks={tasks.filter((x) => x.formKey)} base={`/f/${district}`} />
        : <p className="fa-card" data-tone="warn">{t('notAvailable')}</p>}
    </>
  );
}
