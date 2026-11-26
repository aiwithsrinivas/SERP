'use server';

import { getLocale } from 'next-intl/server';
import { districtCodeSchema, uuidSchema } from '@serp/auth';
import { localName } from '@/lib/names';
import { districtGeo } from '@/server/data';
import { requireDistrict } from '@/server/session';

/**
 * Villages of one mandal for the CHC / IFC place pickers (mandal → village). Reads LGD geography through
 * portal.district_geo, so the caller gets only the villages their scope reaches (security invoker, geo RLS).
 */
export async function loadVillagesAction(district: string, mandalId: string): Promise<{ id: string; name: string }[]> {
  if (!districtCodeSchema.safeParse(district).success || !uuidSchema.safeParse(mandalId).success) return [];
  const s = await requireDistrict(district);
  const [locale, rows] = await Promise.all([getLocale(), districtGeo(s.be, district, mandalId)]);
  return rows.filter((r) => r.level === 'village').map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te) }));
}
