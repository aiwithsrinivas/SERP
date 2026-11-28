import type { ReactNode } from 'react';
import { DemoDataBanner } from '@/components/demo-banner';
import { MaintenanceBanner } from '@/components/maintenance-banner';
import { AppShell } from '@/components/shell/app-shell';
import { requireDistrict } from '@/server/session';

/**
 * Every district-scoped screen (ADR-04 /d/{code}). The code must be one of the user's districts FOR THIS SESSION
 * (portal.my_context, aal2 rule applied), otherwise access denied (403) — URL tampering never reaches data,
 * and RLS would return nothing anyway.
 */
export default async function DistrictLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  return (
    <AppShell s={s}>
      <MaintenanceBanner be={s.be} district={s.district.code} />
      <DemoDataBanner be={s.be} district={s.district.code} />
      {children}
    </AppShell>
  );
}
