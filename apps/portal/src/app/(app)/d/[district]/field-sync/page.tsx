import type { Metadata } from 'next';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { monitorState, type MonitorRow, type MonitorState } from '@serp/db/fieldapp';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColStats, type Tone } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { localName } from '@/lib/names';
import { fieldSettings, requireSyncMonitor, syncMonitor } from '@/server/fieldapp';
import type { DistrictSession } from '@/server/session';
import '@/components/fieldapp/fieldapp.css';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('fieldApp'))('monitor.title') };
}

const TONE: Record<MonitorState, Tone> = { never: 'bad', stale: 'bad', failed: 'bad', attention: 'warn', ok: 'ok' };
const STATES: MonitorState[] = ['never', 'stale', 'failed', 'attention', 'ok'];

/**
 * Sync monitor (MOBILE_ARCHITECTURE §6.3): one card per phone from field.sync_log inside the viewer's geography (APM: own
 * mandal; PD, DPM, District Admin: the district; State and Super Admin: any district), plus field users who never synced.
 * Problems first (oldest sync first), filters by status, search by person, place or phone. The district's stale-sync
 * threshold (§6.4) drives the status; it is shown read-only (Super Admin sets it until the district editor exists).
 */
// helpKey: fieldapp.monitor
export default async function FieldSyncPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireSyncMonitor(district);
  return <Suspense fallback={<LoadingBlock />}><Monitor s={s} district={district} /></Suspense>;
}

