import { forbidden, redirect } from 'next/navigation';
import { permissionOf } from '@/lib/nav';
import { requireDistrict } from '@/server/session';

/** "Open the field app" (sidebar, fieldapp.use): the installable field app of this district lives at /f/{district}. */
// helpKey: fieldapp.app
export default async function OpenFieldApp({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('fieldapp.open'))) forbidden();
  redirect(`/f/${district}`);
}
