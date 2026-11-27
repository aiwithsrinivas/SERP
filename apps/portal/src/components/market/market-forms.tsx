'use client';

import Link from 'next/link';
import { useActionState, useState, type ReactNode } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import {
  BUYER_TYPES, ENQUIRY_CHANNELS, LOT_KINDS, LOT_STAGES, MONTHS, QTY_PERIODS, type BuyerRow, type CommodityRow, type EnquiryRow, type LotKind,
  type LotRow,
} from '@serp/db/market';
import { Notice } from '@/components/notice';
import { PlacePicker, type PlaceOption } from '@/components/agri/place-picker';
import { Bilingual, SelectInput, TextArea, TextInput } from '@/components/website/fields';
import { submitWithoutReset } from '@/components/website/use-submit';
import {
  saveBuyerAction, saveCommodityAction, saveEnquiryAction, saveLotAction, type MarketFormState,
} from '@/app/actions/market';

const str = (v: number | null | undefined) => (v === null || v === undefined ? '' : String(v));

function useFieldError(state: MarketFormState) {
  const t = useTranslations();
  return (name: string) => (state.fields?.[name] ? t(state.fields[name]) : null);
}

/** Common frame: the refusal as a plain message, hidden identity fields, Save / Cancel. */
function Shell({ state, pending, district, item, cancelHref, note, children }: {
  state: MarketFormState; pending: boolean; district: string; item: { id: string; row_version: number } | null; cancelHref: string;
  note?: string; children: ReactNode;
}) {
  const t = useTranslations();
  return (
    <>
      {state.error ? <Notice tone="error">{t(state.error)}</Notice> : null}
      <input type="hidden" name="district" value={district} />
      {item ? (
        <>
          <input type="hidden" name="id" value={item.id} />
          <input type="hidden" name="rowVersion" value={String(item.row_version)} />
        </>
      ) : null}
      <div className="grid min-w-0 gap-4">
        {children}
        {note ? <p className="text-sm text-muted">{note}</p> : null}
        <div className="flex flex-wrap gap-3">
          <button type="submit" className="btn btn-primary" disabled={pending} aria-busy={pending}>{t('market.shared.save')}</button>
          <Link href={cancelHref} className="btn btn-ghost">{t('market.shared.cancel')}</Link>
        </div>
      </div>
    </>
  );
}

/** A commodity of the platform register (State Admin / Super Admin). Code and kind are fixed once saved. */
export function CommodityForm({ district, item, cancelHref }: { district: string; item: CommodityRow | null; cancelHref: string }) {
  const t = useTranslations('market');
  const tf = useTranslations('website.form');
  const [state, action, pending] = useActionState<MarketFormState, FormData>(saveCommodityAction, {});
  const err = useFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="commodity-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} note={t('commodities.formNote')}>
        <div className="grid gap-4 sm:grid-cols-2">
          {item ? (
            <>
              <p className="text-sm"><span className="font-medium">{t('commodities.fields.code')}: </span><code>{item.code}</code></p>
              <p className="text-sm"><span className="font-medium">{t('commodities.fields.kind')}: </span>{t(`vocab.kind.${item.kind}`)}</p>
            </>
          ) : (
            <>
              <TextInput name="code" label={t('commodities.fields.code')} hint={t('commodities.fields.codeHint')} required maxLength={40} error={err('code')} />
              <SelectInput name="kind" label={t('commodities.fields.kind')} required emptyLabel="—"
                options={LOT_KINDS.map((v) => ({ value: v, label: t(`vocab.kind.${v}`) }))} error={err('kind')} />
            </>
          )}
        </div>
        <Bilingual enTitle={tf('english')} teTitle={tf('telugu')}
          en={<TextInput name="nameEn" label={t('commodities.fields.name')} langLabel={tf('english')} required maxLength={120} defaultValue={item?.name_en} error={err('nameEn')} />}
          te={<TextInput name="nameTe" label={t('commodities.fields.name')} langLabel={tf('telugu')} lang="te" maxLength={120} defaultValue={item?.name_te} error={err('nameTe')} />}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="sourceNote" label={t('commodities.fields.source')} hint={t('commodities.fields.sourceHint')} maxLength={300}
            defaultValue={item?.source_note} error={err('sourceNote')} />
          <TextInput name="sortOrder" inputMode="numeric" label={t('commodities.fields.order')} defaultValue={str(item?.sort_order ?? 100)} error={err('sortOrder')} />
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" name="active" defaultChecked={item ? item.record_status === 'active' : true} />
          {t('commodities.fields.active')}
        </label>
      </Shell>
    </form>
  );
}

