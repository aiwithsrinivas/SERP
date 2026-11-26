import type { ReactNode } from 'react';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { SectionNav } from '@/components/agri/section-nav';
import { TrustChip } from '@/components/agri/trust-chip';
import { placeName } from '@/lib/agri-view';
import { oneCentre, requireChc } from '@/server/chc';

/** A centre's record: title, status and trust, and the record tabs. Not visible to the user (RLS) = 404. */
// helpKey: chc.centres
export default async function CentreLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireChc(district);
  const [t, locale, centre] = await Promise.all([getTranslations('chc'), getLocale(), oneCentre(s.be, district, id)]);
  if (!centre) notFound();
  const base = `/d/${district}/chc/centres/${id}`;
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm">
        <Link href={`/d/${district}/chc/centres`} className="link">{t('backTo', { section: t('tabs.centres') })}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{placeName(locale, centre.name_en, centre.name_te)}</h1>
        <span className="pill" data-tone={centre.status === 'operational' ? 'ok' : centre.status === 'proposed' ? 'info' : 'bad'}>
          {t(`vocab.status.${centre.status}`)}
        </span>
        <TrustChip level={centre.trust_level} label={t(`shared.trust.${centre.trust_level}`)} />
      </div>
      <SectionNav label={t('record.tabsLabel')} testId="record-tabs" items={[
        { href: base, label: t('record.tabs.overview'), exact: true },
        { href: `${base}/equipment`, label: t('record.tabs.equipment') },
        { href: `${base}/rates`, label: t('record.tabs.rates') },
        { href: `${base}/hires`, label: t('record.tabs.hires') },
        { href: `${base}/maintenance`, label: t('record.tabs.maintenance') },
        { href: `${base}/history`, label: t('record.tabs.history') },
      ]} />
      {children}
    </div>
  );
}
