import 'server-only';
import { typeShort } from '@serp/db/institutions';
import type { InstitutionOption } from '@/components/agri/institution-picker';
import { linkOptionLabel, type LinkedInstitution } from '@/lib/agri-view';
import type { Backend } from './backend';
import { instTypes, linkOptions } from './institutions';

/** Short type badges from the institution-type configuration, in the interface language. */
export async function typeShorts(be: Backend, locale: string): Promise<Map<string, string>> {
  return new Map((await instTypes(be)).map((t) => [t.code, typeShort(t, locale)]));
}

/**
 * What an institution picker starts with (DATABASE_DESIGN §4.5.1): the first pickable records for the link role (types by
 * configuration, only what the user reads) and the current link, labelled as such when it lies outside the user's area.
 */
export async function linkPicker(be: Backend, district: string, locale: string, role: string, current: LinkedInstitution | null,
  notVisibleLabel: string): Promise<{ current: InstitutionOption | null; initial: InstitutionOption[] }> {
  const [shorts, rows] = await Promise.all([typeShorts(be, locale), linkOptions(be, district, role, null)]);
  const initial = rows.map((r) => ({ id: r.id, label: linkOptionLabel(locale, shorts.get(r.type_code) ?? r.type_code, r) }));
  if (!current) return { current: null, initial };
  const label = current.visible && current.name
    ? [current.typeCode ? shorts.get(current.typeCode) ?? current.typeCode : null, current.name, current.officialCode].filter(Boolean).join(' · ')
    : notVisibleLabel;
  return { current: initial.find((o) => o.id === current.id) ?? { id: current.id, label }, initial };
}
