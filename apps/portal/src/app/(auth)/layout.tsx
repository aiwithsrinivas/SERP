import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { DevBanner } from '@/components/dev-banner';

/** Public auth pages (no shell): sign-in, two-step verification, reset, invitation. */
export default async function AuthLayout({ children }: { children: ReactNode }) {
  const t = await getTranslations();
  return (
    <>
      <DevBanner />
      <main id="main" className="mx-auto flex min-h-[calc(100vh-30px)] w-full max-w-md flex-col justify-center gap-6 px-4 py-10">
        <div className="flex items-center gap-3">
          <span className="brand-mark" aria-hidden="true">{t('portal.brandMark')}</span>
          <div>
            <p className="font-bold">{t('portal.brand')}</p>
            <p className="text-xs text-muted">{t('auth.frameTitle')}</p>
          </div>
        </div>
        {children}
        <p className="text-xs text-muted">{t('auth.frameNote')}</p>
      </main>
    </>
  );
}
