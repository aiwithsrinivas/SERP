import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { RemoveButton, VerifyButton } from '@/components/agri/entry-actions';
import { AreaForm } from '@/components/agri/ifc-forms';
import { Kpi } from '@/components/agri/kpi';
import { LinkedInstitutionView } from '@/components/agri/linked-institution';
import { ResultNotices } from '@/components/agri/result-notices';
import { TrustChip } from '@/components/agri/trust-chip';
import { IFC_PERMISSIONS, canVerifyRow, institutionHref, linkedInstitution, num, percent, placeName } from '@/lib/agri-view';
import { permissionOf } from '@/lib/nav';
import { typeShorts } from '@/server/agri-links';
import { formatDay } from '@/lib/names';
import { mandalOptions } from '@/server/agri-places';
import { listAreas, oneCluster, requireIfc, type IfcSession } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('record.tabs.overview') };
}

/** Cluster overview: phase, primary mandal, households (counts with date and source), the linked FPO (Institution Registry record), trust, areas. */
// helpKey: ifc.clusters
export default async function ClusterOverviewPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  const s = await requireIfc(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Overview({ s, district, id, q }: { s: IfcSession; district: string; id: string; q: { saved?: string; done?: string; error?: string } }) {
  const [t, tc, locale, c, areas] = await Promise.all([
    getTranslations('ifc'), getTranslations('chc'), getLocale(), oneCluster(s.be, district, id), listAreas(s.be, district, id),
  ]);
  if (!c) notFound();
  const linked = linkedInstitution(locale, {
    id: c.linked_fpo_institution_id, name_en: c.linked_fpo_name_en, name_te: c.linked_fpo_name_te, type: c.linked_fpo_type,
    official_code: c.linked_fpo_official_code, status: c.linked_fpo_status,
  });
  const shorts = linked?.visible ? await typeShorts(s.be, locale) : new Map<string, string>();
  const href = institutionHref(district, linked, s.permissions.has(permissionOf('institutions.registry')));
  const base = `/d/${district}/ifc/clusters/${id}`;
  const canUpdate = s.permissions.has(IFC_PERMISSIONS.update);
  const mandals = canUpdate ? await mandalOptions(s.be, district, locale) : [];
  const name = placeName(locale, c.name_en, c.name_te);
  const dash = '—';
  return (
    <div className="grid gap-5">
      <ResultNotices saved={q.saved} done={q.done} error={q.error} />
      <div className="agri-kpi-grid">
        <Kpi label={t('cluster.fields.target')} value={num(locale, c.target_households)} />
        <Kpi label={t('cluster.fields.covered')} value={num(locale, c.covered_households)}
          sub={c.covered_as_of ? t('cluster.asOf', { date: formatDay(locale, c.covered_as_of) }) : undefined} />
        <Kpi label={t('lsc.fields.status')} value={t(`vocab.lscStatus.${c.lsc_status ?? 'not_started'}`)} />
        <Kpi label={t('overview.quarterProgress')} value={c.quarter_lines === 0 ? dash : percent(locale, c.quarter_progress)}
          sub={c.quarter_lines === 0 ? t('overview.noPlan') : t('overview.verifiedProgress', { pct: percent(locale, c.quarter_progress_verified) })} />
      </div>
      <section className="card grid gap-4 p-4" aria-labelledby="details-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="details-title" className="font-semibold">{t('record.details')}</h2>
          {canUpdate ? <Link href={`${base}/edit`} className="btn btn-ghost btn-sm">{t('record.edit')}</Link> : null}
        </div>
        <dl className="dl-grid" data-testid="cluster-details">
          <div><dt>{t('cluster.fields.code')}</dt><dd>{c.cluster_code}</dd></div>
          <div><dt>{t('cluster.fields.phase')}</dt><dd>{t(`vocab.phase.${c.phase}`)}</dd></div>
          <div><dt>{t('cluster.fields.mandal')}</dt><dd>{placeName(locale, c.mandal_name_en, c.mandal_name_te)}</dd></div>
          <div>
            <dt>{t('cluster.fields.fpo')}</dt>
            <dd>
              <LinkedInstitutionView linked={linked} href={href} testId="fpo-link"
                typeLabel={linked?.typeCode ? shorts.get(linked.typeCode) ?? linked.typeCode : null}
                statusLabel={linked?.status ? tc(`shared.link.status.${linked.status}`) : null}
                labels={{ notLinked: tc('shared.notLinked'), notVisible: tc('shared.link.notVisible'), openLabel: tc('shared.link.openLabel', { name: linked?.name ?? '' }) }} />
            </dd>
          </div>
          <div><dt>{t('cluster.fields.coveredSource')}</dt><dd>{c.covered_source ?? dash}</dd></div>
          <div><dt>{t('cluster.fields.anchor')}</dt><dd className="text-muted">{t('cluster.anchorLater')}</dd></div>
          <div><dt>{t('cluster.fields.notes')}</dt><dd className="whitespace-pre-line">{c.notes ?? dash}</dd></div>
        </dl>
        {!c.linked_fpo_institution_id ? <Notice tone="info">{tc('shared.notLinkedHint')}</Notice> : null}
      </section>
      <section className="card grid gap-3 p-4" aria-labelledby="trust-title">
        <h2 id="trust-title" className="font-semibold">{tc('shared.trustLabel')}</h2>
        <div className="flex flex-wrap items-center gap-3">
          <TrustChip level={c.trust_level} label={tc(`shared.trust.${c.trust_level}`)} />
          <p className="text-sm text-muted">
            {c.trust_level === 'verified' && c.verified_at
              ? tc('shared.verifiedBy', { date: formatDay(locale, c.verified_at), name: c.verified_by_name ?? tc('shared.history.someone') })
              : tc('shared.reportedBy', { date: formatDay(locale, c.updated_at), name: c.updated_by_name ?? tc('shared.history.someone') })}
          </p>
        </div>
        {canVerifyRow(s.permissions, IFC_PERMISSIONS.verify, c)
          ? <VerifyButton module="ifc" district={district} itemType="cluster" id={c.id} back={base} title={name} compact={false} />
          : c.trust_level === 'reported' && c.last_changed_by_me && s.permissions.has(IFC_PERMISSIONS.verify)
            ? <p className="text-sm text-muted">{tc('shared.ownEntry')}</p> : null}
      </section>
      <section className="card grid gap-4 p-4" aria-labelledby="areas-title">
        <div>
          <h2 id="areas-title" className="font-semibold">{t('areas.title')}</h2>
          <p className="text-sm text-muted">{t('areas.intro', { mandal: placeName(locale, c.mandal_name_en, c.mandal_name_te) })}</p>
        </div>
        {areas.length === 0 ? <EmptyState title={t('areas.empty')} /> : (
          <ul className="grid gap-2" data-testid="area-list">
            {areas.map((a) => {
              const label = `${placeName(locale, a.name_en, a.name_te)}${a.level === 'village' && a.parent_name_en ? ` (${placeName(locale, a.parent_name_en, a.parent_name_te)})` : ''}`;
              return (
                <li key={a.id} className="flex flex-wrap items-center justify-between gap-2 border-b border-border-subtle pb-2 last:border-b-0">
                  <span className="text-sm"><span className="font-medium">{label}</span> <span className="text-muted">· {t(`areas.level.${a.level === 'village' ? 'village' : 'mandal'}`)}</span></span>
                  {canUpdate ? <RemoveButton module="ifc" district={district} itemType="area" id={a.id} back={base} title={label} /> : null}
                </li>
              );
            })}
          </ul>
        )}
        {canUpdate ? <AreaForm district={district} clusterId={c.id} mandals={mandals} /> : null}
      </section>
    </div>
  );
}
