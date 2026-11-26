'use server';

import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import { localeSchema, safeNextPath } from '@serp/auth';
import { localeCookie } from '@serp/i18n';
import { secureCookies } from '@/server/config';
import { setMyLocale } from '@/server/data';
import { getPortalSession } from '@/server/session';

/** Language toggle (te / en): cookie for every page, and the profile when signed in (DESIGN_DIRECTION §5.4). */
export async function setLocaleAction(formData: FormData): Promise<void> {
  const locale = localeSchema.safeParse(formData.get('locale'));
  if (!locale.success) return;
  (await cookies()).set(localeCookie, locale.data, { path: '/', sameSite: 'lax', secure: secureCookies(), maxAge: 60 * 60 * 24 * 365 });
  const s = await getPortalSession();
  if (s) {
    try {
      await setMyLocale(s.be, locale.data);
    } catch {
      // the cookie still applies; the profile is updated next time
    }
  }
  redirect(safeNextPath(formData.get('back')) ?? '/');
}
