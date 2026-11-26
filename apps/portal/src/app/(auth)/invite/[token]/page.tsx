import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { inviteTokenSchema } from '@serp/auth';
import type { InvitationPreview } from '@serp/db';
import { Notice } from '@/components/notice';
import { localName } from '@/lib/names';
import { getBackend } from '@/server/backend';
import { AcceptForm } from './accept-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('auth.invite'))('title'), referrer: 'no-referrer' };
}

async function loadPreview(token: string): Promise<{ preview: InvitationPreview | null; failed: boolean }> {
  if (!inviteTokenSchema.safeParse(token).success) return { preview: null, failed: false };
  try {
    const svc = await (await getBackend()).invitations();
    return { preview: await svc.preview(token), failed: false };
  } catch {
    return { preview: null, failed: true };
  }
}

// helpKey: auth.invitation (docs/kb/auth-sign-in.en.md §4)
export default async function InvitePage({ params }: { params: Promise<{ token: string }> }) {
  const { token } = await params;
  const t = await getTranslations('auth');
  const locale = await getLocale();
  const { preview, failed } = await loadPreview(token);

  let problem: string | null = null;
  if (failed) problem = t('invite.unavailable');
  else if (!preview) problem = t('invite.not_found');
  else if (preview.status === 'expired') problem = t('invite.expired');
  else if (preview.status !== 'pending') problem = t('invite.used');

  return (
    <section className="card grid gap-5 p-6" aria-labelledby="invite-title" data-help-key="auth.invitation">
      <h1 id="invite-title" className="text-2xl font-semibold">{t('invite.title')}</h1>
      {problem || !preview ? (
        <>
          <Notice tone="error">{problem}</Notice>
          <Link href="/login" className="link text-sm">{t('reset.back')}</Link>
        </>
      ) : (
        <>
          <p className="text-sm text-muted">{t('invite.intro')}</p>
          <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2 text-sm">
            <dt className="text-muted">{t('invite.district')}</dt>
            <dd>{localName(locale, preview.district_name_en, preview.district_name_te)}</dd>
            <dt className="text-muted">{t('invite.role')}</dt>
            <dd>{localName(locale, preview.role_name_en, preview.role_name_te)}</dd>
            <dt className="text-muted">{t('invite.scope')}</dt>
            <dd>{preview.scope_name_en ? localName(locale, preview.scope_name_en, preview.scope_name_te) : t('invite.wholeDistrict')}</dd>
            <dt className="text-muted">{t('invite.email')}</dt>
            <dd className="break-all">{preview.email}</dd>
          </dl>
          <AcceptForm token={token} defaultName={preview.full_name ?? ''} />
          <p className="text-xs text-muted">{t('invite.twoStepNote')}</p>
        </>
      )}
    </section>
  );
}
