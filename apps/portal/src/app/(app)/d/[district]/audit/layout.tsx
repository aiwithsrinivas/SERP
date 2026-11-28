import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';
import { requireAudit } from '@/server/audit';

/**
 * Audit log (DATABASE_DESIGN §11.1; PORTAL_SCREEN_INVENTORY "Platform Control → Audit explorer"). Opens with the manifest
 * permission (audit.event.read); which events a reader sees (one district, part of it, every district, platform events)
 * is decided by the database (audit.reader_mode).
 */
// helpKey: core.audit
export default async function AuditLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  await requireAudit(district);
  return (
    <SectionMessages section="audit">
      <div className="grid gap-5" data-help-key="core.audit">{children}</div>
    </SectionMessages>
  );
}
