'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { figureErrorKey, formObject, parseFigureForm, verifyFormSchema } from '@/lib/figure-forms';
import { todayIST } from '@/lib/website-forms';
import { permissionOf } from '@/lib/nav';
import { createFigure, indicators, programmes, requireFigures, verifyFigure } from '@/server/dashboard';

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
  redirect(`/d/${district}/figures/${id}?done=created`);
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
