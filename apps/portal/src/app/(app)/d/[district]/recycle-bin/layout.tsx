import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';
import { requireRecycleBin } from '@/server/audit';

/**
 * Recycle bin (DATABASE_DESIGN §11.2; PORTAL_SCREEN_INVENTORY "Platform Control → Recycle bin"). Opens with the manifest
 * permission (core.recycle.restore); which rows are listed is each table's own RLS, who may restore which row and who may
 * delete permanently is decided by the database.
 */
// helpKey: core.recycle_bin
export default async function RecycleBinLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireRecycleBin(district);
  return (
    <SectionMessages section="recycleBin">
      <div className="grid gap-5" data-help-key="core.recycle_bin">{children}</div>
    </SectionMessages>
  );
}
