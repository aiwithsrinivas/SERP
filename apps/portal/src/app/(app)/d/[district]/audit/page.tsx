import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { AuditEntityType, AuditEvent, AuditScope } from '@serp/db/audit';
import { RpcError } from '@serp/db';
import { DiffTable } from '@/components/audit/diff-table';
import { Collection, type CollectionGroup, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColFact } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import {
  AUDIT_PAGE_SIZE, auditErrorKey, auditFilterSchema, decodeCursor, encodeCursor, fieldChanges, filterQuery, istTime, recordHref, todayIst,
  withDefaults, type AuditFilter,
} from '@/lib/audit-view';
import { auditEntityTypes, auditEvents, auditScope, requireAudit } from '@/server/audit';
import { staffOptions } from '@/server/projects-options';
import type { DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('audit'))('title') };
}

type Query = Record<string, string | string[] | undefined>;
const first = (q: Query): Record<string, string | undefined> =>
  Object.fromEntries(Object.entries(q).map(([k, v]) => [k, Array.isArray(v) ? v[0] : v]));

/**
 * Audit explorer (DATABASE_DESIGN §11.1): events of the district (or of every district for state-wide readers and the
 * Super Admin) filtered by IST dates, module or record type, action, actor and record id; newest first, 50 per page with
 * keyset paging; each card opens its field-level before / after (sensitive values arrive masked from the database); CSV
 * export of the filtered set (capped and itself audited).
 */
// helpKey: core.audit
export default async function AuditPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Query> }) {
  const [{ district }, q] = await Promise.all([params, searchParams]);
  const s = await requireAudit(district);
  const t = await getTranslations('audit');
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <Explorer s={s} district={district} query={first(q)} />
      </Suspense>
    </div>
  );
}

