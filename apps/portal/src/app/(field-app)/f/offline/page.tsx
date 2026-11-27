import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { FaReload } from '@/components/fieldapp/fa-reload';
import '@/components/fieldapp/fieldapp.css';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('offline.title'), robots: { index: false, follow: false } };
}

/**
 * Offline fallback of the field app (cached by the service worker at install): shown when a field app page is opened
 * without signal and no copy of it is on the phone. No session, no data.
 */
export default async function FieldOffline() {
  const t = await getTranslations('fieldApp.offline');
  return (
    <div className="fa-app" data-theme="light">
      <main id="main" className="fa-main">
        <h1 className="fa-h1">{t('title')}</h1>
        <p className="fa-lead">{t('body')}</p>
        <div className="fa-actions">
          <FaReload label={t('retry')} />
          <a className="fa-btn" href="/f">{t('home')}</a>
        </div>
      </main>
    </div>
  );
}
