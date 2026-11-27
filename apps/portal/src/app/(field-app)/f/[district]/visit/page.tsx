import type { Metadata } from 'next';
import { getLocale, getTranslations } from 'next-intl/server';
import { FaVisitForm } from '@/components/fieldapp/fa-visit-form';
import { phonePlaces, phoneSubjects, phoneTasks, requireFieldApp } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('visit.title') };
}

/**
 * Record a visit (offline-capable; MOBILE_ARCHITECTURE §6): the user's places (from their assignments) and the subjects they
 * can read are rendered into the page, which the service worker keeps. The visit goes into the outbox and is sent through
 * POST /f/api/sync to portal.field_save_visit (idempotent on client_uuid). Location only with consent (OPEN_DECISIONS #244).
 * The page does not read the query string on the server (the service worker keeps one copy per path); `?task=` is read on
 * the phone.
 */
// helpKey: fieldapp.app
export default async function FieldVisit({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, locale] = await Promise.all([getTranslations('fieldApp.visit'), getLocale()]);
  const on = s.caps.kinds.field_visit;
  const [places, subjects, tasks] = on
    ? await Promise.all([phonePlaces(s, locale), phoneSubjects(s.be, district, locale), s.caps.modules.tasks ? phoneTasks(s.be, district, locale) : []])
    : [[], [], []];
  return (
    <>
      <div className="grid gap-1">
        <h1 className="fa-h1">{t('title')}</h1>
        <p className="fa-note">{t('intro')}</p>
      </div>
      {on ? <FaVisitForm places={places} subjects={subjects} tasks={tasks} base={`/f/${district}`} />
        : <p className="fa-card" data-tone="warn">{t('notAvailable')}</p>}
    </>
  );
}
