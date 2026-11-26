import 'server-only';
import { ENTERPRISE_SHG_ROLE, institutionLinkRole, type UnitRow } from '@serp/db/projects';
import { localName } from '@/lib/names';
import { linkPicker } from './agri-links';
import { mandalOptions, villageOptions } from './agri-places';
import type { Backend } from './backend';

/** What a unit edit form starts with: the place pickers (mandal of the unit, villages of that mandal) and the current SHG. */
export async function unitFormContext(be: Backend, district: string, locale: string, unit: UnitRow, notVisible: string) {
  const mandalId = unit.mandal_id;
  const [mandals, villages, shg] = await Promise.all([
    mandalOptions(be, district, locale), villageOptions(be, district, mandalId, locale),
    linkPicker(be, district, locale, institutionLinkRole(ENTERPRISE_SHG_ROLE),
      unit.shg_id ? {
        id: unit.shg_id, name: unit.shg_name_en ? localName(locale, unit.shg_name_en, unit.shg_name_te) : null, typeCode: null,
        officialCode: unit.shg_code, status: null, visible: Boolean(unit.shg_name_en),
      } : null, notVisible),
  ]);
  return { mandals, villages, shg, mandalId, villageId: unit.place_level === 'village' ? unit.geo_unit_id : null };
}
