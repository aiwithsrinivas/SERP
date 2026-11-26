'use server';

import { sidebarStateSchema } from '@serp/auth';
import { setSidebarState } from '@/server/data';
import { getPortalSession } from '@/server/session';

/** Remembers the sidebar state (expanded / rail) on the user's own preferences row. */
export async function setSidebarAction(state: string): Promise<void> {
  const parsed = sidebarStateSchema.safeParse(state);
  if (!parsed.success) return;
  const s = await getPortalSession();
  if (!s) return;
  await setSidebarState(s.be, parsed.data);
}
