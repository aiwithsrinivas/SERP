import Link from 'next/link';
import { getTranslations } from 'next-intl/server';

// Access-denied state (forbidden(): wrong district, missing permission, geography out of scope). RLS is the
// real boundary; this page only explains (HTTP 403).
export default async function Forbidden() {
  const t = await getTranslations('common');
  return (
    <main id="main" className="mx-auto flex min-h-screen max-w-xl flex-col justify-center gap-3 px-4">
      <h1 className="text-xl font-semibold text-fg">{t('accessDeniedTitle')}</h1>
      <p className="text-sm text-muted">{t('accessDeniedBody')}</p>
      <Link href="/" className="link text-sm">{t('accessDeniedBack')}</Link>
    </main>
  );
}
