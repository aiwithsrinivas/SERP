import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense, type ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { CHC_TABS, HIRE_STATUSES, MAINTENANCE_KINDS, type ChcTab, type TrustLevel } from '@serp/db/chc';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard, ColChip, ColStats } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { RemoveButton, VerifyButton } from '@/components/agri/entry-actions';
import { AgriHistory } from '@/components/agri/history-list';
import { ResultNotices } from '@/components/agri/result-notices';
import { TrustChip } from '@/components/agri/trust-chip';
import { CHC_PERMISSIONS, canVerifyRow, num, placeName, rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import {
  centreHistory, listEquipment, listHires, listMaintenance, listRates, requireChc, type ChcSession,
} from '@/server/chc';

const TAB_KEY: Record<ChcTab, string> = { equipment: 'equipment', rates: 'rates', hires: 'hires', maintenance: 'maintenance', history: 'history' };
const isTab = (v: string): v is ChcTab => (CHC_TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string }> }): Promise<Metadata> {
  const { tab } = await params;
  const t = await getTranslations('chc');
  return { title: isTab(tab) ? t(`record.tabs.${TAB_KEY[tab]}`) : t('title') };
}

type Q = { saved?: string; done?: string; error?: string };

/**
 * One register of a centre: equipment, rate card, hire log, maintenance or history (the layout already checked access).
 * Each register is a collection (search, chips, sort, first entries with "Show all", table / cards remembered per browser);
 * it opens as a table because every entry carries Edit, Verify and Remove, each only with its permission (the database
 * decides again).
 */
// helpKey: chc.centres
export default async function CentreTabPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string }>; searchParams: Promise<Q>;
}) {
  const { district, id, tab } = await params;
  if (!isTab(tab)) notFound();
  const s = await requireChc(district);
  const q = await searchParams;
  return (
    <div className="grid gap-5">
      <ResultNotices saved={q.saved} done={q.done} error={q.error} />
      <Suspense fallback={<LoadingBlock />}>
        {tab === 'equipment' ? <Equipment s={s} district={district} id={id} />
          : tab === 'rates' ? <Rates s={s} district={district} id={id} />
            : tab === 'hires' ? <Hires s={s} district={district} id={id} />
              : tab === 'maintenance' ? <Maintenance s={s} district={district} id={id} />
                : <History s={s} district={district} id={id} />}
      </Suspense>
    </div>
  );
}

interface TabProps { s: ChcSession; district: string; id: string }

/** Entries shown before "Show all" in a register. */
const PAGE = 20;

async function Head({ title, intro, addHref, addLabel }: { title: string; intro: string; addHref: string | null; addLabel: string }) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h2 className="text-xl font-semibold">{title}</h2>
        <p className="mt-1 max-w-prose text-sm text-muted">{intro}</p>
      </div>
      {addHref ? <Link href={addHref} className="btn btn-primary"><Icon name="plus" />{addLabel}</Link> : null}
    </div>
  );
}

/** Edit link, Verify and Remove for one entry, each only with its permission (the database decides again). */
async function RowActions({ s, district, type, removeType, id, title, editHref, back, row, inCard = false }: {
  s: ChcSession; district: string; type: 'equipment' | 'rate' | 'hire' | 'maintenance'; removeType?: 'equipment' | 'rate' | 'hire' | 'maintenance';
  id: string; title: string; editHref: string; back: string; row: { trust_level: TrustLevel; last_changed_by_me: boolean }; inCard?: boolean;
}) {
  const t = await getTranslations('chc');
  const canUpdate = s.permissions.has(CHC_PERMISSIONS.update);
  const parts: ReactNode[] = [];
  if (canUpdate) parts.push(<Link key="e" href={editHref} className={inCard ? 'col-act col-act-primary' : 'btn btn-ghost btn-sm'} aria-label={t('shared.editLabel', { title })}>{t('shared.edit')}</Link>);
  if (canVerifyRow(s.permissions, CHC_PERMISSIONS.verify, row)) {
    parts.push(<VerifyButton key="v" module="chc" district={district} itemType={type} id={id} back={back} title={title} />);
  }
  if (canUpdate && removeType) parts.push(<RemoveButton key="r" module="chc" district={district} itemType={removeType} id={id} back={back} title={title} />);
  if (inCard) return parts.length ? <>{parts}</> : null;
  return parts.length ? <div className="row-actions">{parts}</div> : <span className="text-xs text-muted">—</span>;
}

/** Trust chips shared by every register. */
function trustFacet(t: (k: string) => string) {
  return { id: 'trust', label: t('shared.trustLabel'), options: (['reported', 'verified'] as const).map((v) => ({ value: v, label: t(`shared.trust.${v}`) })) };
}

