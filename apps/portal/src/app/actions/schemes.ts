'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { RpcError } from '@serp/db';
import { SECTOR_CODES } from '@serp/db/dashboard';
import { targetYears } from '@serp/db/schemes';
import { formObject } from '@/lib/figure-forms';
import {
  parseCatalogueForm, parseDistrictSetting, parseTargetForm, schemeErrorKey, verifyTargetSchema,
} from '@/lib/scheme-forms';
import { mandalOptions } from '@/server/agri-places';
import { indicators } from '@/server/dashboard';
import {
  requireSchemes, saveCatalogue, saveTarget, schemeCatalogue, setDistrictScheme, verifyTarget,
} from '@/server/schemes';

/**
 * Scheme screens' server actions. Each one validates on the server (against the registry and the district's places as
 * the server resolves them), re-checks the district and the section permission, and calls one portal.scheme_* /
 * portal.target_* function; the database decides (RLS, delegation, guards) and its refusal is shown as a plain message.
 */
export interface SchemeFormState {
  error?: string;
  fields?: Record<string, string>;
}

const enc = encodeURIComponent;
const refusal = (error: unknown) => (error instanceof RpcError ? schemeErrorKey(error.code, error.message) : 'schemes.errors.unavailable');

export async function setDistrictSchemeAction(_prev: SchemeFormState, formData: FormData): Promise<SchemeFormState> {
  const parsed = parseDistrictSetting(formObject(formData));
  if (!parsed.ok) return { error: 'schemes.errors.invalid', fields: parsed.fields };
  const f = parsed.data;
  const s = await requireSchemes(f.district);
  if (!s.overview.can.enable) return { error: 'schemes.errors.forbidden' };
  try {
    await setDistrictScheme(s.be, f);
  } catch (error) {
    return { error: refusal(error) };
  }
  revalidatePath(`/d/${f.district}/schemes`, 'layout');
  redirect(`/d/${f.district}/schemes/${enc(f.code)}?done=${f.status}`);
}

export async function saveTargetAction(_prev: SchemeFormState, formData: FormData): Promise<SchemeFormState> {
  const raw = formObject(formData);
  const district = raw.district ?? '';
  const s = await requireSchemes(district);
  if (!s.overview.can.targets_set) return { error: 'schemes.errors.forbidden' };
  const code = raw.scheme ?? '';
  const [rows, registry, places] = await Promise.all([
    schemeCatalogue(s.be, district, code), indicators(s.be), mandalOptions(s.be, district, 'en'),
  ]);
  const scheme = rows[0];
  const measure = scheme?.measure_indicator_code ? registry.find((i) => i.code === scheme.measure_indicator_code) : undefined;
  if (!scheme || !measure) return { error: 'schemes.errors.noMeasure' };
  const parsed = parseTargetForm({ ...raw, code: raw.id ? undefined : code }, {
    unit: measure.unit, years: targetYears(s.overview.financial_year), places: new Set(places.map((p) => p.id)),
  });
  if (!parsed.ok) return { error: 'schemes.errors.invalid', fields: parsed.fields };
  let id: string;
  try {
    id = await saveTarget(s.be, parsed.data);
  } catch (error) {
    return { error: refusal(error) };
  }
  revalidatePath(`/d/${district}/schemes`, 'layout');
  redirect(`/d/${district}/schemes/${enc(scheme.code)}/targets/${id}?done=${parsed.data.id ? 'changed' : 'set'}`);
}

export async function verifyTargetAction(_prev: SchemeFormState, formData: FormData): Promise<SchemeFormState> {
  const parsed = verifyTargetSchema.safeParse(formObject(formData));
  if (!parsed.success) return { error: 'schemes.errors.invalid' };
  const { district, code, id, rowVersion } = parsed.data;
  const s = await requireSchemes(district);
  let refused: string | null = null;
  try {
    await verifyTarget(s.be, district, id, rowVersion);
  } catch (error) {
    refused = refusal(error);
  }
  revalidatePath(`/d/${district}/schemes`, 'layout');
  // The page reloads with the latest version either way (a stale version is refused, then shown fresh).
  const base = `/d/${district}/schemes/${enc(code)}/targets/${id}`;
  redirect(refused ? `${base}?error=${refused.replace('schemes.errors.', '')}` : `${base}?done=verified`);
}

export async function saveCatalogueAction(_prev: SchemeFormState, formData: FormData): Promise<SchemeFormState> {
  const raw = formObject(formData);
  const district = raw.district ?? '';
  const s = await requireSchemes(district);
  if (!s.overview.can.manage_catalogue) return { error: 'schemes.errors.forbidden' };
  const [rows, registry] = await Promise.all([schemeCatalogue(s.be, district), indicators(s.be)]);
  const parsed = parseCatalogueForm(raw, {
    categories: [...new Set(rows.map((r) => r.category_code))],
    sectors: SECTOR_CODES,
    measures: registry.filter((i) => i.dimension === 'programme').map((i) => i.code),
    existing: new Set(rows.map((r) => r.code)),
  });
  if (!parsed.ok) return { error: 'schemes.errors.invalid', fields: parsed.fields };
  let code: string;
  try {
    code = await saveCatalogue(s.be, parsed.data);
  } catch (error) {
    return { error: refusal(error) };
  }
  revalidatePath(`/d/${district}/schemes`, 'layout');
  redirect(`/d/${district}/schemes/${enc(code)}?done=${parsed.data.rowVersion === null ? 'added' : 'saved'}`);
}
