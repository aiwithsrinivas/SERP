import type { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { ResetForms } from './reset-forms';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('auth.reset'))('title') };
}

// The reset link carries ?token= (local stand-in) or ?code= (Supabase Auth PKCE). Values are validated by Zod
// in the server action; here they are only passed through as hidden fields.
const LINK = /^[A-Za-z0-9_-]{6,200}$/;

// helpKey: auth.sign-in (docs/kb/auth-sign-in.en.md §3)
export default async function ResetPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const p = await searchParams;
  const t = await getTranslations('auth.reset');
  const token = typeof p.token === 'string' && LINK.test(p.token) ? p.token : null;
  const code = typeof p.code === 'string' && LINK.test(p.code) ? p.code : null;
  const setting = Boolean(token || code);
  return (
    <section className="card grid gap-5 p-6" aria-labelledby="reset-title" data-help-key="auth.sign-in">
      <h1 id="reset-title" className="text-2xl font-semibold">{setting ? t('newTitle') : t('title')}</h1>
      <ResetForms token={token} code={code} />
      <Link href="/login" className="link text-sm">{t('back')}</Link>
    </section>
  );
}
