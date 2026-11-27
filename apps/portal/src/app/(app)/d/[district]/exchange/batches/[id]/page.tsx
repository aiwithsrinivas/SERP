import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ROW_ACTIONS, actionCounts, mappedHeader, resultCounts, type ImportBatch, type ImportRow, type ImportTemplate } from '@serp/db/exchange';
import { BatchStepButton, DecideButton, MapForm, RollbackForm } from '@/components/exchange/exchange-forms';
import { EmptyState } from '@/components/empty-state';
import { Notice } from '@/components/notice';
import { formatDay, localName } from '@/lib/names';
import { suggestMapping } from '@/lib/exchange-file';
import { errorParam, rowErrorKey, rowFilter } from '@/lib/exchange-forms';
import { BATCH_TONE, STEPS, currentStep, formatBytes, rowsToWrite, templateName } from '@/lib/exchange-view';
import { batchRows, listBatches, listTemplates, requireExchange, type ExchangeSession } from '@/server/exchange';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('exchange'))('batch.title') };
}

type Q = Record<string, string | string[] | undefined>;

/** Where a target record opens in the portal (module screens register their path here). */
const TARGET_PATH: Record<string, (district: string, id: string) => string> = {
  'inst.institutions': (district, id) => `/d/${district}/institutions/${id}`,
  'chc.centres': (district, id) => `/d/${district}/chc/centres/${id}`,
  'ifc.clusters': (district, id) => `/d/${district}/ifc/clusters/${id}`,
  'proj.units': (district, id) => `/d/${district}/entrepreneurs/${id}`,
  'proj.aggregate_reports': (district, id) => `/d/${district}/figures/${id}`,
};

/** What a staged row is called on the page: its name, else the label the target's stage function wrote, else the match. */
function rowName(r: ImportRow): string {
  const v = r.mapped.name_en ?? r.mapped._label ?? r.match_label;
  return typeof v === 'string' ? v : '';
}

const DONE = ['validated', 'decided', 'skipped_all', 'committed', 'rolled_back', 'discarded'] as const;

/**
 * One batch, driven by its status: Map (uploaded) -> Review with conflicts, errors and decisions (validated) -> Result and
 * rollback (committed) -> summary (rolled back, discarded). Every step is decided again in the database.
 */
// helpKey: exchange.centre
export default async function BatchPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<Q> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireExchange(district);
  const [batches, templates, q] = await Promise.all([listBatches(s.be, district, id), listTemplates(s.be, district), searchParams]);
  const batch = batches[0];
  if (!batch) notFound();
  const template = templates.find((x) => x.code === batch.template_code);
  if (!template) notFound();
  return <Batch s={s} district={district} batch={batch} template={template} q={q} />;
}

