import type { ReactNode } from 'react';
import { DevBanner } from '@/components/dev-banner';

/** Protected area: every page below calls requirePortalSession()/requireDistrict() on the server. */
export default function ProtectedLayout({ children }: { children: ReactNode }) {
  return (
    <>
      <DevBanner />
      {children}
    </>
  );
}
