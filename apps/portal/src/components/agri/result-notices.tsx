import { getTranslations } from 'next-intl/server';
import { Notice } from '@/components/notice';
import { agriErrorParam } from '@/lib/agri-forms';

/** The outcome of the last save or step, from the query string (only known keys are shown). */
export async function ResultNotices({ saved, done, error }: { saved?: string; done?: string; error?: string }) {
  const t = await getTranslations();
  const refused = agriErrorParam(error);
  return (
    <>
      {saved === '1' ? <Notice tone="ok">{t('chc.shared.saved')}</Notice> : null}
      {done === 'verified' ? <Notice tone="ok">{t('chc.shared.done.verified')}</Notice> : null}
      {done === 'removed' ? <Notice tone="ok">{t('chc.shared.done.removed')}</Notice> : null}
      {refused ? <Notice tone="error">{t(refused)}</Notice> : null}
    </>
  );
}
