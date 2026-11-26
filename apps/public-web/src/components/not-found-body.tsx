'use client';

import { useTranslations } from 'next-intl';
import { usePathname } from 'next/navigation';
import { homeFromPathname } from '@/lib/site-routing';

/** The 404 page knows only the public URL, so its home link is the locale root (district home or the site list). */
export function NotFoundBody() {
  const t = useTranslations('site.notFound');
  const pathname = usePathname();
  return (
    <div className="pd pd-plain">
      <main id="pd-main" className="wrap plain-main">
        <p className="plain-code" aria-hidden="true">404</p>
        <h1>{t('title')}</h1>
        <p>{t('body')}</p>
        <a className="pd-btn btn-forest" href={homeFromPathname(pathname ?? '/')}>{t('home')}</a>
      </main>
    </div>
  );
}