/**
 * A buyer lot: kind and commodity (fixed once saved), the internal place (never public), the quantity rule (a range for an
 * expected harvest, exact tonnes for stock in hand, a capacity for a service), months, quality and packing.
 */
export function LotForm({ district, item, commodities, mandals, villages, placeMandalId, placeVillageId, cancelHref, defaultYear }: {
  district: string; item: LotRow | null; commodities: CommodityRow[]; mandals: PlaceOption[]; villages: PlaceOption[];
  placeMandalId: string | null; placeVillageId: string | null; cancelHref: string; defaultYear: number;
}) {
  const t = useTranslations('market');
  const locale = useLocale();
  const [state, action, pending] = useActionState<MarketFormState, FormData>(saveLotAction, {});
  const err = useFieldError(state);
  const [kind, setKind] = useState<LotKind>(item?.kind ?? 'produce');
  const [stage, setStage] = useState<string>(item?.stage ?? 'expected');
  const ofKind = commodities.filter((c) => c.kind === kind && (c.record_status === 'active' || c.id === item?.commodity_id));
  const months = new Set(item?.months ?? []);
  const monthLabel = (m: number) => new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { month: 'long', timeZone: 'UTC' }).format(new Date(Date.UTC(2024, m - 1, 1)));
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="lot-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} note={t('lot.form.note')}>
        <div className="grid gap-4 sm:grid-cols-2">
          {item ? (
            <>
              <input type="hidden" name="kind" value={item.kind} />
              <input type="hidden" name="commodityId" value={item.commodity_id} />
              <p className="text-sm"><span className="font-medium">{t('lot.fields.kind')}: </span>{t(`vocab.kind.${item.kind}`)}</p>
              <p className="text-sm"><span className="font-medium">{t('lot.fields.commodity')}: </span>{item.commodity_name_en}</p>
            </>
          ) : (
            <>
              <div className="grid gap-1.5">
                <label htmlFor="f-kind" className="text-sm font-medium">{t('lot.fields.kind')}</label>
                <select id="f-kind" name="kind" className="input" value={kind} onChange={(e) => setKind(e.target.value as LotKind)}>
                  {LOT_KINDS.map((v) => <option key={v} value={v}>{t(`vocab.kind.${v}`)}</option>)}
                </select>
              </div>
              <SelectInput key={kind} name="commodityId" label={t('lot.fields.commodity')} hint={t('lot.fields.commodityHint')} required emptyLabel="—"
                options={ofKind.map((c) => ({ value: c.id, label: locale === 'te' && c.name_te ? c.name_te : c.name_en }))}
                error={err('commodityId')} />
            </>
          )}
          <TextInput name="variety" label={t('lot.fields.variety')} hint={t('lot.fields.varietyHint')} maxLength={120} defaultValue={item?.variety} error={err('variety')} />
          <TextInput name="seasonYear" inputMode="numeric" label={t('lot.fields.seasonYear')} required maxLength={4}
            defaultValue={String(item?.season_year ?? defaultYear)} error={err('seasonYear')} />
        </div>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('lot.fields.quantity')}</legend>
          <p className="text-xs text-muted" id="qty-rule">{t('lot.form.quantityRule')}</p>
          {kind === 'service' ? (
            <TextInput name="capacityText" label={t('lot.fields.capacity')} hint={t('lot.fields.capacityHint')} required maxLength={300}
              defaultValue={item?.capacity_text} error={err('capacityText')} />
          ) : (
            <>
              <div className="flex flex-wrap gap-4" role="radiogroup" aria-labelledby="stage-label" aria-describedby="qty-rule">
                <span id="stage-label" className="w-full text-sm font-medium">{t('lot.fields.stage')}</span>
                {LOT_STAGES.map((v) => (
                  <label key={v} className="flex items-center gap-2 text-sm">
                    <input type="radio" name="stage" value={v} checked={stage === v} onChange={() => setStage(v)} />
                    {t(`vocab.stage.${v}`)}
                  </label>
                ))}
              </div>
              {err('stage') ? <p className="field-error">{err('stage')}</p> : null}
              {stage === 'expected' ? (
                <div className="grid gap-4 sm:grid-cols-2">
                  <TextInput name="qtyLow" inputMode="decimal" label={t('lot.fields.qtyLow')} required defaultValue={str(item?.qty_low_t)} error={err('qtyLow')} />
                  <TextInput name="qtyHigh" inputMode="decimal" label={t('lot.fields.qtyHigh')} required defaultValue={str(item?.qty_high_t)} error={err('qtyHigh')} />
                </div>
              ) : (
                <TextInput name="qty" inputMode="decimal" label={t('lot.fields.qty')} hint={t('lot.fields.qtyHint')} required defaultValue={str(item?.qty_t)} error={err('qty')} />
              )}
              <SelectInput name="qtyPer" label={t('lot.fields.qtyPer')} hint={t('lot.fields.qtyPerHint')} emptyLabel={t('vocab.qtyPer.once')}
                defaultValue={item?.qty_per} options={QTY_PERIODS.map((v) => ({ value: v, label: t(`vocab.qtyPer.${v}`) }))} error={err('qtyPer')} />
            </>
          )}
        </fieldset>
        <fieldset className="grid gap-2 rounded-[var(--radius-control)] border border-border-subtle p-3" aria-describedby={err('months') ? 'months-error' : undefined}>
          <legend className="px-1 text-sm font-semibold">{t('lot.fields.months')} <span aria-hidden="true" className="text-muted">*</span></legend>
          <div className="mkt-months">
            {MONTHS.map((m) => (
              <label key={m} className="flex items-center gap-2 text-sm">
                <input type="checkbox" name="months" value={String(m)} defaultChecked={months.has(m)} />
                {monthLabel(m)}
              </label>
            ))}
          </div>
          {err('months') ? <p id="months-error" className="field-error">{err('months')}</p> : null}
        </fieldset>
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="grade" label={t('lot.fields.grade')} hint={t('lot.fields.gradeHint')} maxLength={120} defaultValue={item?.grade} error={err('grade')} />
          <TextInput name="packing" label={t('lot.fields.packing')} maxLength={200} defaultValue={item?.packing} error={err('packing')} />
        </div>
        <TextArea name="certifications" label={t('lot.fields.certifications')} hint={t('lot.fields.certificationsHint')} rows={3}
          defaultValue={item?.certifications.join('\n')} error={err('certifications')} />
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('lot.fields.internal')}</legend>
          <p className="text-xs text-muted">{t('lot.form.internalNote')}</p>
          <PlacePicker district={district} mandals={mandals} villages={villages} mandalId={placeMandalId} villageId={placeVillageId} required
            mandalLabel={t('lot.fields.mandal')} villageLabel={t('lot.fields.village')} mandalError={err('mandalId')} />
          <TextArea name="notes" label={t('lot.fields.notes')} rows={3} maxLength={2000} defaultValue={item?.notes} error={err('notes')} />
        </fieldset>
        <TextInput name="linkPage" label={t('lot.fields.linkPage')} hint={t('lot.fields.linkPageHint')} maxLength={40} defaultValue={item?.link_page} error={err('linkPage')} />
      </Shell>
    </form>
  );
}

