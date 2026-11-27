import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { AnswersView } from '@/components/field/form-renderer';
import { EvidenceUpload, LinksForm, ReviewPanel } from '@/components/field/field-forms';
import { EvidenceList, FieldNotices, ReportStatusChip } from '@/components/field/field-view';
import { num } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { FIELD_PERMISSIONS, fileSize, labelOf, periodLabel, whereLine } from '@/lib/field-view';
import { linkCandidates, listEvidence, oneReport, reportDetail, requireField, type FieldSession } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('record.title') };
}

/**
 * One report (MOBILE_ARCHITECTURE §6.1): header, the answers as the sender gave them, "You asked" after a return, evidence
 * thumbnails, the history; for a reviewer (field.report.verify, never the reporter) Accept / Return with a reason; for an
 * IFC report the CRP reports it pulls in and the figures summed from them (nothing typed twice).
 */
// helpKey: field.reports
export default async function ReportPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district, id } = await params;
  const s = await requireField(district);
  return <Suspense fallback={<LoadingBlock />}><Report s={s} district={district} id={id} done={(await searchParams).done} /></Suspense>;
}

async function Report({ s, district, id, done }: { s: FieldSession; district: string; id: string; done?: string }) {
  const [t, locale, r, d] = await Promise.all([getTranslations('field'), getLocale(), oneReport(s.be, district, id), reportDetail(s.be, district, id)]);
  if (!r || !d) notFound();
  const ifc = r.kind === 'ifc_consolidated';
  const editable = r.is_mine && (r.status === 'draft' || r.status === 'returned');
  const [evidence, candidates] = await Promise.all([
    listEvidence(s.be, district, null, r.id),
    ifc && editable ? linkCandidates(s.be, district, r.id) : Promise.resolve([]),
  ]);
  const root = `/d/${district}/field`;
  const title = labelOf(locale, r.form_title_en, r.form_title_te);
  const words = { yes: t('yes'), no: t('no') };
  return (
    <div className="grid gap-5">
      <FieldNotices done={done} />
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="text-sm text-muted"><Link href={r.is_mine ? `${root}/mine` : `${root}/reports`} className="link">{r.is_mine ? t('mine.title') : t('reports.title')}</Link></p>
          <h1 className="text-2xl font-semibold" data-testid="report-title">{title}</h1>
          <p className="mt-1 flex flex-wrap items-center gap-2 text-sm text-muted">
            <ReportStatusChip status={r.status} version={r.version} testId="report-status" />
            <span>{periodLabel(locale, r.period_start, r.period_end)}</span>
            <span>· {whereLine(locale, r)}</span>
            {r.is_sample ? <span className="pill" data-tone="warn">{t('reports.sample')}</span> : null}
          </p>
        </div>
        {editable ? (
          <Link href={`${root}/reports/${r.id}/edit`} className="btn btn-primary" data-testid="report-edit">
            {r.status === 'returned' ? t('record.fix') : t('record.continue')}
          </Link>
        ) : null}
      </div>

      {r.status === 'returned' && d.last_return_note ? (
        <Notice tone="warn"><span data-testid="you-asked">{t('record.returnedNote', { note: d.last_return_note })}</span></Notice>
      ) : null}
      {r.status === 'submitted' && r.version > 1 && d.last_return_note ? (
        <Notice tone="info">{t('record.youAsked', { note: d.last_return_note })}</Notice>
      ) : null}

      {r.can_review ? (
        <section className="card grid gap-3 p-4" aria-labelledby="review-title">
          <h2 id="review-title" className="font-semibold">{t('review.panel')}</h2>
          <p className="text-sm text-muted">{t('review.panelHint', { n: r.days_waiting ?? 0 })}</p>
          <ReviewPanel district={district} id={r.id} />
        </section>
      ) : r.status === 'submitted' && r.is_mine ? (
        <Notice tone="info">{t('record.waiting')}</Notice>
      ) : null}

      <section className="card grid gap-3 p-4" aria-labelledby="answers-title">
        <h2 id="answers-title" className="font-semibold">{t('record.answers', { v: r.version })}</h2>
        <AnswersView definition={d.definition} answers={d.answers} locale={locale} yes={words.yes} no={words.no} />
        <dl className="dl-grid text-sm">
          <div><dt>{t('fields.reporter')}</dt><dd>{r.is_mine ? t('record.you') : r.reporter_name ?? '—'}</dd></div>
          <div><dt>{t('fields.sent')}</dt><dd>{r.submitted_at ? formatDay(locale, r.submitted_at) : t('record.notSent')}</dd></div>
          <div><dt>{t('fields.formVersion')}</dt><dd>{t('reports.version', { v: d.form_version })}</dd></div>
          {r.reviewed_at ? <div><dt>{t('fields.reviewer')}</dt><dd>{r.reviewer_name ?? '—'} · {formatDay(locale, r.reviewed_at)}</dd></div> : null}
        </dl>
      </section>

      {ifc ? (
        <section className="card grid gap-3 p-4" aria-labelledby="ifc-title" data-testid="ifc-section">
          <h2 id="ifc-title" className="font-semibold">{t('ifc.title')}</h2>
          <p className="text-sm text-muted">{t('ifc.intro')}</p>
          {d.figures.length > 0 ? (
            <ScrollRegion label={t('ifc.figures')}>
              <table className="data-table" data-testid="ifc-figures">
                <caption className="sr-only">{t('ifc.figures')}</caption>
                <thead><tr><th scope="col">{t('ifc.question')}</th><th scope="col">{t('ifc.total')}</th><th scope="col">{t('ifc.reports')}</th></tr></thead>
                <tbody>
                  {d.figures.map((f) => (
                    <tr key={`${f.form_key}.${f.key}`} data-key={f.key}>
                      <td>{labelOf(locale, f.label_en, f.label_te)}{f.type === 'yes_no' ? <span className="block text-xs text-muted">{t('ifc.yesCount')}</span> : null}</td>
                      <td className="tabular">{f.total === null ? '—' : `${f.unit_en === '₹' ? '₹' : ''}${num(locale, f.total)}`}</td>
                      <td className="tabular">{t('ifc.answeredOf', { answered: f.answered, n: f.reports })}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </ScrollRegion>
          ) : <p className="text-sm text-muted">{t('ifc.noFigures')}</p>}
          {d.links.length > 0 ? (
            <ul className="grid gap-1 text-sm" data-testid="ifc-links">
              {d.links.map((l) => (
                <li key={l.id}>{periodLabel(locale, l.period_start, l.period_end)} · {labelOf(locale, l.place_name_en, l.place_name_te)}{l.reporter_name ? ` · ${l.reporter_name}` : ''}</li>
              ))}
            </ul>
          ) : null}
          {editable ? (
            <LinksForm district={district} id={r.id} candidates={candidates.map((c) => ({
              id: c.id, linked: c.linked, label: `${labelOf(locale, c.form_title_en, c.form_title_te)} · ${labelOf(locale, c.place_name_en, c.place_name_te)}`,
              detail: `${periodLabel(locale, c.period_start, c.period_end)}${c.reporter_name ? ` · ${c.reporter_name}` : ''}`,
            }))} />
          ) : null}
        </section>
      ) : null}

      <section className="card grid gap-3 p-4" aria-labelledby="files-title">
        <h2 id="files-title" className="font-semibold">{t('evidence.title')}</h2>
        <EvidenceList district={district} rows={evidence} />
        {r.is_mine && r.status !== 'accepted' && s.permissions.has(FIELD_PERMISSIONS.evidenceCreate) ? (
          <EvidenceUpload district={district} visitId={null} reportId={r.id} maxBytes={s.overview.max_evidence_bytes}
            maxLabel={fileSize(s.overview.max_evidence_bytes, locale)} />
        ) : null}
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="history-title">
        <h2 id="history-title" className="font-semibold">{t('record.history')}</h2>
        <ol className="proj-timeline" data-testid="report-history">
          {d.events.map((e, i) => (
            <li key={`${e.occurred_at}-${i}`} className="proj-timeline-item" data-kind={e.kind}>
              <span className="font-medium">{t(`events.${e.kind}`, { v: e.version })}</span>
              <span className="text-xs text-muted">{formatDay(locale, e.occurred_at)} · {e.by_me ? t('record.you') : e.actor_name ?? '—'}</span>
              {e.note ? <span className="text-sm">“{e.note}”</span> : null}
            </li>
          ))}
        </ol>
        {d.versions.length > 1 ? (
          <details>
            <summary className="text-sm link">{t('record.earlier', { n: d.versions.length - 1 })}</summary>
            <div className="mt-3 grid gap-4">
              {d.versions.slice(1).map((v, i) => (
                <div key={v.submission_id} className="grid gap-2">
                  <h3 className="text-sm font-semibold">{t('record.versionN', { v: d.versions.length - 1 - i })}</h3>
                  <AnswersView definition={d.definition} answers={v.answers} locale={locale} yes={words.yes} no={words.no} testId={`answers-v${d.versions.length - 1 - i}`} />
                </div>
              ))}
            </div>
          </details>
        ) : null}
      </section>
    </div>
  );
}
