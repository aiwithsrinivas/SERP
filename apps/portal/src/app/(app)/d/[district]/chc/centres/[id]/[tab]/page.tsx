import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense, type ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { CHC_TABS, type ChcTab, type TrustLevel } from '@serp/db/chc';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { RemoveButton, VerifyButton } from '@/components/agri/entry-actions';
import { ScrollRegion } from '@/components/agri/scroll-region';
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

/** One register of a centre: equipment, rate card, hire log, maintenance or history (the layout already checked access). */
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

/** Edit link, Verify and Remove for one row, each only with its permission (the database decides again). */
async function RowActions({ s, district, type, removeType, id, title, editHref, back, row }: {
  s: ChcSession; district: string; type: 'equipment' | 'rate' | 'hire' | 'maintenance'; removeType?: 'equipment' | 'rate' | 'hire' | 'maintenance';
  id: string; title: string; editHref: string; back: string; row: { trust_level: TrustLevel; last_changed_by_me: boolean };
}) {
  const t = await getTranslations('chc');
  const canUpdate = s.permissions.has(CHC_PERMISSIONS.update);
  const parts: ReactNode[] = [];
  if (canUpdate) parts.push(<Link key="e" href={editHref} className="btn btn-ghost btn-sm" aria-label={t('shared.editLabel', { title })}>{t('shared.edit')}</Link>);
  if (canVerifyRow(s.permissions, CHC_PERMISSIONS.verify, row)) {
    parts.push(<VerifyButton key="v" module="chc" district={district} itemType={type} id={id} back={back} title={title} />);
  }
  if (canUpdate && removeType) parts.push(<RemoveButton key="r" module="chc" district={district} itemType={removeType} id={id} back={back} title={title} />);
  return parts.length ? <div className="row-actions">{parts}</div> : <span className="text-xs text-muted">—</span>;
}