async function Monitor({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale, rows, settings] = await Promise.all([
    getTranslations('fieldApp.monitor'), getLocale(), syncMonitor(s.be, district), fieldSettings(s.be, district),
  ]);
  const now = Date.now();
  const h = settings.stale_hours;
  const threshold = h % 24 === 0 && h >= 48 ? t('days', { n: h / 24 }) : t('hours', { n: h });
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { timeZone: 'Asia/Kolkata', dateStyle: 'medium', timeStyle: 'short' });
  const ago = (iso: string) => {
    const m = Math.max(0, Math.round((now - Date.parse(iso)) / 60_000));
    return m < 60 ? t('ago.minutes', { n: m }) : m < 48 * 60 ? t('ago.hours', { n: Math.round(m / 60) }) : t('ago.days', { n: Math.round(m / 1440) });
  };
  const stateLabel = (st: MonitorState) => t(`states.${st}`, { value: threshold });
  const person = (r: MonitorRow) => r.full_name ?? t('noName');
  const place = (r: MonitorRow) => localName(locale, r.place_name_en, r.place_name_te);
  const roles = (r: MonitorRow) => localName(locale, r.roles_en, r.roles_te);

  const items: CollectionItem[] = rows.map((r) => {
    const st = monitorState(r);
    const id = `${r.user_id}:${r.device_id ?? 'none'}`;
    const device = r.device_id ? t('device', { id: r.device_id.slice(0, 8) }) : t('noDevice');
    return {
      id,
      group: st === 'ok' ? 'ok' : 'needs',
      search: [person(r), place(r), roles(r), r.device_id ?? ''].join(' '),
      facets: { status: st },
      sort: { oldest: r.last_sync_at ? Date.parse(r.last_sync_at) : 0, name: person(r) },
      card: (
        <ColCard testId="sync-device" data={{ state: st, device: r.device_id ?? 'none' }} title={person(r)} titleNote={roles(r) || null}
          tone={TONE[st]}
          chips={<ColChip tone={TONE[st]} testId="sync-state">{stateLabel(st)}</ColChip>}
          meta={<>
            {place(r) ? <span>{place(r)}</span> : null}
            <span>{device}{r.app_version ? ` · ${t('version', { v: r.app_version })}` : ''}</span>
            <span>{r.last_sync_at ? `${t('lastSync', { time: fmt.format(new Date(r.last_sync_at)) })} (${ago(r.last_sync_at)})` : t('neverHint')}</span>
          </>}
          footer={r.device_id ? <>
            <span>{t('waiting', { n: r.last_pending ?? 0 })}</span>
            <span>{t('attentionN', { n: r.last_attention ?? 0 })}</span>
            <span>{t('refused', { n: r.conflicts_7d + r.rejected_7d })}</span>
            <span>{t('applied', { n: r.applied_7d })}</span>
            {r.recent.length > 0 ? (
              <details className="w-full">
                <summary className="link text-sm">{t('log')}</summary>
                <ul className="fa-mon-log" data-testid="sync-log">
                  {r.recent.map((e) => (
                    <li key={`${e.at}-${e.kind}-${e.status}`}>
                      {fmt.format(new Date(e.at))}: {e.kind === 'sync_run'
                        ? t('logRun', { pushed: e.details.pushed ?? 0, failed: e.details.failed ?? 0, pending: e.details.pending ?? 0 })
                        : `${e.kind} · ${t(`logStatus.${e.status}`)}${e.message ? ` · ${e.message}` : ''}`}
                    </li>
                  ))}
                </ul>
              </details>
            ) : null}
          </> : null} />
      ),
      cells: [
        { text: person(r), sub: roles(r) || undefined },
        place(r) || '—',
        { text: device, sub: r.app_version ? t('version', { v: r.app_version }) : undefined },
        { text: r.last_sync_at ? fmt.format(new Date(r.last_sync_at)) : '—', sub: r.last_sync_at ? ago(r.last_sync_at) : undefined },
        { text: stateLabel(st), tone: TONE[st] },
        { text: `${r.last_pending ?? 0} / ${r.last_attention ?? 0}`, num: true },
      ],
    };
  });

  const count = (st: MonitorState) => rows.filter((r) => monitorState(r) === st).length;
  const groups = [
    { id: 'needs', title: t('groups.needs'), subtitle: t('groupSub', { n: items.filter((i) => i.group === 'needs').length }) },
    { id: 'ok', title: t('groups.ok'), subtitle: t('groupSub', { n: items.filter((i) => i.group === 'ok').length }) },
  ].filter((g) => items.some((i) => i.group === g.id));

  return (
    <div className="grid gap-5" data-help-key="fieldapp.monitor">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        <p className="mt-2 text-sm" data-testid="sync-threshold">
          <b>{t('threshold', { value: threshold })}</b>{' '}
          <span className="text-muted">{settings.source === 'district' ? t('sourceDistrict') : t('sourcePlatform')} {t('setBy')}</span>
        </p>
      </div>
      <Collection id="field-sync" testId="sync-monitor" label={t('title')} level={2} groups={groups} items={items} pageSize={12} open="all"
        columns={[
          { label: t('columns.person') }, { label: t('columns.place') }, { label: t('columns.phone') }, { label: t('columns.lastSync') },
          { label: t('columns.status') }, { label: t('columns.onPhone') },
        ]}
        sorts={[
          { id: 'oldest', label: t('sort.oldest'), key: 'oldest', dir: 'asc' },
          { id: 'name', label: t('sort.name'), key: 'name', dir: 'asc' },
        ]}
        facets={[{ id: 'status', label: t('statusLabel'), options: STATES.map((st) => ({ value: st, label: stateLabel(st) })) }]}
        stats={<ColStats items={[
          { label: t('stats.phones'), value: rows.filter((r) => r.device_id).length, testId: 'sync-stat-phones' },
          { label: t('stats.stale', { value: threshold }), value: count('stale'), testId: 'sync-stat-stale' },
          { label: t('stats.never'), value: count('never') },
          { label: t('stats.attention'), value: count('attention') },
          { label: t('stats.failed'), value: count('failed') },
        ]} />}
        empty={<EmptyState title={t('empty')}><p>{t('emptyHint')}</p></EmptyState>} />
    </div>
  );
}
