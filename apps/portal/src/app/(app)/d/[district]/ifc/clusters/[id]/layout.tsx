import type { ReactNode } from 'react';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { SectionNav } from '@/components/agri/section-nav';
import { TrustChip } from '@/components/agri/trust-chip';
import { placeName } from '@/lib/agri-view';
import { oneCluster, requireIfc } from '@/server/ifc';

/** A cluster's record: code, name, phase, trust and the record tabs. Not visible to the user (RLS) = 404. */
// helpKey: ifc.clusters
export default async function ClusterLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireIfc(district);
  const [t, tc, locale, c] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale(), oneCluster(s.be, district, id)]);
  if (!c) notFound();
  const base = `/d/${district}/ifc/clusters/${id}`;
  return (
    <div className="grid gap-5">
      <nav aria-label={tc('breadcrumb')} className="text-sm">
        <Link href={`/d/${district}/ifc/clusters`} className="link">{tc('backTo', { section: t('tabs.clusters') })}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{placeName(locale, c.name_en, c.name_te)}</h1>
        <span className="pill" data-tone="info">{c.cluster_code}</span>
        <span className="pill">{t(`vocab.phase.${c.phase}`)}</span>
        <TrustChip level={c.trust_level} label={tc(`shared.trust.${c.trust_level}`)} />
      </div>
      <SectionNav label={t('record.tabsLabel')} testId="record-tabs" items={[
        { href: base, label: t('record.tabs.overview'), exact: true },
        { href: `${base}/plan`, label: t('record.tabs.plan') },
        { href: `${base}/achievements`, label: t('record.tabs.achievements') },
        { href: `${base}/lsc`, label: t('record.tabs.lsc') },
        { href: `${base}/history`, label: t('record.tabs.history') },
      ]} />
      {children}
    </div>
  );
}