async function Batch({ s, district, batch, template, q }: { s: ExchangeSession; district: string; batch: ImportBatch; template: ImportTemplate; q: Q }) {
  const [t, tr, locale] = await Promise.all([getTranslations('exchange'), getTranslations(), getLocale()]);
  const root = `/d/${district}/exchange`;
  const step = currentStep(batch.status);
  const refused = errorParam(q.error);
  const done = typeof q.done === 'string' && (DONE as readonly string[]).includes(q.done) ? q.done : null;
  return (
    <div className="grid gap-5">
      <nav aria-label="breadcrumb" className="text-sm"><Link href={root} className="link">{t('batch.back')}</Link></nav>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="grid gap-1">
          <div className="flex flex-wrap items-center gap-2">
            <h1 className="break-all text-2xl font-semibold">{batch.file_name}</h1>
            <span className="pill" data-tone={BATCH_TONE[batch.status]} data-batch-status={batch.status}>{t(`status.${batch.status}`)}</span>
          </div>
          <p className="text-sm text-muted">
            {templateName(batch, locale)} · {localName(locale, batch.source_name_en, batch.source_name_te)} · {t('batch.rows', { count: batch.row_count })}
            {' · '}{formatBytes(batch.file_bytes, locale)}{batch.sheet_name ? ` · ${t('batch.sheet', { name: batch.sheet_name })}` : ''}
          </p>
          <p className="text-xs text-muted">
            {t('batch.uploadedBy', { name: batch.created_by_name ?? t('batch.someone'), date: formatDay(locale, batch.created_at) })}
            {' · '}<span className="break-all">{t('batch.sha', { sha: batch.file_sha256.slice(0, 16) })}</span>
          </p>
        </div>
      </div>

      <ol className="steps" aria-label={t('steps.label')} data-testid="steps">
        {STEPS.map((st) => {
          const index = STEPS.indexOf(st);
          const cur = STEPS.indexOf(step);
          const state = batch.status === 'committed' || batch.status === 'rolled_back' ? 'done' : index < cur ? 'done' : index === cur ? 'current' : 'todo';
          return (
            <li key={st} data-state={state} aria-current={state === 'current' ? 'step' : undefined}>
              <span className="step-n" aria-hidden="true">{index + 1}</span>
              {t(`steps.${st}`)}
              {state === 'done' ? <span className="sr-only"> ({t('steps.done')})</span> : null}
            </li>
          );
        })}
      </ol>

      {done ? <Notice tone="ok">{t(`done.${done}`)}</Notice> : null}
      {refused ? <Notice tone="error">{tr(refused)}</Notice> : null}

      {batch.status === 'uploaded' ? <MapStep s={s} district={district} batch={batch} template={template} /> : null}
      {batch.status === 'validated' ? <ReviewStep s={s} district={district} batch={batch} template={template} show={rowFilter(q.show)} /> : null}
      {batch.status === 'committed' || batch.status === 'rolled_back' ? <ResultStep s={s} district={district} batch={batch} template={template} /> : null}
      {batch.status === 'discarded' ? (
        <Notice tone="info">{t('result.discarded', { date: formatDay(locale, batch.discarded_at) })}</Notice>
      ) : null}
    </div>
  );
}

function columnLabel(template: ImportTemplate, locale: string, key: string): string {
  const c = template.columns.find((x) => x.key === key);
  return c ? (locale === 'te' && c.label_te) || c.label_en : key;
}