async function Equipment({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listEquipment(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/equipment`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  const typeLabel = (v: string) => (t.has(`vocab.equipmentType.${v}`) ? t(`vocab.equipmentType.${v}`) : v);
  const reasonLabel = (v: string) => (t.has(`vocab.reason.${v}`) ? t(`vocab.reason.${v}`) : v);
  const types = [...new Set(rows.map((r) => r.equipment_type))];
  const items: CollectionItem[] = rows.map((r) => {
    const working = <span className="pill" data-tone={r.is_working ? 'ok' : 'bad'}>{t(r.is_working ? 'vocab.working.yes' : 'vocab.working.no')}</span>;
    const reason = !r.is_working && r.not_working_reason ? `${reasonLabel(r.not_working_reason)}${r.not_working_note ? `: ${r.not_working_note}` : ''}` : null;
    const actions = { s, district, type: 'equipment' as const, removeType: 'equipment' as const, id: r.id, title: r.label, editHref: `${base}/${r.id}`, back: base, row: r };
    return {
      id: r.id,
      group: 'all',
      search: [r.label, typeLabel(r.equipment_type), r.registration_no ?? '', r.make ?? '', r.model ?? ''].join(' '),
      facets: { working: r.is_working ? 'yes' : 'no', type: r.equipment_type, trust: r.trust_level },
      sort: { label: r.label, hires: r.hires_total, value: r.purchase_value },
      card: (
        <ColCard testId="equipment-card" title={r.label} titleNote={`${typeLabel(r.equipment_type)}${r.registration_no ? ` · ${r.registration_no}` : ''}`}
          tone={r.is_working ? 'ok' : 'bad'} chips={<>{working}<TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></>}
          meta={<>
            <span>{[r.make, r.model].filter(Boolean).join(' ') || '—'}{r.condition ? ` · ${t(`vocab.condition.${r.condition}`)}` : ''}</span>
            {reason ? <span>{reason}</span> : null}
          </>}
          value={num(locale, r.hires_total)} valueNote={t('equipment.fields.hires')}
          footer={<span>{t('equipment.fields.purchaseValue')}: <b className="tabular">{rupees(locale, r.purchase_value)}</b></span>}
          actions={<RowActions {...actions} inCard />} />
      ),
      row: (
        <tr>
          <td><span className="font-medium">{r.label}</span><span className="block text-xs text-muted">{typeLabel(r.equipment_type)}{r.registration_no ? ` · ${r.registration_no}` : ''}</span></td>
          <td>{[r.make, r.model].filter(Boolean).join(' ') || '—'}{r.specification ? <span className="block text-xs text-muted">{r.specification}</span> : null}</td>
          <td>{r.condition ? t(`vocab.condition.${r.condition}`) : '—'}</td>
          <td>{working}{reason ? <span className="block text-xs text-muted">{reason}</span> : null}</td>
          <td className="tabular">{rupees(locale, r.purchase_value)}</td>
          <td className="tabular">{num(locale, r.hires_total)}</td>
          <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
          <td><RowActions {...actions} /></td>
        </tr>
      ),
    };
  });
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.equipment')}>
      <Head title={t('record.tabs.equipment')} intro={t('equipment.intro')} addHref={add} addLabel={t('equipment.add')} />
      <Collection id="chc-equipment" testId="equipment" label={t('record.tabs.equipment')} flat defaultView="table" pageSize={PAGE}
        groups={[{ id: 'all', title: t('record.tabs.equipment') }]} items={items}
        columns={[
          { label: t('equipment.fields.label') }, { label: t('equipment.fields.makeModel') }, { label: t('equipment.fields.condition') },
          { label: t('equipment.fields.working') }, { label: t('equipment.fields.purchaseValue') }, { label: t('equipment.fields.hires') },
          { label: t('shared.trustLabel') }, { label: t('shared.actions') },
        ]}
        sorts={[
          { id: 'label', label: t('entries.sort.name'), key: 'label', dir: 'asc' },
          { id: 'hires', label: t('entries.sort.mostHires'), key: 'hires', dir: 'desc' },
          { id: 'value', label: t('entries.sort.largest'), key: 'value', dir: 'desc' },
        ]}
        facets={[
          { id: 'working', label: t('equipment.fields.working'), options: [{ value: 'yes', label: t('vocab.working.yes') }, { value: 'no', label: t('vocab.working.no') }] },
          ...(types.length > 1 ? [{ id: 'type', label: t('equipment.fields.type'), options: types.map((v) => ({ value: v, label: typeLabel(v) })) }] : []),
          trustFacet((k) => t(k)),
        ]}
        stats={<ColStats items={[
          { label: t('record.tabs.equipment'), value: num(locale, rows.length) },
          { label: t('vocab.working.no'), value: num(locale, rows.filter((r) => !r.is_working).length) },
        ]} />}
        empty={<EmptyState title={t('equipment.empty')}><p>{t('equipment.emptyHint')}</p></EmptyState>} />
      <p className="text-xs text-muted">{t('equipment.unitNote')}</p>
    </section>
  );
}

async function Rates({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listRates(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/rates`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  const typeLabel = (v: string) => (t.has(`vocab.equipmentType.${v}`) ? t(`vocab.equipmentType.${v}`) : v);
  const items: CollectionItem[] = rows.map((r) => {
    const unit = t(`vocab.unit.${r.charge_unit}`);
    const service = `${typeLabel(r.equipment_type)} (${unit})`;
    const rate = t('rates.perUnit', { amount: rupees(locale, r.rate), unit });
    const market = r.market_rate === null ? '—' : t('rates.perUnit', { amount: rupees(locale, r.market_rate), unit });
    const check = r.market_rate === null ? null : r.rate > r.market_rate
      ? <span className="pill" data-tone="warn">{t('rates.aboveMarket')}</span>
      : <span className="pill" data-tone="ok">{t('rates.atOrBelow')}</span>;
    const period = `${formatDay(locale, r.effective_from)} – ${r.effective_to ? formatDay(locale, r.effective_to) : t('rates.open')}`;
    const actions = { s, district, type: 'rate' as const, removeType: 'rate' as const, id: r.id, title: service, editHref: `${base}/${r.id}`, back: base, row: r };
    return {
      id: r.id,
      group: 'all',
      search: [service, r.approved_note ?? ''].join(' '),
      facets: { force: r.in_force ? 'in_force' : 'other', market: r.market_rate === null ? 'none' : r.rate > r.market_rate ? 'above' : 'at_or_below', trust: r.trust_level },
      sort: { service, rate: r.rate, from: r.effective_from },
      card: (
        <ColCard testId="rate-card" title={service} titleNote={r.in_force ? t('rates.inForce') : null}
          chips={<>{check}<TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></>}
          value={rate} valueNote={`${t('rates.fields.marketRate')}: ${market}`}
          meta={<><span>{period}</span>{r.approved_note ? <span>{r.approved_note}</span> : null}</>}
          actions={<RowActions {...actions} inCard />} />
      ),
      row: (
        <tr>
          <td><span className="font-medium">{service}</span>{r.in_force ? <span className="block text-xs text-muted">{t('rates.inForce')}</span> : null}</td>
          <td className="tabular">{rate}</td>
          <td className="tabular">{market}</td>
          <td>{check ?? '—'}</td>
          <td className="tabular whitespace-nowrap">{period}</td>
          <td>{r.approved_note ?? '—'}</td>
          <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
          <td><RowActions {...actions} /></td>
        </tr>
      ),
    };
  });
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.rates')}>
      <Head title={t('record.tabs.rates')} intro={t('rates.intro')} addHref={add} addLabel={t('rates.add')} />
      <Collection id="chc-rates" testId="rate" label={t('record.tabs.rates')} flat defaultView="table" pageSize={PAGE}
        groups={[{ id: 'all', title: t('record.tabs.rates') }]} items={items}
        columns={[
          { label: t('rates.fields.service') }, { label: t('rates.fields.rate') }, { label: t('rates.fields.marketRate') },
          { label: t('rates.fields.check') }, { label: t('rates.fields.period') }, { label: t('rates.fields.approvedNote') },
          { label: t('shared.trustLabel') }, { label: t('shared.actions') },
        ]}
        sorts={[
          { id: 'from', label: t('entries.sort.newest'), key: 'from', dir: 'desc' },
          { id: 'service', label: t('entries.sort.name'), key: 'service', dir: 'asc' },
          { id: 'rate', label: t('entries.sort.largest'), key: 'rate', dir: 'desc' },
        ]}
        facets={[
          { id: 'force', label: t('rates.fields.period'), options: [{ value: 'in_force', label: t('rates.inForce') }] },
          { id: 'market', label: t('rates.fields.check'), options: [
            { value: 'above', label: t('rates.aboveMarket') }, { value: 'at_or_below', label: t('rates.atOrBelow') },
          ] },
          trustFacet((k) => t(k)),
        ]}
        empty={<EmptyState title={t('rates.empty')}><p>{t('rates.emptyHint')}</p></EmptyState>} />
    </section>
  );
}

async function Hires({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listHires(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/hires`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  const done = rows.filter((r) => r.status === 'completed');
  // Rupee totals of completed hires (one unit: ₹), as the log's footer showed before.
  const total = (k: 'charges' | 'amount_received') => done.reduce((n, r) => n + r[k], 0);
  const equipment = [...new Set(rows.map((r) => r.equipment_label).filter((x): x is string => Boolean(x)))];
  const items: CollectionItem[] = rows.map((r) => {
    const title = `${r.equipment_label ?? ''} · ${formatDay(locale, r.hire_date)}`;
    const qty = t(`vocab.qty.${r.charge_unit}`, { n: num(locale, r.quantity), count: r.quantity });
    const rate = r.rate !== null ? t('rates.perUnit', { amount: rupees(locale, r.rate), unit: t(`vocab.unit.${r.charge_unit}`) }) : null;
    const village = r.village_name_en ? placeName(locale, r.village_name_en, r.village_name_te) : null;
    const actions = { s, district, type: 'hire' as const, removeType: 'hire' as const, id: r.id, title, editHref: `${base}/${r.id}`, back: base, row: r };
    return {
      id: r.id,
      group: 'all',
      search: [r.equipment_label ?? '', r.requester_name ?? '', r.village_name_en ?? '', r.village_name_te ?? '', formatDay(locale, r.hire_date)].join(' '),
      facets: { status: r.status, equipment: r.equipment_label ?? '', trust: r.trust_level },
      sort: { date: r.hire_date, charges: r.charges },
      card: (
        <ColCard testId="hire-card" title={r.equipment_label ?? '—'} titleNote={formatDay(locale, r.hire_date)}
          tone={r.status === 'completed' ? 'ok' : 'muted'}
          chips={<><ColChip tone={r.status === 'completed' ? 'ok' : 'muted'}>{t(`vocab.hireStatus.${r.status}`)}</ColChip><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></>}
          value={rupees(locale, r.charges)} valueNote={`${t('hires.fields.received')}: ${rupees(locale, r.amount_received)}`}
          meta={<><span>{qty}{rate ? ` · ${rate}` : ''}</span><span>{r.requester_name ?? '—'}{village ? ` · ${village}` : ''}</span></>}
          actions={<RowActions {...actions} inCard />} />
      ),
      row: (
        <tr>
          <td className="tabular whitespace-nowrap">{formatDay(locale, r.hire_date)}</td>
          <td>{r.equipment_label ?? '—'}</td>
          <td className="tabular whitespace-nowrap">{qty}{rate ? <span className="block text-xs text-muted">{rate}</span> : null}</td>
          <td className="tabular">{rupees(locale, r.charges)}</td>
          <td className="tabular">{rupees(locale, r.amount_received)}</td>
          <td>{r.requester_name ?? '—'}{village ? <span className="block text-xs text-muted">{village}</span> : null}</td>
          <td>{t(`vocab.hireStatus.${r.status}`)}</td>
          <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
          <td><RowActions {...actions} /></td>
        </tr>
      ),
    };
  });
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.hires')}>
      <Head title={t('record.tabs.hires')} intro={t('hires.intro')} addHref={add} addLabel={t('hires.add')} />
      <Collection id="chc-hires" testId="hire" label={t('record.tabs.hires')} flat defaultView="table" pageSize={PAGE}
        groups={[{ id: 'all', title: t('record.tabs.hires') }]} items={items}
        columns={[
          { label: t('hires.fields.date') }, { label: t('hires.fields.equipment') }, { label: t('hires.fields.quantity') },
          { label: t('hires.fields.charges') }, { label: t('hires.fields.received') }, { label: t('hires.fields.hirer') },
          { label: t('hires.fields.status') }, { label: t('shared.trustLabel') }, { label: t('shared.actions') },
        ]}
        sorts={[
          { id: 'date', label: t('entries.sort.newest'), key: 'date', dir: 'desc' },
          { id: 'charges', label: t('entries.sort.largest'), key: 'charges', dir: 'desc' },
        ]}
        facets={[
          { id: 'status', label: t('hires.fields.status'), options: HIRE_STATUSES.map((v) => ({ value: v, label: t(`vocab.hireStatus.${v}`) })) },
          ...(equipment.length > 1 ? [{ id: 'equipment', label: t('hires.fields.equipment'), options: equipment.map((v) => ({ value: v, label: v })) }] : []),
          trustFacet((k) => t(k)),
        ]}
        stats={<ColStats items={[
          { label: t('hires.totals', { n: done.length }), value: rupees(locale, total('charges')) },
          { label: t('hires.fields.received'), value: rupees(locale, total('amount_received')), testId: 'hire-total-received' },
        ]} />}
        empty={<EmptyState title={t('hires.empty')}><p>{t('hires.emptyHint')}</p></EmptyState>} />
      <p className="text-xs text-muted">{t('hires.privacyNote')}</p>
    </section>
  );
}

async function Maintenance({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listMaintenance(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/maintenance`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  const items: CollectionItem[] = rows.map((r) => {
    const title = `${r.equipment_label ?? ''} · ${formatDay(locale, r.started_on)}`;
    const downtime = r.downtime_days === null ? '—' : t('maintenance.days', { n: num(locale, r.downtime_days, 1), count: r.downtime_days });
    const actions = { s, district, type: 'maintenance' as const, removeType: 'maintenance' as const, id: r.id, title, editHref: `${base}/${r.id}`, back: base, row: r };
    return {
      id: r.id,
      group: 'all',
      search: [r.equipment_label ?? '', r.description, r.done_by ?? ''].join(' '),
      facets: { kind: r.kind, open: r.completed_on ? 'done' : 'open', trust: r.trust_level },
      sort: { date: r.started_on, cost: r.cost, downtime: r.downtime_days },
      card: (
        <ColCard testId="maintenance-card" title={r.equipment_label ?? '—'} titleNote={formatDay(locale, r.started_on)}
          tone={r.completed_on ? 'ok' : 'warn'}
          chips={<><ColChip tone={r.completed_on ? 'ok' : 'warn'}>{r.completed_on ? t(`vocab.maintenanceKind.${r.kind}`) : t('maintenance.inWorkshop')}</ColChip><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></>}
          value={rupees(locale, r.cost)} valueNote={`${t('maintenance.fields.downtime')}: ${downtime}`}
          meta={<><span>{r.description}</span>{r.done_by ? <span>{r.done_by}</span> : null}</>}
          actions={<RowActions {...actions} inCard />} />
      ),
      row: (
        <tr>
          <td className="tabular whitespace-nowrap">{formatDay(locale, r.started_on)}{r.completed_on ? null : <span className="block text-xs text-muted">{t('maintenance.inWorkshop')}</span>}</td>
          <td>{r.equipment_label ?? '—'}</td>
          <td>{t(`vocab.maintenanceKind.${r.kind}`)}</td>
          <td>{r.description}{r.done_by ? <span className="block text-xs text-muted">{r.done_by}</span> : null}</td>
          <td className="tabular">{downtime}</td>
          <td className="tabular">{rupees(locale, r.cost)}</td>
          <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
          <td><RowActions {...actions} /></td>
        </tr>
      ),
    };
  });
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.maintenance')}>
      <Head title={t('record.tabs.maintenance')} intro={t('maintenance.intro')} addHref={add} addLabel={t('maintenance.add')} />
      <Collection id="chc-maintenance" testId="maintenance" label={t('record.tabs.maintenance')} flat defaultView="table" pageSize={PAGE}
        groups={[{ id: 'all', title: t('record.tabs.maintenance') }]} items={items}
        columns={[
          { label: t('maintenance.fields.startedOn') }, { label: t('hires.fields.equipment') }, { label: t('maintenance.fields.kind') },
          { label: t('maintenance.fields.description') }, { label: t('maintenance.fields.downtime') }, { label: t('maintenance.fields.cost') },
          { label: t('shared.trustLabel') }, { label: t('shared.actions') },
        ]}
        sorts={[
          { id: 'date', label: t('entries.sort.newest'), key: 'date', dir: 'desc' },
          { id: 'cost', label: t('entries.sort.largest'), key: 'cost', dir: 'desc' },
          { id: 'downtime', label: t('entries.sort.longestDowntime'), key: 'downtime', dir: 'desc' },
        ]}
        facets={[
          { id: 'kind', label: t('maintenance.fields.kind'), options: MAINTENANCE_KINDS.map((v) => ({ value: v, label: t(`vocab.maintenanceKind.${v}`) })) },
          { id: 'open', label: t('maintenance.fields.startedOn'), options: [{ value: 'open', label: t('maintenance.inWorkshop') }] },
          trustFacet((k) => t(k)),
        ]}
        empty={<EmptyState title={t('maintenance.empty')}><p>{t('maintenance.emptyHint')}</p></EmptyState>} />
    </section>
  );
}

async function History({ s, district, id }: TabProps) {
  const [t, rows] = await Promise.all([getTranslations('chc'), centreHistory(s.be, district, id)]);
  return <AgriHistory rows={rows} typeLabel={(type) => (t.has(`shared.itemType.${type}`) ? t(`shared.itemType.${type}`) : type)} />;
}
