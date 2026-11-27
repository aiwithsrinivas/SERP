import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { SectionMessages } from '@/components/client-messages';
import { DevBanner } from '@/components/dev-banner';
import { FieldAppProvider } from '@/components/fieldapp/fa-provider';
import { FaStatusBar, FaTabs } from '@/components/fieldapp/fa-ui';
import { localName } from '@/lib/names';
import { requireFieldApp } from '@/server/fieldapp';
import '@/components/fieldapp/fieldapp.css';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('fieldApp');
  return {
    title: t('title'),
    manifest: '/f/manifest.webmanifest',
    appleWebApp: { capable: true, title: t('manifest.shortName'), statusBarStyle: 'default' },
    icons: { apple: '/fa-icons/apple-touch-icon.png' },
  };
}

export const viewport: Viewport = { themeColor: '#15803d', width: 'device-width', initialScale: 1 };

/**
 * The installable field app (MOBILE_ARCHITECTURE §1 step A, §6; ADR-09): same origin, session and RLS as the portal, no new
 * sign-in. Needs fieldapp.use in this district (else 403). A light, mobile-first shell with the sync status on top and four
 * tabs; the outbox lives on the phone (FieldAppProvider) and pages are kept by the service worker for use without signal.
 */
// helpKey: fieldapp.app
export default async function FieldAppLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireFieldApp(district);
  const [t, locale] = await Promise.all([getTranslations(), getLocale()]);
  const base = `/f/${district}`;
  return (
    <SectionMessages section="fieldApp">
      <DevBanner />
      <FieldAppProvider userId={s.caps.userId} district={district} staleHours={s.caps.staleHours}
        warm={[base, `${base}/update`, `${base}/visit`, `${base}/report`, `${base}/sync`, `${base}/settings`]}>
        <div className="fa-app" data-theme="light" data-help-key="fieldapp.app">
          <header className="fa-top">
            <span className="fa-mark" aria-hidden="true">{t('portal.brandMark')}</span>
            <span className="fa-top-title">
              {t('fieldApp.title')}
              <small>{localName(locale, s.district.name_en, s.district.name_te)}</small>
            </span>
            <FaStatusBar />
          </header>
          <main id="main" className="fa-main">{children}</main>
          <FaTabs base={base} />
        </div>
      </FieldAppProvider>
    </SectionMessages>
  );
}
