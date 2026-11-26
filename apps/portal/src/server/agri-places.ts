import 'server-only';
import { localName } from '@/lib/names';
import type { Backend } from './backend';
import { districtGeo } from './data';

/** LGD mandals the caller reaches (portal.district_geo, geo RLS), as picker options in the interface language. */
export async function mandalOptions(be: Backend, district: string, locale: string): Promise<{ id: string; name: string }[]> {
  const rows = await districtGeo(be, district, null);
  return rows.filter((r) => r.level === 'mandal').map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te) }));
}

/** LGD villages of one mandal the caller reaches. */
export async function villageOptions(be: Backend, district: string, mandalId: string | null, locale: string): Promise<{ id: string; name: string }[]> {
  if (!mandalId) return [];
  const rows = await districtGeo(be, district, mandalId);
  return rows.filter((r) => r.level === 'village').map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te) }));
}
