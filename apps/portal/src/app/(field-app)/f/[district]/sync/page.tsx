import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { FaSent } from '@/components/fieldapp/fa-sent';
import { requireFieldApp } from '@/server/fieldapp';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('sent.title') };
}

/** Sent and waiting (MOBILE_ARCHITECTURE §6.2): the phone's outbox, last successful sync, Sync now, last syncs. */
export default async function FieldSync({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireFieldApp(district);
  const t = await getTranslations('fieldApp.sent');
  return (
    <>
      <div className="grid gap-1">
        <h1 className="fa-h1">{t('title')}</h1>
        <p className="fa-note">{t('intro')}</p>
      </div>
      <FaSent />
    </>
  );
}
