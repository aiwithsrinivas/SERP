'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError, type RevealedContact } from '@serp/db';
import type { z } from 'zod';
import {
  buyerFormSchema, commodityFormSchema, enquiryFormSchema, lotFormSchema, lotStepSchema, marketErrorKey, marketFieldErrors, marketFormObject,
  matchFormSchema, noteStepSchema, producerFormSchema, reasonSchema, revealSchema, safeMarketPath, stageStepSchema,
} from '@/lib/market-forms';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import type { Backend } from '@/server/backend';
import {
  addMatch, addProducer, checkBuyer, introduce, lotStep, removeLot, removeMatch, removeProducer, requireMarket, revealContact, saveBuyer,
  saveCommodity, saveEnquiry, saveLot, setStage,
} from '@/server/market';

/**
 * Buyer-hub server actions. Each one validates with Zod, re-checks the district and the permission on the server and calls
 * one portal.mkt_* function; the database decides (RLS + the guards) and its refusal is shown as a plain message, never
 * the SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface MarketFormState {
  error?: string;
  fields?: Record<string, string>;
  contact?: RevealedContact;
}

const failure = (error: unknown): MarketFormState => ({
  error: error instanceof RpcError ? marketErrorKey(error.code, error.message) : 'market.errors.unavailable',
});
const param = (error: unknown) => (failure(error).error ?? 'market.errors.unavailable').replace('market.errors.', '');
const root = (d: string) => `/d/${d}/market`;

async function run<S extends z.ZodType<{ district: string }>>(
  schema: S, formData: FormData, permission: string, save: (be: Backend, input: z.infer<S>) => Promise<string>,
  target: (input: z.infer<S>, id: string) => string, lists: readonly string[] = [],
): Promise<MarketFormState> {
  const parsed = schema.safeParse(marketFormObject(formData, lists));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const input = parsed.data;
  const s = await requireMarket(input.district, permission);
  let id: string;
  try {
    id = await save(s.be, input);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(root(input.district), 'layout');
  redirect(target(input, id));
}

export async function saveCommodityAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  return run(commodityFormSchema, formData, MKT_PERMISSIONS.commodityManage, saveCommodity, (f) => `${root(f.district)}/commodities?saved=1`);
}

export async function saveLotAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const creating = !formData.get('id');
  return run(lotFormSchema, formData, creating ? MKT_PERMISSIONS.lotCreate : MKT_PERMISSIONS.lotUpdate, saveLot,
    (f, id) => `${root(f.district)}/lots/${id}?saved=1`, ['months']);
}

export async function saveBuyerAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  return run(buyerFormSchema, formData, MKT_PERMISSIONS.buyerManage, saveBuyer, (f, id) => `${root(f.district)}/buyers/${id}?saved=1`);
}

export async function saveEnquiryAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const creating = !formData.get('id');
  return run(enquiryFormSchema, formData, creating ? MKT_PERMISSIONS.enquiryCreate : MKT_PERMISSIONS.enquiryUpdate, saveEnquiry,
    (f, id) => `${root(f.district)}/enquiries/${id}?saved=1`);
}

export async function addProducerAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  return run(producerFormSchema, formData, MKT_PERMISSIONS.lotUpdate, addProducer,
    (f) => `${root(f.district)}/lots/${f.lotId}/producers?done=producer`);
}

export async function addMatchAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  return run(matchFormSchema, formData, MKT_PERMISSIONS.enquiryMatch, addMatch,
    (f) => `${root(f.district)}/enquiries/${f.enquiryId}?done=matched#matches`);
}

/** Check, uncheck, publish or withdraw a lot; the result (or the refusal) is shown by the lot page it returns to. */
export async function lotStepAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = lotStepSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, step, note } = parsed.data;
  const s = await requireMarket(district, step === 'publish' || step === 'withdraw' ? MKT_PERMISSIONS.lotPublish : MKT_PERMISSIONS.lotCheck);
  let refused: string | null = null;
  try {
    await lotStep(s.be, district, id, step, note);
  } catch (error) {
    refused = param(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${root(district)}/lots/${id}?${refused ? `error=${refused}` : `done=${step}`}`);
}

export async function removeLotAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = reasonSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, reason } = parsed.data;
  const s = await requireMarket(district, MKT_PERMISSIONS.lotUpdate);
  try {
    await removeLot(s.be, district, id, reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${root(district)}/lots?done=removed`);
}

export async function removeProducerAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = reasonSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, reason, back } = parsed.data;
  const s = await requireMarket(district, MKT_PERMISSIONS.lotUpdate);
  try {
    await removeProducer(s.be, district, id, reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${safeMarketPath(district, back)}?done=producer_removed`);
}

export async function removeMatchAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = reasonSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, reason, back } = parsed.data;
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryMatch);
  try {
    await removeMatch(s.be, district, id, reason);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${safeMarketPath(district, back)}?done=match_removed`);
}

export async function checkBuyerAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = noteStepSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, note } = parsed.data;
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryUpdate);
  let refused: string | null = null;
  try {
    await checkBuyer(s.be, district, id, note);
  } catch (error) {
    refused = param(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${root(district)}/enquiries/${id}?${refused ? `error=${refused}` : 'done=buyer_checked'}`);
}

export async function introduceAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = noteStepSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, note } = parsed.data;
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryReveal);
  let refused: string | null = null;
  try {
    await introduce(s.be, district, id, note);
  } catch (error) {
    refused = param(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${root(district)}/enquiries/${id}?${refused ? `error=${refused}` : 'done=introduced'}`);
}

export async function stageAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = stageStepSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check', fields: marketFieldErrors(parsed.error) };
  const { district, id, stage, note } = parsed.data;
  const s = await requireMarket(district, stage === 'closed' ? MKT_PERMISSIONS.enquiryUpdate : MKT_PERMISSIONS.enquiryMatch);
  let refused: string | null = null;
  try {
    await setStage(s.be, district, id, stage, note);
  } catch (error) {
    refused = param(error);
  }
  revalidatePath(root(district), 'layout');
  redirect(`${root(district)}/enquiries/${id}?${refused ? `error=${refused}` : 'done=stage'}`);
}

/** Shows the full contact of an enquiry or buyer on its record (audited in the database: mkt_contact_viewed). */
export async function revealContactAction(_prev: MarketFormState, formData: FormData): Promise<MarketFormState> {
  const parsed = revealSchema.safeParse(marketFormObject(formData));
  if (!parsed.success) return { error: 'market.errors.check' };
  const { district, kind, id } = parsed.data;
  const s = await requireMarket(district, kind === 'enquiry' ? MKT_PERMISSIONS.enquiryRead : MKT_PERMISSIONS.buyerRead);
  try {
    return { contact: await revealContact(s.be, district, kind, id) };
  } catch (error) {
    return failure(error);
  }
}
