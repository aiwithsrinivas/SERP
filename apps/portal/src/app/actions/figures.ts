'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { SECTOR_CODES } from '@serp/db/dashboard';
import {
  figureErrorKey, formObject, parseCorrectForm, parseFigureForm, safeFrom, verifyFormSchema, withdrawFormSchema,
} from '@/lib/figure-forms';
import { todayIST } from '@/lib/website-forms';
import { permissionOf } from '@/lib/nav';
import {
  aggregateRows, correctFigure, createFigure, indicators, programmes, requireFigures, verifyFigure, withdrawFigure,
} from '@/server/dashboard';

/**
 * Aggregate figures server actions. Each one validates on the server (against the indicator registry, not the browser),
 * re-checks the district and the section permission, and calls one portal.aggregate_* function; the database decides
 * (RLS + proj.tg_aggregate_guard) and its refusal is shown as a plain message, never the SQL text.
 */
export interface FigureFormState {
  error?: string;
  fields?: Record<string, string>;
}

export async function createFigureAction(_prev: FigureFormState, formData: FormData): Promise<FigureFormState> {
  const raw = formObject(formData);
  const district = raw.district ?? '';
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  const [registry, progs] = await Promise.all([indicators(s.be), programmes(s.be)]);
  const indicator = registry.find((i) => i.code === raw.indicatorCode) ?? null;
  const parsed = parseFigureForm(raw, indicator, {
    today: todayIST(), programmes: new Set(progs.map((p) => p.code)), sectors: new Set(SECTOR_CODES),
  });
  if (!parsed.ok) return { error: 'programmes.errors.invalid', fields: parsed.fields };
  let id: string;
  try {
    id = await createFigure(s.be, parsed.data);
  } catch (error) {
    return { error: error instanceof RpcError ? figureErrorKey(error.code, error.message) : 'programmes.errors.unavailable' };
  }
  revalidatePath(`/d/${district}`, 'layout');
  const from = safeFrom(district, raw.from);
  redirect(`/d/${district}/figures/${id}?done=created${from ? `&from=${encodeURIComponent(from)}` : ''}`);
}

export async function verifyFigureAction(_prev: FigureFormState, formData: FormData): Promise<FigureFormState> {
  const parsed = verifyFormSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'programmes.errors.invalid' };
  const { district, id, rowVersion } = parsed.data;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  let refused: string | null = null;
  try {
    await verifyFigure(s.be, district, id, rowVersion);
  } catch (error) {
    refused = error instanceof RpcError ? figureErrorKey(error.code, error.message) : 'programmes.errors.unavailable';
  }
  revalidatePath(`/d/${district}`, 'layout');
  // The page reloads with the latest version either way (a stale version is refused, then shown fresh).
  redirect(refused ? `/d/${district}/figures/${id}?error=${refused.replace('programmes.errors.', '')}` : `/d/${district}/figures/${id}?done=verified`);
}

/** Correct a REPORTED figure in place (value, as-of, period, source). Indicator and breakdown come from the row. */
export async function correctFigureAction(_prev: FigureFormState, formData: FormData): Promise<FigureFormState> {
  const raw = formObject(formData);
  const district = raw.district ?? '';
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  if (!s.home.can.figures_create) return { error: 'programmes.errors.forbidden' };
  const id = raw.id ?? '';
  const [registry, rows] = await Promise.all([indicators(s.be), /^[0-9a-f-]{36}$/i.test(id) ? aggregateRows(s.be, district, 'all', id) : Promise.resolve([])]);
  const row = rows[0];
  if (!row) return { error: 'programmes.errors.forbidden' };
  const parsed = parseCorrectForm(raw, registry.find((i) => i.code === row.indicator_code) ?? null, row, { today: todayIST() });
  if (!parsed.ok) return { error: 'programmes.errors.invalid', fields: parsed.fields };
  try {
    await correctFigure(s.be, parsed.data);
  } catch (error) {
    return { error: error instanceof RpcError ? figureErrorKey(error.code, error.message) : 'programmes.errors.unavailable' };
  }
  revalidatePath(`/d/${district}`, 'layout');
  redirect(`/d/${district}/figures/${row.id}?done=corrected`);
}

/** Withdraw an active figure with a reason (the database decides who may: create for reported, verify for verified). */
export async function withdrawFigureAction(_prev: FigureFormState, formData: FormData): Promise<FigureFormState> {
  const parsed = withdrawFormSchema.safeParse(formObject(formData));
  if (!parsed.success) {
    const reason = parsed.error.issues.find((i) => i.path[0] === 'reason');
    return { error: 'programmes.errors.invalid', ...(reason ? { fields: { reason: reason.message } } : {}) };
  }
  const { district, id, rowVersion, reason } = parsed.data;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  try {
    await withdrawFigure(s.be, district, id, rowVersion, reason);
  } catch (error) {
    return { error: error instanceof RpcError ? figureErrorKey(error.code, error.message) : 'programmes.errors.unavailable' };
  }
  revalidatePath(`/d/${district}`, 'layout');
  redirect(`/d/${district}/figures/${id}?done=withdrawn`);
}
