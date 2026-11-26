import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { VerifyButton } from '@/components/agri/entry-actions';
import { Kpi } from '@/components/agri/kpi';
import { LinkedInstitutionView } from '@/components/agri/linked-institution';
import { ResultNotices } from '@/components/agri/result-notices';
import { TrustChip } from '@/components/agri/trust-chip';
import { CHC_PERMISSIONS, canVerifyRow, institutionHref, linkedInstitution, num, placeName, rupees } from '@/lib/agri-view';
import { permissionOf } from '@/lib/nav';
import { typeShorts } from '@/server/agri-links';
import { formatDay } from '@/lib/names';
import { oneCentre, requireChc, type ChcSession } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('record.tabs.overview') };
}

/** Centre overview: place, who runs it (kind and the linked Institution Registry record), committee, status, the figures of its registers, trust and Verify. */
// helpKey: chc.centres
export default async function CentreOverviewPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  const s = await requireChc(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Overview({ s, district, id, q }: { s: ChcSession; district: string; id: string; q: { saved?: string; done?: string; error?: string } }) {
  const [t, locale, c] = await Promise.all([getTranslations('chc'), getLocale(), oneCentre(s.be, district, id)]);
  if (!c) notFound();
  const linked = linkedInstitution(locale, {
    id: c.managed_by_institution_id, name_en: c.managed_by_name_en, name_te: c.managed_by_name_te, type: c.managed_by_type,
    official_code: c.managed_by_official_code, status: c.managed_by_status,
  });
  const shorts = linked?.visible ? await typeShorts(s.be, locale) : new Map<string, string>();
  const href = institutionHref(district, linked, s.permissions.has(permissionOf('institutions.registry')));
  const base = `/d/${district}/chc/centres/${id}`;
  const name = placeName(locale, c.name_en, c.name_te);
  const dash = '—';
  return (
    <div className="grid gap-5">
      <ResultNotices saved={q.saved} done={q.done} error={q.error} />
      <div className="agri-kpi-grid">
        <Kpi label={t('overview.working')} value={`${num(locale, c.equipment_working)} / ${num(locale, c.equipment_total)}`} />
        <Kpi label={t('centres.hiresMonth')} value={num(locale, c.hires_month)} />
        <Kpi label={t('overview.month')} value={rupees(locale, c.revenue_month)} />
        <Kpi label={t('overview.year')} value={rupees(locale, c.revenue_year)} />
      </div>
      <section className="card grid gap-4 p-4" aria-labelledby="details-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="details-title" className="font-semibold">{t('record.details')}</h2>
          {s.permissions.has(CHC_PERMISSIONS.update) ? <Link href={`${base}/edit`} className="btn btn-ghost btn-sm">{t('record.edit')}</Link> : null}
        </div>
        <dl className="dl-grid" data-testid="centre-details">
          <div><dt>{t('fields.mandal')}</dt><dd>{placeName(locale, c.mandal_name_en, c.mandal_name_te) || dash}</dd></div>
          <div><dt>{t('centre.fields.village')}</dt><dd>{c.place_level === 'village' ? placeName(locale, c.place_name_en, c.place_name_te) : t('record.wholeMandal')}</dd></div>
          <div>
            <dt>{t('centre.fields.managedBy')}</dt>
            <dd>
              {c.managed_by_kind ? t(`vocab.managedBy.${c.managed_by_kind}`) : dash}
              <span className="block text-xs text-muted">
                <LinkedInstitutionView linked={linked} href={href} testId="managed-by-link"
                  typeLabel={linked?.typeCode ? shorts.get(linked.typeCode) ?? linked.typeCode : null}
                  statusLabel={linked?.status ? t(`shared.link.status.${linked.status}`) : null}
                  labels={{ notLinked: t('shared.notLinked'), notVisible: t('shared.link.notVisible'), openLabel: t('shared.link.openLabel', { name: linked?.name ?? '' }) }} />
              </span>
            </dd>
          </div>
          <div><dt>{t('centre.fields.openedOn')}</dt><dd>{c.opened_on ? formatDay(locale, c.opened_on) : dash}</dd></div>
          <div><dt>{t('centre.fields.committeeFormedOn')}</dt><dd>{c.committee_formed_on ? formatDay(locale, c.committee_formed_on) : dash}</dd></div>
          <div><dt>{t('centre.fields.committeeSize')}</dt><dd className="tabular">{c.committee_size === null ? dash : num(locale, c.committee_size)}</dd></div>
          <div><dt>{t('centre.fields.committeeNote')}</dt><dd>{c.committee_note ?? dash}</dd></div>
          <div><dt>{t('centre.fields.notes')}</dt><dd className="whitespace-pre-line">{c.notes ?? dash}</dd></div>
        </dl>
        {!c.managed_by_institution_id ? <Notice tone="info">{t('shared.notLinkedHint')}</Notice> : null}
      </section>
      <section className="card grid gap-3 p-4" aria-labelledby="trust-title">
        <h2 id="trust-title" className="font-semibold">{t('shared.trustLabel')}</h2>
        <div className="flex flex-wrap items-center gap-3">
          <TrustChip level={c.trust_level} label={t(`shared.trust.${c.trust_level}`)} />
          <p className="text-sm text-muted">
            {c.trust_level === 'verified' && c.verified_at
              ? t('shared.verifiedBy', { date: formatDay(locale, c.verified_at), name: c.verified_by_name ?? t('shared.history.someone') })
              : t('shared.reportedBy', { date: formatDay(locale, c.updated_at), name: c.updated_by_name ?? t('shared.history.someone') })}
          </p>
        </div>
        {canVerifyRow(s.permissions, CHC_PERMISSIONS.verify, c)
          ? <VerifyButton module="chc" district={district} itemType="centre" id={c.id} back={base} title={name} compact={false} />
          : c.trust_level === 'reported' && c.last_changed_by_me && s.permissions.has(CHC_PERMISSIONS.verify)
            ? <p className="text-sm text-muted">{t('shared.ownEntry')}</p> : null}
      </section>
    </div>
  );
}
