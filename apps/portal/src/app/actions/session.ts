'use server';

import { redirect } from 'next/navigation';
import { getBackend } from '@/server/backend';
import { clearActivity } from '@/server/session';

/** User-initiated sign-out (POST; server actions carry Next.js' origin check against CSRF). */
export async function signOutAction(): Promise<void> {
  const be = await getBackend();
  await be.auth.signOut();
  await clearActivity();
  redirect('/login?notice=signed_out');
}
