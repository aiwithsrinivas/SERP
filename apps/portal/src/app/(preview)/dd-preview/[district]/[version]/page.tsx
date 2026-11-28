import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { DistrictOverviewBody } from '@/components/dashboard/overview';
import { dashboardHome } from '@/server/dashboard';
import { designPreview, requireDesigner } from '@/server/dashboard-design';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboardDesigner'))('preview.pageTitle') };
}

/**
 * Live preview of a layout version (DATABASE_DESIGN §14.1.5), drawn exactly like the district home with the district's
 * real figures, without the portal shell, inside the designer's frame (desktop or phone width; this path alone may be
 * framed by the portal itself: X-Frame-Options SAMEORIGIN in next.config). Same session, district check and designer
 * permission as the designer; the database returns the version only to a designer (drafts) or a member (published).
 * The preview shows what readers see: no Update or Set target actions.
 */
// helpKey: dashboard.designer
export default async function PreviewPage({ params, searchParams }: {
  params: Promise<{ district: string; version: string }>; searchParams: Promise<{ tab?: string; sort?: string }>;
}) {
  const { district, version } = await params;
  const s = await requireDesigner(district);
  if (!uuidSchema.safeParse(version).success) notFound();
  const [preview, home] = await Promise.all([designPreview(s.be, district, version), dashboardHome(s.be, district)]);
  if (!preview || !home || preview.template !== 'district_overview') notFound();
  return (
    <main id="main" className="dd-preview-page">
      <DistrictOverviewBody s={s} district={district} districtName_en={home.district.name_en} districtName_te={home.district.name_te}
        dashboard={preview} can={{ figures_read: false, figures_create: false }} search={await searchParams} preview />
    </main>
  );
}
