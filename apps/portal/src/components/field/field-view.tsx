import { getLocale, getTranslations } from 'next-intl/server';
import type { EvidenceRow, ReportRow, ReportStatus, VisitRow } from '@serp/db/field';
import { Notice } from '@/components/notice';
import { ColAction, ColCard } from '@/components/collection/parts';
import type { CollectionItem } from '@/components/collection/collection';
import { formatDay } from '@/lib/names';
import { fileSize, labelOf, monthLabel, periodLabel, statusTone, whereLine } from '@/lib/field-view';

export { monthLabel as monthTitle };

/** Report status chip (text always shown: WCAG 1.4.1). */
export async function ReportStatusChip({ status, version, testId }: { status: ReportStatus; version?: number; testId?: string }) {
  const t = await getTranslations('field');
  const label = status === 'submitted' && version && version > 1 ? t('status.resubmitted', { v: version }) : t(`status.${status}`);
  return <span className="pill" data-tone={statusTone(status)} data-status={status} data-testid={testId}>{label}</span>;
}

const DONE = ['saved', 'sent', 'accepted', 'returned', 'linked', 'file'] as const;

/** Outcome of the last step, from the query string (only known keys are shown). */
export async function FieldNotices({ done }: { done?: string }) {
  const t = await getTranslations('field.done');
  return done && (DONE as readonly string[]).includes(done) ? <Notice tone="ok">{t(done)}</Notice> : null;
}

/** Evidence files: thumbnails for photos (served by GET …/field/evidence/{id}), a link for PDFs, size and SHA-256. */
export async function EvidenceList({ district, rows }: { district: string; rows: EvidenceRow[] }) {
  const [t, locale] = await Promise.all([getTranslations('field.evidence'), getLocale()]);
  if (rows.length === 0) return <p className="text-sm text-muted" data-testid="evidence-empty">{t('none')}</p>;
  return (
    <ul className="fld-evidence" data-testid="evidence-list">
      {rows.map((e, i) => {
        const href = `/d/${district}/field/evidence/${e.id}`;
        const name = e.caption ?? t('fileN', { n: i + 1 });
        return (
          <li key={e.id} className="fld-evidence-item" data-testid="evidence-item">
            {e.stored_at === null ? (
              <span className="fld-thumb fld-thumb-wait">{t('waiting')}</span>
            ) : e.mime_type === 'application/pdf' ? (
              <a href={href} className="fld-thumb fld-thumb-pdf" target="_blank" rel="noopener">PDF<span className="sr-only"> {name}</span></a>
            ) : (
              <a href={href} className="fld-thumb" target="_blank" rel="noopener">
                <img src={href} alt={e.caption ? t('photoOf', { caption: e.caption }) : t('photoN', { n: i + 1 })} loading="lazy" width={120} height={90} />
              </a>
            )}
            <span className="text-sm font-medium">{name}</span>
            <span className="text-xs text-muted">{fileSize(e.bytes, locale)} · {formatDay(locale, e.created_at)}</span>
            <span className="text-xs text-muted break-all" title={e.sha256}>SHA-256 {e.sha256.slice(0, 12)}…</span>
          </li>
        );
      })}
    </ul>
  );
}

/** A report as a collection card + table row. */
export async function reportItem(district: string, r: ReportRow, opts: { showReporter: boolean }): Promise<CollectionItem> {
  const [t, locale] = await Promise.all([getTranslations('field'), getLocale()]);
  const href = `/d/${district}/field/reports/${r.id}`;
  const title = labelOf(locale, r.form_title_en, r.form_title_te);
  const where = whereLine(locale, r);
  const period = periodLabel(locale, r.period_start, r.period_end);
  const chip = <ReportStatusChip status={r.status} version={r.version} />;
  return {
    id: r.id,
    group: r.status,
    search: `${title} ${where} ${r.reporter_name ?? ''}`,
    sort: { period: r.period_start, waiting: r.days_waiting ?? -1, updated: r.updated_at },
    card: (
      <ColCard testId="report-card" data={{ status: r.status, kind: r.kind }} title={title} href={href} titleNote={period}
        tone={statusTone(r.status)} chips={chip}
        meta={<>
          <span>{where}</span>
          {opts.showReporter && r.reporter_name ? <span>{r.reporter_name}</span> : null}
        </>}
        footer={<>
          {r.status === 'submitted' && r.days_waiting !== null ? <span>{t('list.waiting', { n: r.days_waiting })}</span> : null}
          {r.overdue ? <span className="pill" data-tone="bad">{t('list.overdue')}</span> : null}
          {r.evidence_count > 0 ? <span>{t('list.files', { n: r.evidence_count })}</span> : null}
          {r.kind === 'ifc_consolidated' ? <span>{t('list.links', { n: r.links_count })}</span> : null}
        </>}
        actions={<ColAction href={href} label={t('list.openOf', { name: title })}>{t('list.open')}</ColAction>} />
    ),
    row: (
      <tr>
        <td><a href={href} className="link font-medium">{title}</a><span className="block text-xs text-muted">{period}</span></td>
        <td>{where}</td>
        {opts.showReporter ? <td>{r.reporter_name ?? '—'}</td> : null}
        <td>{chip}{r.overdue ? <span className="pill ml-1" data-tone="bad">{t('list.overdue')}</span> : null}</td>
        <td className="tabular">{r.submitted_at ? formatDay(locale, r.submitted_at) : '—'}</td>
      </tr>
    ),
  };
}

/** A visit as a collection card + table row. */
export async function visitItem(district: string, v: VisitRow, opts: { showVisitor: boolean }): Promise<CollectionItem> {
  const [t, locale] = await Promise.all([getTranslations('field'), getLocale()]);
  const href = `/d/${district}/field/visits/${v.id}`;
  const where = whereLine(locale, v);
  const purpose = t(`purpose.${v.purpose}`);
  return {
    id: v.id,
    group: v.visited_on.slice(0, 7),
    search: `${where} ${purpose} ${v.visitor_name ?? ''} ${v.notes ?? ''}`,
    sort: { date: v.visited_on },
    card: (
      <ColCard testId="visit-card" title={where || '—'} href={href} titleNote={formatDay(locale, v.visited_on)}
        chips={<span className="pill" data-tone="info">{purpose}</span>}
        meta={<>
          {opts.showVisitor && v.visitor_name ? <span>{v.visitor_name}</span> : null}
          {v.evidence_count > 0 ? <span>{t('list.files', { n: v.evidence_count })}</span> : null}
        </>}
        footer={v.notes ? <span className="line-clamp-2">{v.notes}</span> : undefined}
        actions={<ColAction href={href} label={t('list.openOf', { name: where })}>{t('list.open')}</ColAction>} />
    ),
    row: (
      <tr>
        <td><a href={href} className="link font-medium">{formatDay(locale, v.visited_on)}</a></td>
        <td>{where}</td>
        <td>{purpose}</td>
        {opts.showVisitor ? <td>{v.visitor_name ?? '—'}</td> : null}
        <td className="tabular">{v.evidence_count}</td>
      </tr>
    ),
  };
}

