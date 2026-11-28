import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { RecycleCount, RecycleItem, RecycleScope, RecycleTable } from '@serp/db/audit';
import { PurgeForm, RestoreForm } from '@/components/audit/recycle-forms';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColFact } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { RECYCLE_PAGE_SIZE, decodeCursor, encodeCursor, purgeCode } from '@/lib/audit-view';
import { localName } from '@/lib/names';
import { recycleCounts, recycleItems, recycleScope, recycleTables, requireRecycleBin } from '@/server/audit';
import type { DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('recycleBin'))('title') };
}

const TABLE = /^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$/;

/**
 * Recycle bin (DATABASE_DESIGN §11.2): soft-deleted records of the registered tables (config.recycle_bin_tables) that the
 * user can read, newest deletion first, 30 per page; Restore (core.recycle.restore + the record's own edit permission; the
 * record's workflow and trust rules still apply) and, for the Super Admin, Delete permanently with a typed confirmation.
 */
// helpKey: core.recycle_bin
export default async function RecycleBinPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ type?: string; before?: string; restored?: string; purged?: string }>;
}) {
  const [{ district }, q] = await Promise.all([params, searchParams]);
  const s = await requireRecycleBin(district);
  const t = await getTranslations('recycleBin');
  let scope: RecycleScope | null = null;
  try {
    scope = await recycleScope(s.be, district);
  } catch {
    scope = null;
  }
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        {scope ? <p className="mt-1 max-w-prose text-sm text-muted">{t('intro', { days: scope.retention_days })}</p> : null}
      </div>
      {q.restored === '1' ? <Notice tone="ok">{t('restored')}</Notice> : null}
      {q.purged === '1' ? <Notice tone="ok">{t('purged')}</Notice> : null}
      {scope ? (
        <Suspense fallback={<LoadingBlock />}>
          <Bin s={s} district={district} scope={scope} type={q.type && TABLE.test(q.type) ? q.type : null} before={q.before ?? null} />
        </Suspense>
      ) : <Notice tone="error">{t('errors.unavailable')}</Notice>}
    </div>
  );
}

async function Bin({ s, district, scope, type, before }: {
  s: DistrictSession; district: string; scope: RecycleScope; type: string | null; before: string | null;
}) {
  const [t, locale] = await Promise.all([getTranslations('recycleBin'), getLocale()]);
  const cursor = decodeCursor(before);
  let tables: RecycleTable[];
  let counts: RecycleCount[];
  let rows: RecycleItem[];
  try {
    [tables, counts, rows] = await Promise.all([
      recycleTables(s.be), recycleCounts(s.be, district), recycleItems(s.be, district, type, cursor),
    ]);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  const page = rows.slice(0, RECYCLE_PAGE_SIZE);
  const last = page[page.length - 1];
  const base = `/d/${district}/recycle-bin`;
  const typeQuery = type ? `type=${encodeURIComponent(type)}` : '';
  const older = rows.length > RECYCLE_PAGE_SIZE && last
    ? `${base}?${[typeQuery, `before=${encodeURIComponent(encodeCursor(last.deleted_at, last.id))}`].filter(Boolean).join('&')}` : null;
  const newest = before ? `${base}${typeQuery ? `?${typeQuery}` : ''}` : null;
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  const dateFmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeZone: 'Asia/Kolkata' });
  const kind = (table: string) => {
    const r = tables.find((x) => x.table_name === table);
    return r ? localName(locale, r.name_en, r.name_te) : table;
  };
  const count = (table: string) => counts.find((c) => c.table_name === table)?.n ?? 0;
  const total = counts.reduce((a, c) => a + c.n, 0);

  const items: CollectionItem[] = page.map((r) => {
    const title = localName(locale, r.title, r.title_te) || r.id.slice(0, 8);
    return {
      id: `${r.table_name}:${r.id}`,
      group: 'all',
      search: `${title} ${kind(r.table_name)}`,
      card: (
        <ColCard testId="recycle-card" data={{ table: r.table_name, id: r.id }} title={title} titleNote={kind(r.table_name)}
          chips={<ColChip tone="muted">{kind(r.table_name)}</ColChip>}
          meta={(
            <>
              <ColFact label={t('deletedAt')}><time dateTime={r.deleted_at}>{fmt.format(new Date(r.deleted_at))}</time></ColFact>
              <ColFact label={t('deletedBy')}>{r.deleted_by_name ?? t('deletedByHidden')}</ColFact>
              <ColFact label={t('purgeAfter')}><time dateTime={r.purge_after}>{dateFmt.format(new Date(r.purge_after))}</time></ColFact>
              {Object.entries(r.details).filter(([, v]) => v !== null && v !== '').map(([k, v]) => (
                <ColFact key={k} label={t.has(`columns.${k}`) ? t(`columns.${k}`) : k}>{v}</ColFact>
              ))}
            </>
          )}
          footer={r.can_restore ? null : <p className="text-xs text-muted">{t('cannotRestore')}</p>}
          actions={(
            <>
              {r.can_restore && scope.restore ? <RestoreForm district={district} table={r.table_name} id={r.id} title={title} /> : null}
              {scope.purge ? <PurgeForm district={district} table={r.table_name} id={r.id} title={title} code={purgeCode(r.id)} /> : null}
            </>
          )} />
      ),
    };
  });

  return (
    <>
      <nav aria-label={t('types')} className="au-types" data-testid="recycle-types">
        <Link href={base} className="col-chip" aria-current={type === null ? 'page' : undefined} prefetch={false}>
          {t('allTypes')}<span className="col-chip-n">{total}</span>
        </Link>
        {tables.map((x) => (
          <Link key={x.table_name} href={`${base}?type=${encodeURIComponent(x.table_name)}`} className="col-chip" prefetch={false}
            aria-current={type === x.table_name ? 'page' : undefined} data-table={x.table_name}>
            {localName(locale, x.name_en, x.name_te)}<span className="col-chip-n">{count(x.table_name)}</span>
          </Link>
        ))}
      </nav>
      {page.length === 0 ? (
        <EmptyState title={t('empty')}>{t('emptyHint')}</EmptyState>
      ) : (
        <Collection id="recycle-bin" label={t('list')} groups={[{ id: 'all', title: t('list') }]} items={items} flat pageSize={RECYCLE_PAGE_SIZE}
          testId="recycle-items" />
      )}
      {older || newest ? (
        <nav className="flex flex-wrap gap-3" aria-label={t('list')}>
          {newest ? <Link href={newest} className="btn btn-ghost btn-sm" prefetch={false}>{t('newest')}</Link> : null}
          {older ? <Link href={older} className="btn btn-ghost btn-sm" prefetch={false}>{t('older')}</Link> : null}
        </nav>
      ) : null}
    </>
  );
}