/** A buyer organisation. Contact fields stay empty on change: an empty field keeps the stored (masked) value. */
export function BuyerForm({ district, item, cancelHref }: { district: string; item: BuyerRow | null; cancelHref: string }) {
  const t = useTranslations('market');
  const [state, action, pending] = useActionState<MarketFormState, FormData>(saveBuyerAction, {});
  const err = useFieldError(state);
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="buyer-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} note={t('buyers.formNote')}>
        <div className="grid gap-4 sm:grid-cols-2">
          <TextInput name="name" label={t('buyers.fields.name')} required maxLength={200} defaultValue={item?.name} error={err('name')} />
          <SelectInput name="buyerType" label={t('buyers.fields.type')} required defaultValue={item?.buyer_type ?? 'trader'}
            options={BUYER_TYPES.map((v) => ({ value: v, label: t(`vocab.buyerType.${v}`) }))} error={err('buyerType')} />
          <TextInput name="place" label={t('buyers.fields.place')} maxLength={200} defaultValue={item?.place} error={err('place')} />
          <TextInput name="website" type="url" label={t('buyers.fields.website')} hint={t('buyers.fields.websiteHint')} maxLength={300} defaultValue={item?.website} error={err('website')} />
        </div>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('shared.contact')}</legend>
          <p className="text-xs text-muted">{item ? t('shared.contactKeep') : t('buyers.contactHint')}</p>
          <div className="grid gap-4 sm:grid-cols-2">
            <TextInput name="contactPhone" type="tel" inputMode="tel" label={t('shared.phone')} maxLength={20} error={err('contactPhone')}
              hint={item?.contact_phone_masked ? t('shared.stored', { value: item.contact_phone_masked }) : undefined} />
            <TextInput name="contactEmail" type="email" inputMode="email" label={t('shared.email')} maxLength={200} error={err('contactEmail')}
              hint={item?.contact_email_masked ? t('shared.stored', { value: item.contact_email_masked }) : undefined} />
          </div>
        </fieldset>
        <TextArea name="notes" label={t('buyers.fields.notes')} rows={3} maxLength={2000} defaultValue={item?.notes} error={err('notes')} />
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" name="active" defaultChecked={item ? item.record_status === 'active' : true} />
          {t('buyers.fields.active')}
        </label>
      </Shell>
    </form>
  );
}

