'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError, templateSchema } from '@serp/db';
import { FileProblem } from '@/lib/exchange-file';
import {
  batchFormSchema, decideFormSchema, errorParam, exchangeErrorKey, fileProblemKey, readMapping, rollbackFormSchema, uploadFormSchema,
} from '@/lib/exchange-forms';
import { formObject } from '@/lib/institutions-forms';
import { EXCHANGE_PERMISSIONS } from '@/lib/institutions-view';
import {
  commitBatch, decideRow, discardBatch, listBatches, listTemplates, mapBatch, requireExchange, rollbackBatch, uploadBatch,
} from '@/server/exchange';
import { parseUpload } from '@/server/exchange-upload';

/**
 * Data Exchange server actions. The file is parsed HERE, on the server (size, kind, zip-bomb guard, first worksheet or
 * UTF-8 CSV, row and cell limits); the database stages, maps, validates, matches, commits and rolls back. Each action
 * re-checks the district and its permission; refusals become plain messages, never SQL text (GOVERNMENT_COMPLIANCE §3).
 */
export interface ExchangeFormState {
  error?: string;
  fields?: Record<string, string>;
  detail?: string;
}

const failure = (error: unknown): ExchangeFormState => ({
  error: error instanceof RpcError ? exchangeErrorKey(error.code, error.message) : 'exchange.errors.unavailable',
});

const batchPath = (district: string, batch: string) => `/d/${district}/exchange/batches/${batch}`;

export async function uploadAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  const parsed = uploadFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'exchange.errors.invalid', fields: { template: 'exchange.validation.chooseTemplate' } };
  const { district, template, source } = parsed.data;
  const s = await requireExchange(district, EXCHANGE_PERMISSIONS.run);
  const file = formData.get('file');
  if (!(file instanceof File) || file.size === 0) return { error: 'exchange.fileProblems.empty', fields: { file: 'exchange.fileProblems.empty' } };
  let batchId: string;
  try {
    const upload = await parseUpload(file, { maxBytes: s.overview.limits.max_bytes, maxRows: s.overview.limits.max_rows });
    batchId = await uploadBatch(s.be, district, template, source, upload);
  } catch (error) {
    if (error instanceof FileProblem) {
      return { error: fileProblemKey(error), fields: { file: fileProblemKey(error) }, detail: error.code === 'duplicate_header' ? error.message : undefined };
    }
    return failure(error);
  }
  revalidatePath(`/d/${district}/exchange`, 'layout');
  redirect(batchPath(district, batchId));
}

export async function mapAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  const parsed = batchFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'exchange.errors.invalid' };
  const { district, batch } = parsed.data;
  const s = await requireExchange(district, EXCHANGE_PERMISSIONS.run);
  const [b] = await listBatches(s.be, district, batch);
  if (!b) return { error: 'exchange.errors.not_found' };
  const template = (await listTemplates(s.be, district)).find((t) => t.code === b.template_code);
  if (!template) return { error: 'exchange.errors.not_found' };
  const result = readMapping(formData, templateSchema.shape.columns.parse(template.columns), b.headers);
  if (!result.ok) return { error: 'exchange.errors.mapping', fields: result.errors };
  try {
    await mapBatch(s.be, district, batch, result.mapping);
  } catch (error) {
    return failure(error);
  }
  revalidatePath(`/d/${district}/exchange`, 'layout');
  redirect(`${batchPath(district, batch)}?done=validated`);
}

async function step(formData: FormData, run: (district: string, batch: string) => Promise<void>, done: string): Promise<ExchangeFormState> {
  const parsed = batchFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'exchange.errors.invalid' };
  const { district, batch } = parsed.data;
  let refused: string | null = null;
  try {
    await run(district, batch);
  } catch (error) {
    refused = (failure(error).error ?? 'exchange.errors.unavailable').replace('exchange.errors.', '');
  }
  revalidatePath(`/d/${district}/exchange`, 'layout');
  revalidatePath(`/d/${district}/institutions`, 'layout');
  // Registers the import templates write into (CHC, IFC, entrepreneurs, targets, figures and the home tiles).
  for (const section of ['chc', 'ifc', 'entrepreneurs', 'projects', 'targets', 'figures', 'schemes']) revalidatePath(`/d/${district}/${section}`, 'layout');
  revalidatePath(`/d/${district}`);
  redirect(refused && errorParam(refused) ? `${batchPath(district, batch)}?error=${refused}` : `${batchPath(district, batch)}?done=${done}`);
}

export async function decideAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  const parsed = decideFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'exchange.errors.invalid' };
  const { district, batch, row, decision } = parsed.data;
  return step(formData, async () => {
    const s = await requireExchange(district);
    await decideRow(s.be, district, batch, row, decision);
  }, row ? 'decided' : 'skipped_all');
}

export async function commitAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  return step(formData, async (district, batch) => {
    const s = await requireExchange(district, EXCHANGE_PERMISSIONS.commit);
    await commitBatch(s.be, district, batch);
  }, 'committed');
}

export async function discardAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  return step(formData, async (district, batch) => {
    const s = await requireExchange(district, EXCHANGE_PERMISSIONS.run);
    await discardBatch(s.be, district, batch);
  }, 'discarded');
}

export async function rollbackAction(_prev: ExchangeFormState, formData: FormData): Promise<ExchangeFormState> {
  const parsed = rollbackFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'exchange.errors.invalid', fields: { reason: 'exchange.validation.reasonRequired' } };
  const { reason } = parsed.data;
  return step(formData, async (district, batch) => {
    const s = await requireExchange(district, EXCHANGE_PERMISSIONS.commit);
    await rollbackBatch(s.be, district, batch, reason);
  }, 'rolled_back');
}