async function Explorer({ s, district, query }: { s: DistrictSession; district: string; query: Record<string, string | undefined> }) {
  const [t, locale] = await Promise.all([getTranslations('audit'), getLocale()]);
  const today = todayIst();
  const parsed = auditFilterSchema.safeParse(query);
  const filter = withDefaults(parsed.success ? parsed.data : {}, today);
  let scope: AuditScope;
  let types: AuditEntityType[];
  try {
    [scope, types] = await Promise.all([auditScope(s.be, district), auditEntityTypes(s.be)]);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const actors = await staffOptions(s.be, district, locale);
  const form = <FilterForm district={district} filter={filter} scope={scope} types={types} actors={actors} />;
  if (!parsed.success) return <>{form}<Notice tone="error">{t('errors.invalid')}</Notice></>;

  const cursor = decodeCursor(filter.before);
  let rows: AuditEvent[];
  try {
    rows = await auditEvents(s.be, district, filter, cursor);
  } catch (error) {
    return <>{form}<Notice tone="error">{t(`errors.${error instanceof RpcError ? auditErrorKey(error.code) : 'unavailable'}`)}</Notice></>;
  }
  const page = rows.slice(0, AUDIT_PAGE_SIZE);
  const last = page[page.length - 1];
  const older = rows.length > AUDIT_PAGE_SIZE && last ? `/d/${district}/audit${filterQuery(filter, { before: encodeCursor(last.at, last.id) })}` : null;
  const newest = filter.before ? `/d/${district}/audit${filterQuery(filter)}` : null;
  const exportHref = `/d/${district}/audit/export${filterQuery(filter)}`;

  const dayFmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'full', timeZone: 'Asia/Kolkata' });
  const timeFmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { timeStyle: 'medium', timeZone: 'Asia/Kolkata' });
  const actionLabel = (code: string) => (t.has(`actions.${code}`) ? t(`actions.${code}`) : code);
  const moduleLabel = (schema: string) => (t.has(`modules.${schema}`) ? t(`modules.${schema}`) : schema);
  const actorLabel = (ev: AuditEvent) => (ev.actor_user_id === null ? t('actorSystem') : ev.actor_name ?? t('actorHidden'));
  const all = filter.all === '1';

  const groups: CollectionGroup[] = [];
  const items: CollectionItem[] = await Promise.all(page.map(async (ev) => {
    const day = istTime(ev.at).slice(0, 10);
    if (!groups.some((g) => g.id === day)) groups.push({ id: day, title: dayFmt.format(new Date(ev.at)) });
    const changes = fieldChanges(ev.action, ev.before, ev.after);
    const record = recordHref(ev.district_code, ev);
    const detail = `/d/${district}/audit/${ev.id}${all ? '?all=1' : ''}`;
    const tone = ev.action === 'delete' || ev.action === 'recycle_purged' ? 'bad' : ev.action === 'insert' ? 'ok'
      : ev.action === 'update' ? 'info' : 'warn';
    return {
      id: ev.id,
      group: day,
      card: (
        <ColCard testId="audit-card" data={{ action: ev.action, type: ev.entity_type }} title={actionLabel(ev.action)} href={detail}
          titleNote={`${moduleLabel(ev.entity_type.split('.')[0] ?? '')} · ${ev.entity_type}`}
          chips={<ColChip tone={tone}>{ev.action}</ColChip>}
          meta={(
            <>
              <ColFact label={t('detail.when')}><time dateTime={ev.at}>{timeFmt.format(new Date(ev.at))}</time></ColFact>
              <ColFact label={t('detail.who')}>{actorLabel(ev)}</ColFact>
              {all ? <ColFact label={t('detail.district')}>{ev.district_code ?? t('platform')}</ColFact> : null}
              {ev.entity_id ? <ColFact label={t('recordId')}><code className="au-id">{ev.entity_id}</code></ColFact> : null}
            </>
          )}
          footer={(
            <details className="au-changes" data-testid="audit-changes">
              <summary className="col-linkbtn">{t('diff.show', { n: changes.length })}</summary>
              <DiffTable action={ev.action} before={ev.before} after={ev.after} label={`${actionLabel(ev.action)} ${ev.entity_type}`} />
            </details>
          )}
          actions={(
            <>
              {record ? <Link href={record} className="col-act" prefetch={false}>{t('openRecord')}</Link> : null}
              {ev.entity_id ? (
                <Link href={`/d/${district}/audit${filterQuery({ ...filter, record: ev.entity_id })}`} className="col-act" prefetch={false}>
                  {t('onlyThisRecord')}
                </Link>
              ) : null}
              {ev.actor_user_id && ev.actor_name ? (
                <Link href={`/d/${district}/audit${filterQuery({ ...filter, actor: ev.actor_user_id })}`} className="col-act" prefetch={false}>
                  {t('onlyThisActor')}
                </Link>
              ) : null}
            </>
          )} />
      ),
    };
  }));

  return (
    <>
      {form}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <p className="text-sm text-muted">{t('pageNote', { n: AUDIT_PAGE_SIZE })}</p>
        <div className="grid justify-items-end gap-1">
          {/* A plain link (no prefetch): every export is audited. */}
          <a href={exportHref} className="btn btn-ghost btn-sm" data-testid="audit-export" download><Icon name="download" />{t('export')}</a>
          <p className="max-w-sm text-right text-xs text-muted">{t('exportNote', { n: scope.export_max_rows })}</p>
        </div>
      </div>
      {page.length === 0 ? (
        <EmptyState title={t('empty')}>{t('emptyHint')}</EmptyState>
      ) : (
        <Collection id="audit-events" label={t('list')} groups={groups} items={items} search={false} open="all" pageSize={AUDIT_PAGE_SIZE}
          testId="audit-events" level={2} />
      )}
      {older || newest ? (
        <nav className="flex flex-wrap gap-3" aria-label={t('list')}>
          {newest ? <Link href={newest} className="btn btn-ghost btn-sm" prefetch={false}>{t('newest')}</Link> : null}
          {older ? <Link href={older} className="btn btn-ghost btn-sm" data-testid="audit-older" prefetch={false}>{t('older')}</Link> : null}
        </nav>
      ) : null}
    </>
  );
}

