import { useTranslations } from 'next-intl';

export default function Loading() {
  const t = useTranslations('common');
  return (
    <main id="main" className="flex min-h-screen items-center justify-center" aria-busy="true">
      <p role="status" className="text-sm text-muted">{t('loading')}</p>
    </main>
  );
}
