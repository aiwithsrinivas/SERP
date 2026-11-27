import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { EvidenceUpload } from '@/components/field/field-forms';
import { EvidenceList, FieldNotices } from '@/components/field/field-view';
import { formatDay } from '@/lib/names';
import { FIELD_PERMISSIONS, fileSize, labelOf, whereLine } from '@/lib/field-view';
import { listEvidence, listVisits, requireField, type FieldSession } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('visits.record') };
}

/** One visit: where, when, purpose, notes, location (only when consented), evidence; the visitor corrects it and adds files. */
// helpKey: field.reports
export default async function VisitPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district, id } = await params;
  const s = await requireField(district);
  return <Suspense fallback={<LoadingBlock />}><Visit s={s} district={district} id={id} done={(await searchParams).done} /></Suspense>;
}

async function Visit({ s, district, id, done }: { s: FieldSession; district: string; id: string; done?: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('field'), getLocale(), listVisits(s.be, district, id)]);
  const v = rows[0];
  if (!v) notFound();
  const evidence = await listEvidence(s.be, district, v.id, null);
  const root = `/d/${district}/field`;
  const where = whereLine(locale, v);
  return (
    <div className="grid gap-5">
      <FieldNotices done={done} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="text-sm text-muted"><Link href={`${root}/visits`} className="link">{t('visits.title')}</Link></p>
          <h1 className="text-2xl font-semibold" data-testid="visit-title">{where || t('visits.record')}</h1>
          <p className="mt-1 text-sm text-muted">{formatDay(locale, v.visited_on)} · {t(`purpose.${v.purpose}`)}</p>
        </div>
        {v.is_mine ? <Link href={`${root}/visits/${v.id}/edit`} className="btn btn-ghost">{t('visits.edit')}</Link> : null}
      </div>
      <section className="card grid gap-3 p-4" aria-labelledby="visit-details">
        <h2 id="visit-details" className="font-semibold">{t('record.details')}</h2>
        <dl className="dl-grid" data-testid="visit-details">
          <div><dt>{t('fields.visitedOn')}</dt><dd>{formatDay(locale, v.visited_on)}</dd></div>
          <div><dt>{t('fields.purpose')}</dt><dd>{t(`purpose.${v.purpose}`)}</dd></div>
          <div><dt>{t('fields.place')}</dt><dd>{labelOf(locale, v.place_name_en, v.place_name_te) || '—'}</dd></div>
          {v.subject_type ? (
            <div><dt>{t(`subject.types.${v.subject_type}`)}</dt><dd>{v.subject_name_en ? labelOf(locale, v.subject_name_en, v.subject_name_te) : t('subject.hidden')}</dd></div>
          ) : null}
          <div><dt>{t('fields.visitor')}</dt><dd>{v.is_mine ? t('record.you') : v.visitor_name ?? '—'}</dd></div>
          <div><dt>{t('fields.location')}</dt><dd>{v.location_precision === 'none' ? t('record.noLocation') : t(`record.location.${v.location_precision}`)}</dd></div>
          <div><dt>{t('fields.notes')}</dt><dd className="whitespace-pre-line" data-testid="visit-notes">{v.notes ?? '—'}</dd></div>
        </dl>
      </section>
      <section className="card grid gap-3 p-4" aria-labelledby="visit-files">
        <h2 id="visit-files" className="font-semibold">{t('evidence.title')}</h2>
        <EvidenceList district={district} rows={evidence} />
        {v.is_mine && s.permissions.has(FIELD_PERMISSIONS.evidenceCreate) ? (
          <EvidenceUpload district={district} visitId={v.id} reportId={null} maxBytes={s.overview.max_evidence_bytes}
            maxLabel={fileSize(s.overview.max_evidence_bytes, locale)} />
        ) : null}
      </section>
    </div>
  );
}