async function FilterForm({ district, filter, scope, types, actors }: {
  district: string; filter: AuditFilter & { from: string; to: string }; scope: AuditScope; types: AuditEntityType[];
  actors: { value: string; label: string }[];
}) {
  const t = await getTranslations('audit');
  const modules = [...new Set(types.map((x) => x.module))].sort();
  const moduleLabel = (schema: string) => (t.has(`modules.${schema}`) ? t(`modules.${schema}`) : schema);
  const actions = Object.keys(t.raw('actions') as Record<string, string>);
  if (filter.action && !actions.includes(filter.action)) actions.push(filter.action);
  return (
    <form method="get" action={`/d/${district}/audit`} className="card grid gap-3 p-4 au-filters" role="search" aria-label={t('filters.title')}
      data-testid="audit-filters">
      <h2 className="font-semibold">{t('filters.title')}</h2>
      <div className="au-filter-grid">
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-from" className="font-medium">{t('filters.from')}</label>
          <input type="date" id="au-from" name="from" className="input" defaultValue={filter.from} max={filter.to} />
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-to" className="font-medium">{t('filters.to')}</label>
          <input type="date" id="au-to" name="to" className="input" defaultValue={filter.to} />
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-type" className="font-medium">{t('filters.type')}</label>
          <select id="au-type" name="type" className="input" defaultValue={filter.type ?? ''}>
            <option value="">{t('filters.anyType')}</option>
            {modules.map((m) => (
              <optgroup key={m} label={moduleLabel(m)}>
                <option value={m}>{t('filters.moduleAll', { module: moduleLabel(m) })}</option>
                {types.filter((x) => x.module === m).map((x) => <option key={x.entity_type} value={x.entity_type}>{x.entity_type}</option>)}
              </optgroup>
            ))}
          </select>
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-action" className="font-medium">{t('filters.action')}</label>
          <select id="au-action" name="action" className="input" defaultValue={filter.action ?? ''}>
            <option value="">{t('filters.anyAction')}</option>
            {actions.map((a) => <option key={a} value={a}>{t.has(`actions.${a}`) ? t(`actions.${a}`) : a}</option>)}
          </select>
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-actor" className="font-medium">{t('filters.actor')}</label>
          <select id="au-actor" name="actor" className="input" defaultValue={filter.actor ?? ''}>
            <option value="">{t('filters.anyActor')}</option>
            {actors.map((a) => <option key={a.value} value={a.value}>{a.label}</option>)}
            {filter.actor && !actors.some((a) => a.value === filter.actor) ? <option value={filter.actor}>{filter.actor}</option> : null}
          </select>
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="au-record" className="font-medium">{t('filters.record')}</label>
          <input type="text" id="au-record" name="record" className="input" defaultValue={filter.record ?? ''} maxLength={200} autoComplete="off"
            aria-describedby="au-record-hint" />
          <span id="au-record-hint" className="text-xs text-muted">{t('filters.recordHint')}</span>
        </div>
      </div>
      {scope.all_districts ? (
        <label className="flex items-start gap-2 text-sm">
          <input type="checkbox" name="all" value="1" defaultChecked={filter.all === '1'} className="mt-1" aria-describedby="au-all-hint" />
          <span><span className="font-medium">{t('filters.allDistricts')}</span>
            <span id="au-all-hint" className="block text-xs text-muted">{t('filters.allDistrictsHint')}</span></span>
        </label>
      ) : null}
      <p className="text-xs text-muted">{t('filters.range')}</p>
      <div className="flex flex-wrap gap-2">
        <button type="submit" className="btn btn-primary btn-sm">{t('filters.apply')}</button>
        <Link href={`/d/${district}/audit`} className="btn btn-ghost btn-sm" prefetch={false}>{t('filters.reset')}</Link>
      </div>
    </form>
  );
}
