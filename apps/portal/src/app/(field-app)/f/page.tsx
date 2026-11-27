import { forbidden, redirect } from 'next/navigation';
import { firstFieldDistrict } from '@/server/fieldapp';
import { requirePortalSession } from '@/server/session';

/** /f: the installed app's start page (manifest start_url): the first district where the user may use the field app. */
export default async function FieldStart() {
  const s = await requirePortalSession();
  const d = firstFieldDistrict(s);
  if (!d) forbidden();
  redirect(`/f/${d.code}`);
}
