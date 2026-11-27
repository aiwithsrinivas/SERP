import type { ReactNode } from 'react';
import { WebsiteNav } from '@/components/website/website-nav';
import { websiteTabs } from '@/lib/website-view';
import { requireWebsite } from '@/server/website';
import { SectionMessages } from '@/components/client-messages';

/**
 * Public Website Manager (PORTAL_SCREEN_INVENTORY #19, slice 1). Needs content.page.read in this district (else 403);
 * the tabs follow the user's permissions. The database decides every row and step (DATABASE_DESIGN §10.2).
 */
// helpKey: content.website
export default async function WebsiteLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return (
    <SectionMessages section="website">
      <div className="grid gap-5" data-help-key="content.website">
        <WebsiteNav district={district} tabs={websiteTabs(s.permissions, s.overview)} />
        {children}
      </div>
    </SectionMessages>
  );
}