async function MapStep({ s, district, batch, template, embedded = false }: {
  s: ExchangeSession; district: string; batch: ImportBatch; template: ImportTemplate; embedded?: boolean;
}) {
  const [t, locale, rows] = await Promise.all([getTranslations('exchange'), getLocale(), batchRows(s.be, district, batch.id, null, 50)]);
  const stored = Object.keys(batch.mapping).length > 0;
  const suggested: Record<string, string | null> = stored
    ? Object.fromEntries(Object.entries(batch.mapping).map(([k, v]) => [k, mappedHeader(v)]))
    : suggestMapping(template.columns, batch.headers);
  const fixedOf = (key: string): string | null => { const v = batch.mapping[key]; return v && typeof v === 'object' ? v.value : null; };
  const samples: Record<string, string[]> = {};
  for (const h of batch.headers) {
    const vals = [...new Set(rows.map((r) => r.raw[h]).filter((v): v is string => typeof v === 'string' && v !== ''))];
    samples[h] = vals.slice(0, 3);
  }
  return (
    <>
      <section className="card grid gap-3 p-4" aria-labelledby={embedded ? 'remap-title' : 'map-title'}>
        <div>
          <h2 id={embedded ? 'remap-title' : 'map-title'} className="font-semibold">{t('map.title')}</h2>
          <p className="text-sm text-muted">{t('map.intro')}</p>
        </div>
        {s.overview.can.run ? (
          <MapForm district={district} batch={batch.id} headers={batch.headers} samples={samples}
            columns={template.columns.map((c) => ({
              key: c.key, label: (locale === 'te' && c.label_te) || c.label_en, help: (locale === 'te' && c.help_te) || c.help_en,
              required: c.required, suggested: suggested[c.key] ?? null, fixed: fixedOf(c.key),
            }))} />
        ) : <p className="text-sm">{t('map.noRun')}</p>}
      </section>
      {embedded ? null : <section className="card" aria-labelledby="preview-title">
        <h2 id="preview-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('preview.title')}</h2>
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="preview-title">
          <table className="data-table" data-testid="file-preview">
            <thead>
              <tr>
                <th scope="col">{t('review.rowNo')}</th>
                {batch.headers.map((h) => <th key={h} scope="col">{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {rows.slice(0, 5).map((r) => (
                <tr key={r.id}>
                  <td className="tabular">{r.row_no}</td>
                  {batch.headers.map((h) => <td key={h}>{typeof r.raw[h] === 'string' ? (r.raw[h] as string) : ''}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>}
      {s.overview.can.run && !embedded ? (
        <div className="flex flex-wrap items-center gap-3">
          <BatchStepButton district={district} batch={batch.id} step="discard" label={t('review.discard')} />
          <span className="text-xs text-muted">{t('review.discardHint')}</span>
        </div>
      ) : null}
    </>
  );
}

function Changes({ row, template, locale, t }: { row: ImportRow; template: ImportTemplate; locale: string; t: (k: string, v?: Record<string, string>) => string }) {
  if (row.changes.length === 0) return <span className="text-muted">—</span>;
  return (
    <ul className="grid gap-1 text-sm">
      {row.changes.map((c) => {
        const opaque = c.field === 'geo_unit_id' || c.field === 'parent_id' || c.field === 'trust_level';
        const label = opaque ? t(`review.fields.${c.field}`) : columnLabel(template, locale, c.field);
        return (
          <li key={c.field}>
            <span className="font-medium">{label}</span>:{' '}
            {opaque ? t(`review.opaque.${c.field}`) : <>{c.from ?? t('review.empty')} → <span className="font-medium">{c.to}</span></>}
            <span className="pill ml-1" data-tone={c.kind === 'replace' ? 'warn' : undefined}>{t(`review.changeKind.${c.kind}`)}</span>
          </li>
        );
      })}
    </ul>
  );
}

async function ReviewStep({ s, district, batch, template, show }: {
  s: ExchangeSession; district: string; batch: ImportBatch; template: ImportTemplate; show: ReturnType<typeof rowFilter>;
}) {
  const [t, locale] = await Promise.all([getTranslations('exchange'), getLocale()]);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const counts = actionCounts(batch.counts);
  const conflicts = counts.conflict > 0 ? await batchRows(s.be, district, batch.id, 'conflict', 5000) : [];
  const undecided = conflicts.filter((r) => r.decision === null).length;
  const decided = { update: conflicts.filter((r) => r.decision === 'update').length, insert: conflicts.filter((r) => r.decision === 'insert').length };
  const writes = rowsToWrite(batch.counts, decided);
  const selected = show ?? (undecided > 0 ? 'undecided' : counts.conflict > 0 ? 'conflict' : counts.error > 0 ? 'error' : 'insert');
  const rows = selected === 'conflict' || selected === 'undecided'
    ? conflicts.filter((r) => selected === 'conflict' || r.decision === null).slice(0, 200)
    : await batchRows(s.be, district, batch.id, selected, 200);
  const shown = selected === 'undecided' ? undecided : counts[selected];
  const root = `/d/${district}/exchange/batches/${batch.id}`;
  const secondPerson = batch.own_batch && writes > s.overview.limits.self_max_rows;
  const tt = (k: string, v?: Record<string, string>) => t(k, v);
  const name = (r: ImportRow) => rowName(r) || String(r.raw[mappedHeader(batch.mapping.name_en) ?? ''] ?? '');
  return (
    <>
      <section className="card grid gap-3 p-4" aria-labelledby="review-title">
        <div>
          <h2 id="review-title" className="font-semibold">{t('review.title')}</h2>
          <p className="text-sm text-muted">{t('review.intro')}</p>
        </div>
        <dl className="kpi-grid" data-testid="review-counts">
          {ROW_ACTIONS.map((a) => (
            <div key={a} className="card kpi" data-action={a}>
              <dt className="text-xs font-semibold uppercase tracking-wide text-muted">{t(`review.counts.${a}`)}</dt>
              <dd className="tabular text-xl font-semibold">{fmt.format(counts[a])}
                {a === 'conflict' && undecided > 0 ? <span className="block text-xs font-normal text-muted">{t('review.undecided', { count: undecided })}</span> : null}
              </dd>
            </div>
          ))}
        </dl>
        <nav aria-label={t('review.show')} className="subnav">
          {(['undecided', ...ROW_ACTIONS] as const).filter((a) => (a === 'undecided' ? undecided : counts[a]) > 0).map((a) => (
            <Link key={a} href={`${root}?show=${a}`} aria-current={selected === a ? 'page' : undefined}>
              {a === 'undecided' ? t('review.toDecide') : t(`review.counts.${a}`)} ({fmt.format(a === 'undecided' ? undecided : counts[a])})
            </Link>
          ))}
        </nav>
        {rows.length === 0 ? <EmptyState title={t('review.noRows')} /> : (
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="review-title">
            <table className="data-table" data-testid="review-table">
              <thead>
                <tr>
                  <th scope="col">{t('review.rowNo')}</th>
                  <th scope="col">{t('review.record')}</th>
                  <th scope="col">{selected === 'error' ? t('review.problems') : t('review.changes')}</th>
                  {selected === 'conflict' || selected === 'undecided' ? <th scope="col">{t('review.decision')}</th> : null}
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => (
                  <tr key={r.id} data-row={r.row_no}>
                    <td className="tabular">{r.row_no}</td>
                    <td className="min-w-48">
                      <span className="font-medium">{name(r) || '—'}</span>
                      {r.match_kind && r.match_kind !== 'none' ? (
                        <span className="block text-xs text-muted">
                          {t(`review.match.${r.match_kind}`)}{r.match_label ? `: ${r.match_label}` : ''}
                        </span>
                      ) : null}
                      {r.candidates.length > 0 ? (
                        <ul className="text-xs text-muted">{r.candidates.map((c) => <li key={c.id}>{c.label}</li>)}</ul>
                      ) : null}
                    </td>
                    <td>
                      {selected === 'error' ? (
                        <ul className="grid gap-1 text-sm">
                          {r.errors.map((e) => (
                            <li key={`${e.column}-${e.code}`}><span className="font-medium">{columnLabel(template, locale, e.column)}</span>: {t(rowErrorKey(e.code))}</li>
                          ))}
                        </ul>
                      ) : <Changes row={r} template={template} locale={locale} t={tt} />}
                    </td>
                    {selected === 'conflict' || selected === 'undecided' ? (
                      <td className="min-w-48">
                        {r.decision ? <p className="mb-1 text-sm font-medium" data-decision={r.decision}>{t(`review.decided.${r.decision}`)}</p> : null}
                        <div className="flex flex-wrap gap-2">
                          {r.match_kind === 'ambiguous'
                            ? <DecideButton district={district} batch={batch.id} row={r.id} decision="insert" label={t('review.decide.insert')}
                                ariaLabel={t('review.decideRow', { action: t('review.decide.insert'), row: String(r.row_no) })} />
                            : <DecideButton district={district} batch={batch.id} row={r.id} decision="update" label={t('review.decide.update')} primary
                                ariaLabel={t('review.decideRow', { action: t('review.decide.update'), row: String(r.row_no) })} />}
                          <DecideButton district={district} batch={batch.id} row={r.id} decision="skip" label={t('review.decide.skip')}
                            ariaLabel={t('review.decideRow', { action: t('review.decide.skip'), row: String(r.row_no) })} />
                          {r.decision ? <DecideButton district={district} batch={batch.id} row={r.id} decision="clear" label={t('review.decide.clear')}
                            ariaLabel={t('review.decideRow', { action: t('review.decide.clear'), row: String(r.row_no) })} /> : null}
                        </div>
                      </td>
                    ) : null}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {shown > rows.length ? <p className="text-xs text-muted">{t('review.moreRows', { shown: fmt.format(rows.length), total: fmt.format(shown) })}</p> : null}
        <p className="flex flex-wrap gap-3 text-sm">
          {counts.error + counts.conflict > 0 ? <a href={`${root}/problems`} className="link" download>{t('review.download')}</a> : null}
        </p>
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="commit-title">
        <h2 id="commit-title" className="font-semibold">{t('review.commitTitle')}</h2>
        {undecided > 0 && (s.overview.can.run || s.overview.can.commit) ? (
          <div className="flex flex-wrap items-center gap-3">
            <DecideButton district={district} batch={batch.id} row={null} decision="skip" label={t('review.skipAll')} />
          </div>
        ) : null}
        <p className="text-sm text-muted">{t('review.commitHint')}</p>
        {!s.overview.can.commit ? <Notice tone="info">{t('review.noCommit')}</Notice> : null}
        {undecided > 0 ? <Notice tone="warn">{t('review.commitBlocked')}</Notice> : null}
        {s.overview.can.commit && secondPerson ? <Notice tone="info">{t('review.secondPerson', { count: fmt.format(writes), limit: fmt.format(s.overview.limits.self_max_rows) })}</Notice> : null}
        <div className="flex flex-wrap items-start gap-3">
          {s.overview.can.commit ? (
            <BatchStepButton district={district} batch={batch.id} step="commit" label={t('review.commit', { count: writes })}
              disabled={undecided > 0 || secondPerson || writes === 0} />
          ) : null}
          {s.overview.can.run ? <BatchStepButton district={district} batch={batch.id} step="discard" label={t('review.discard')} /> : null}
        </div>
        {s.overview.can.run ? (
          <details className="inline-form">
            <summary className="btn btn-ghost btn-sm w-fit">{t('review.remap')}</summary>
            <div className="mt-3"><MapStep s={s} district={district} batch={batch} template={template} embedded /></div>
          </details>
        ) : null}
      </section>
    </>
  );
}

async function ResultStep({ s, district, batch, template }: { s: ExchangeSession; district: string; batch: ImportBatch; template: ImportTemplate }) {
  const [t, locale, rows] = await Promise.all([getTranslations('exchange'), getLocale(), batchRows(s.be, district, batch.id, null, 500)]);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const r = resultCounts(batch.counts) ?? { inserted: 0, updated: 0, skipped: 0 };
  const open = TARGET_PATH[template.target];
  const written = rows.filter((x) => x.committed_action === 'inserted' || x.committed_action === 'updated');
  return (
    <>
      <section className="card grid gap-3 p-4" aria-labelledby="result-title">
        <h2 id="result-title" className="font-semibold">{t('result.title')}</h2>
        <dl className="kpi-grid" data-testid="result-counts">
          {(['inserted', 'updated', 'skipped'] as const).map((k) => (
            <div key={k} className="card kpi"><dt className="text-xs font-semibold uppercase tracking-wide text-muted">{t(`result.${k}`)}</dt>
              <dd className="tabular text-xl font-semibold">{fmt.format(r[k])}</dd></div>
          ))}
        </dl>
        <p className="text-sm text-muted">{t('result.committedBy', { name: batch.committed_by_name ?? t('batch.someone'), date: formatDay(locale, batch.committed_at) })}</p>
        {batch.status === 'rolled_back' ? (
          <Notice tone="warn">{t('result.rolledBackBy', { name: batch.rolled_back_by_name ?? t('batch.someone'), date: formatDay(locale, batch.rolled_back_at), reason: batch.rollback_reason ?? '' })}</Notice>
        ) : null}
      </section>
      {written.length > 0 ? (
        <section className="card" aria-labelledby="written-title">
          <h2 id="written-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('result.rowsTitle')}</h2>
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="written-title">
            <table className="data-table" data-testid="result-table">
              <thead><tr><th scope="col">{t('review.rowNo')}</th><th scope="col">{t('review.record')}</th><th scope="col">{t('result.resultCol')}</th></tr></thead>
              <tbody>
                {written.map((x) => (
                  <tr key={x.id}>
                    <td className="tabular">{x.row_no}</td>
                    <td>{open && x.target_id && batch.status === 'committed'
                      ? <Link href={open(district, x.target_id)} className="link">{rowName(x) || '—'}</Link>
                      : rowName(x) || '—'}</td>
                    <td>{t(`result.action.${x.committed_action}`)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      ) : null}
      {batch.status === 'committed' && s.overview.can.commit ? (
        <section className="card grid gap-3 p-4" aria-labelledby="rollback-title">
          <h2 id="rollback-title" className="font-semibold">{t('rollback.title')}</h2>
          <p className="text-sm text-muted">{t('rollback.intro')}</p>
          <RollbackForm district={district} batch={batch.id} />
        </section>
      ) : null}
    </>
  );
}