async function Equipment({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listEquipment(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/equipment`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.equipment')}>
      <Head title={t('record.tabs.equipment')} intro={t('equipment.intro')} addHref={add} addLabel={t('equipment.add')} />
      {rows.length === 0 ? <EmptyState title={t('equipment.empty')}><p>{t('equipment.emptyHint')}</p></EmptyState> : (
        <ScrollRegion label={t('record.tabs.equipment')}>
          <table className="data-table" data-testid="equipment-table">
            <thead>
              <tr>
                <th scope="col">{t('equipment.fields.label')}</th>
                <th scope="col">{t('equipment.fields.makeModel')}</th>
                <th scope="col">{t('equipment.fields.condition')}</th>
                <th scope="col">{t('equipment.fields.working')}</th>
                <th scope="col">{t('equipment.fields.purchaseValue')}</th>
                <th scope="col">{t('equipment.fields.hires')}</th>
                <th scope="col">{t('shared.trustLabel')}</th>
                <th scope="col">{t('shared.actions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.id}>
                  <td><span className="font-medium">{r.label}</span><span className="block text-xs text-muted">{t.has(`vocab.equipmentType.${r.equipment_type}`) ? t(`vocab.equipmentType.${r.equipment_type}`) : r.equipment_type}{r.registration_no ? ` · ${r.registration_no}` : ''}</span></td>
                  <td>{[r.make, r.model].filter(Boolean).join(' ') || '—'}{r.specification ? <span className="block text-xs text-muted">{r.specification}</span> : null}</td>
                  <td>{r.condition ? t(`vocab.condition.${r.condition}`) : '—'}</td>
                  <td>
                    <span className="pill" data-tone={r.is_working ? 'ok' : 'bad'}>{t(r.is_working ? 'vocab.working.yes' : 'vocab.working.no')}</span>
                    {!r.is_working && r.not_working_reason ? <span className="block text-xs text-muted">{t.has(`vocab.reason.${r.not_working_reason}`) ? t(`vocab.reason.${r.not_working_reason}`) : r.not_working_reason}{r.not_working_note ? `: ${r.not_working_note}` : ''}</span> : null}
                  </td>
                  <td className="tabular">{rupees(locale, r.purchase_value)}</td>
                  <td className="tabular">{num(locale, r.hires_total)}</td>
                  <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
                  <td><RowActions s={s} district={district} type="equipment" removeType="equipment" id={r.id} title={r.label} editHref={`${base}/${r.id}`} back={base} row={r} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </ScrollRegion>
      )}
      <p className="text-xs text-muted">{t('equipment.unitNote')}</p>
    </section>
  );
}

async function Rates({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listRates(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/rates`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.rates')}>
      <Head title={t('record.tabs.rates')} intro={t('rates.intro')} addHref={add} addLabel={t('rates.add')} />
      {rows.length === 0 ? <EmptyState title={t('rates.empty')}><p>{t('rates.emptyHint')}</p></EmptyState> : (
        <ScrollRegion label={t('record.tabs.rates')}>
          <table className="data-table" data-testid="rate-table">
            <thead>
              <tr>
                <th scope="col">{t('rates.fields.service')}</th>
                <th scope="col">{t('rates.fields.rate')}</th>
                <th scope="col">{t('rates.fields.marketRate')}</th>
                <th scope="col">{t('rates.fields.check')}</th>
                <th scope="col">{t('rates.fields.period')}</th>
                <th scope="col">{t('rates.fields.approvedNote')}</th>
                <th scope="col">{t('shared.trustLabel')}</th>
                <th scope="col">{t('shared.actions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const service = `${t.has(`vocab.equipmentType.${r.equipment_type}`) ? t(`vocab.equipmentType.${r.equipment_type}`) : r.equipment_type} (${t(`vocab.unit.${r.charge_unit}`)})`;
                return (
                  <tr key={r.id}>
                    <td><span className="font-medium">{service}</span>{r.in_force ? <span className="block text-xs text-muted">{t('rates.inForce')}</span> : null}</td>
                    <td className="tabular">{t('rates.perUnit', { amount: rupees(locale, r.rate), unit: t(`vocab.unit.${r.charge_unit}`) })}</td>
                    <td className="tabular">{r.market_rate === null ? '—' : t('rates.perUnit', { amount: rupees(locale, r.market_rate), unit: t(`vocab.unit.${r.charge_unit}`) })}</td>
                    <td>{r.market_rate === null ? '—' : r.rate > r.market_rate
                      ? <span className="pill" data-tone="warn">{t('rates.aboveMarket')}</span>
                      : <span className="pill" data-tone="ok">{t('rates.atOrBelow')}</span>}</td>
                    <td className="tabular whitespace-nowrap">{formatDay(locale, r.effective_from)} – {r.effective_to ? formatDay(locale, r.effective_to) : t('rates.open')}</td>
                    <td>{r.approved_note ?? '—'}</td>
                    <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
                    <td><RowActions s={s} district={district} type="rate" removeType="rate" id={r.id} title={service} editHref={`${base}/${r.id}`} back={base} row={r} /></td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </section>
  );
}

async function Hires({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listHires(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/hires`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  const done = rows.filter((r) => r.status === 'completed');
  const total = (k: 'charges' | 'amount_received') => done.reduce((n, r) => n + r[k], 0);
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.hires')}>
      <Head title={t('record.tabs.hires')} intro={t('hires.intro')} addHref={add} addLabel={t('hires.add')} />
      {rows.length === 0 ? <EmptyState title={t('hires.empty')}><p>{t('hires.emptyHint')}</p></EmptyState> : (
        <ScrollRegion label={t('record.tabs.hires')}>
          <table className="data-table" data-testid="hire-table">
            <thead>
              <tr>
                <th scope="col">{t('hires.fields.date')}</th>
                <th scope="col">{t('hires.fields.equipment')}</th>
                <th scope="col">{t('hires.fields.quantity')}</th>
                <th scope="col">{t('hires.fields.charges')}</th>
                <th scope="col">{t('hires.fields.received')}</th>
                <th scope="col">{t('hires.fields.hirer')}</th>
                <th scope="col">{t('hires.fields.status')}</th>
                <th scope="col">{t('shared.trustLabel')}</th>
                <th scope="col">{t('shared.actions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const title = `${r.equipment_label ?? ''} · ${formatDay(locale, r.hire_date)}`;
                return (
                  <tr key={r.id}>
                    <td className="tabular whitespace-nowrap">{formatDay(locale, r.hire_date)}</td>
                    <td>{r.equipment_label ?? '—'}</td>
                    <td className="tabular whitespace-nowrap">
                      {t(`vocab.qty.${r.charge_unit}`, { n: num(locale, r.quantity), count: r.quantity })}
                      {r.rate !== null ? <span className="block text-xs text-muted">{t('rates.perUnit', { amount: rupees(locale, r.rate), unit: t(`vocab.unit.${r.charge_unit}`) })}</span> : null}
                    </td>
                    <td className="tabular">{rupees(locale, r.charges)}</td>
                    <td className="tabular">{rupees(locale, r.amount_received)}</td>
                    <td>{r.requester_name ?? '—'}{r.village_name_en ? <span className="block text-xs text-muted">{placeName(locale, r.village_name_en, r.village_name_te)}</span> : null}</td>
                    <td>{t(`vocab.hireStatus.${r.status}`)}</td>
                    <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
                    <td><RowActions s={s} district={district} type="hire" removeType="hire" id={r.id} title={title} editHref={`${base}/${r.id}`} back={base} row={r} /></td>
                  </tr>
                );
              })}
            </tbody>
            <tfoot>
              <tr>
                <th scope="row" colSpan={3} className="text-left">{t('hires.totals', { n: done.length })}</th>
                <td className="tabular font-semibold">{rupees(locale, total('charges'))}</td>
                <td className="tabular font-semibold" data-testid="hire-total-received">{rupees(locale, total('amount_received'))}</td>
                <td colSpan={4} />
              </tr>
            </tfoot>
          </table>
        </ScrollRegion>
      )}
      <p className="text-xs text-muted">{t('hires.privacyNote')}</p>
    </section>
  );
}

async function Maintenance({ s, district, id }: TabProps) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listMaintenance(s.be, district, id)]);
  const base = `/d/${district}/chc/centres/${id}/maintenance`;
  const add = s.permissions.has(CHC_PERMISSIONS.update) ? `${base}/new` : null;
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.maintenance')}>
      <Head title={t('record.tabs.maintenance')} intro={t('maintenance.intro')} addHref={add} addLabel={t('maintenance.add')} />
      {rows.length === 0 ? <EmptyState title={t('maintenance.empty')}><p>{t('maintenance.emptyHint')}</p></EmptyState> : (
        <ScrollRegion label={t('record.tabs.maintenance')}>
          <table className="data-table" data-testid="maintenance-table">
            <thead>
              <tr>
                <th scope="col">{t('maintenance.fields.startedOn')}</th>
                <th scope="col">{t('hires.fields.equipment')}</th>
                <th scope="col">{t('maintenance.fields.kind')}</th>
                <th scope="col">{t('maintenance.fields.description')}</th>
                <th scope="col">{t('maintenance.fields.downtime')}</th>
                <th scope="col">{t('maintenance.fields.cost')}</th>
                <th scope="col">{t('shared.trustLabel')}</th>
                <th scope="col">{t('shared.actions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const title = `${r.equipment_label ?? ''} · ${formatDay(locale, r.started_on)}`;
                return (
                  <tr key={r.id}>
                    <td className="tabular whitespace-nowrap">{formatDay(locale, r.started_on)}{r.completed_on ? null : <span className="block text-xs text-muted">{t('maintenance.inWorkshop')}</span>}</td>
                    <td>{r.equipment_label ?? '—'}</td>
                    <td>{t(`vocab.maintenanceKind.${r.kind}`)}</td>
                    <td>{r.description}{r.done_by ? <span className="block text-xs text-muted">{r.done_by}</span> : null}</td>
                    <td className="tabular">{r.downtime_days === null ? '—' : t('maintenance.days', { n: num(locale, r.downtime_days, 1), count: r.downtime_days })}</td>
                    <td className="tabular">{rupees(locale, r.cost)}</td>
                    <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
                    <td><RowActions s={s} district={district} type="maintenance" removeType="maintenance" id={r.id} title={title} editHref={`${base}/${r.id}`} back={base} row={r} /></td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </section>
  );
}

async function History({ s, district, id }: TabProps) {
  const [t, rows] = await Promise.all([getTranslations('chc'), centreHistory(s.be, district, id)]);
  return <AgriHistory rows={rows} typeLabel={(type) => (t.has(`shared.itemType.${type}`) ? t(`shared.itemType.${type}`) : type)} />;
}