/** A purchase enquiry the DRDA received (staff entry only in slice 1; no public form). */
export function EnquiryForm({ district, item, lots, commodities, buyers, cancelHref, today, presetLotId }: {
  district: string; item: EnquiryRow | null; lots: { id: string; label: string }[]; commodities: CommodityRow[];
  buyers: { id: string; label: string }[]; cancelHref: string; today: string; presetLotId: string | null;
}) {
  const t = useTranslations('market');
  const locale = useLocale();
  const [state, action, pending] = useActionState<MarketFormState, FormData>(saveEnquiryAction, {});
  const err = useFieldError(state);
  const locked = item !== null && item.stage !== 'enquiry';
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-4" noValidate data-testid="enquiry-form">
      <Shell state={state} pending={pending} district={district} item={item} cancelHref={cancelHref} note={t('enquiry.form.note')}>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('enquiry.form.what')}</legend>
          {locked ? (
            <>
              <input type="hidden" name="lotId" value={item.lot_id ?? ''} />
              <input type="hidden" name="commodityId" value={item.commodity_id} />
              <p className="text-sm">{item.lot_code ?? item.commodity_name_en}</p>
              <p className="text-xs text-muted">{t('enquiry.form.lotLocked')}</p>
            </>
          ) : (
            <div className="grid gap-4 sm:grid-cols-2">
              <SelectInput name="lotId" label={t('enquiry.fields.lot')} hint={t('enquiry.fields.lotHint')} emptyLabel={t('enquiry.fields.noLot')}
                defaultValue={item?.lot_id ?? presetLotId} options={lots.map((l) => ({ value: l.id, label: l.label }))} error={err('lotId')} />
              <SelectInput name="commodityId" label={t('enquiry.fields.commodity')} hint={t('enquiry.fields.commodityHint')} emptyLabel="—"
                defaultValue={item?.lot_id ? null : item?.commodity_id} error={err('commodityId')}
                options={commodities.map((c) => ({ value: c.id, label: locale === 'te' && c.name_te ? c.name_te : c.name_en }))} />
            </div>
          )}
          <div className="grid gap-4 sm:grid-cols-3">
            <TextInput name="quantityT" inputMode="decimal" label={t('enquiry.fields.quantity')} defaultValue={str(item?.quantity_t)} error={err('quantityT')} />
            <TextInput name="preferredFrom" type="date" label={t('enquiry.fields.from')} defaultValue={item?.preferred_from} error={err('preferredFrom')} />
            <TextInput name="preferredTo" type="date" label={t('enquiry.fields.to')} defaultValue={item?.preferred_to} error={err('preferredTo')} />
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <TextInput name="deliveryPlace" label={t('enquiry.fields.deliveryPlace')} maxLength={200} defaultValue={item?.delivery_place} error={err('deliveryPlace')} />
            <TextInput name="qualityRequirements" label={t('enquiry.fields.quality')} maxLength={1000} defaultValue={item?.quality_requirements} error={err('qualityRequirements')} />
          </div>
        </fieldset>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('enquiry.form.who')}</legend>
          <div className="grid gap-4 sm:grid-cols-2">
            <TextInput name="organisation" label={t('enquiry.fields.organisation')} required maxLength={200} defaultValue={item?.organisation} error={err('organisation')} />
            <SelectInput name="buyerType" label={t('buyers.fields.type')} required defaultValue={item?.buyer_type ?? 'trader'}
              options={BUYER_TYPES.map((v) => ({ value: v, label: t(`vocab.buyerType.${v}`) }))} error={err('buyerType')} />
            <SelectInput name="buyerId" label={t('enquiry.fields.buyer')} hint={t('enquiry.fields.buyerHint')} emptyLabel={t('enquiry.fields.noBuyer')}
              defaultValue={item?.buyer_id} options={buyers.map((b) => ({ value: b.id, label: b.label }))} error={err('buyerId')} />
            <SelectInput name="channel" label={t('enquiry.fields.channel')} required defaultValue={item?.channel ?? 'phone'}
              options={ENQUIRY_CHANNELS.map((v) => ({ value: v, label: t(`vocab.channel.${v}`) }))} error={err('channel')} />
            <TextInput name="receivedOn" type="date" label={t('enquiry.fields.received')} required max={today} defaultValue={item?.received_on ?? today} error={err('receivedOn')} />
          </div>
        </fieldset>
        <fieldset className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <legend className="px-1 text-sm font-semibold">{t('shared.contact')}</legend>
          <p className="text-xs text-muted">{item ? t('shared.contactKeep') : t('enquiry.form.contactHint')}</p>
          <div className="grid gap-4 sm:grid-cols-3">
            <TextInput name="contactName" label={t('enquiry.fields.contactName')} maxLength={120} error={err('contactName')}
              hint={item?.contact_name_masked ? t('shared.stored', { value: item.contact_name_masked }) : undefined} />
            <TextInput name="contactPhone" type="tel" inputMode="tel" label={t('shared.phone')} maxLength={20} error={err('contactPhone')}
              hint={item?.contact_phone_masked ? t('shared.stored', { value: item.contact_phone_masked }) : undefined} />
            <TextInput name="contactEmail" type="email" inputMode="email" label={t('shared.email')} maxLength={200} error={err('contactEmail')}
              hint={item?.contact_email_masked ? t('shared.stored', { value: item.contact_email_masked }) : undefined} />
          </div>
          {item ? null : (
            <div className="grid gap-1">
              <label className="flex items-start gap-2 text-sm">
                <input type="checkbox" name="consent" aria-invalid={err('consent') ? true : undefined} aria-describedby={err('consent') ? 'consent-error' : undefined} />
                <span>{t('enquiry.fields.consent')}</span>
              </label>
              {err('consent') ? <p id="consent-error" className="field-error">{err('consent')}</p> : null}
            </div>
          )}
        </fieldset>
        <TextArea name="notes" label={t('enquiry.fields.notes')} rows={3} maxLength={2000} defaultValue={item?.notes} error={err('notes')} />
      </Shell>
    </form>
  );
}
