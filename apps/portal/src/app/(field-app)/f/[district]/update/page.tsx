import type { Metadata } from 'next';
import { getLocale, getTranslations } from 'next-intl/server';
import { FaUpdateForm } from '@/components/fieldapp/fa-update-form';
import { requireFieldApp, workingSet } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('update.title') };
}

/**
 * Record an update (offline-capable): the user's own working set (projects and units they may read, no names of people)
 * is rendered into the page, which the service worker keeps for use without signal. The update goes into the phone's
 * outbox and is sent through POST /f/api/sync to portal.proj_record_event (idempotent on client_uuid).
 */
export default async function FieldUpdate({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, locale] = await Promise.all([getTranslations('fieldApp.update'), getLocale()]);
  const subjects = s.caps.kinds.proj_event ? await workingSet(s.be, district, locale) : [];
  return (
    <>
      <div className="grid gap-1">
        <h1 className="fa-h1">{t('title')}</h1>
        <p className="fa-note">{t('intro')}</p>
      </div>
      {s.caps.kinds.proj_event
        ? <FaUpdateForm subjects={subjects} base={`/f/${district}`} />
        : <p className="fa-card" data-tone="warn">{t('notAvailable')}</p>}
    </>
  );
}
