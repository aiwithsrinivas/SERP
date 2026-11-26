import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden, notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { typeShort } from '@serp/db/institutions';
import { InstitutionForm } from '@/components/institutions/institution-form';
import { localName } from '@/lib/names';
import { INST_PERMISSIONS } from '@/lib/institutions-view';
import { districtGeo } from '@/server/data';
import { getInstitution, parentOptions, requireInstitutions } from '@/server/institutions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('institutions'))('record.edit') };
}

/** Edit a record. Needs inst.institution.update over the record's place (else 403); not visible = 404. */
// helpKey: institutions.registry
export default async function EditInstitutionPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireInstitutions(district, INST_PERMISSIONS.update);
  const [t, locale, record] = await Promise.all([getTranslations('institutions'), getLocale(), getInstitution(s.be, district, id)]);
  if (!record) notFound();
  if (!record.can.update) forbidden();
  const ty = s.types.find((x) => x.code === record.type_code);
  if (!ty) notFound();
  const [geo, parents, villages] = await Promise.all([
    districtGeo(s.be, district, null),
    ty.parent_types.length ? parentOptions(s.be, district, ty.code, record.geo.id) : Promise.resolve([]),
    record.geo.mandal_id ? districtGeo(s.be, district, record.geo.mandal_id) : Promise.resolve([]),
  ]);
  const mandals = geo.filter((g) => g.level === 'mandal').map((m) => ({ id: m.id, label: localName(locale, m.name_en, m.name_te) }));
  const typeShorts = Object.fromEntries(s.types.map((x) => [x.code, typeShort(x, locale)]));
  const name = localName(locale, record.name_en, record.name_te);
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/institutions/${id}`} className="link">{t('form.backRecord', { name })}</Link>
      </nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('form.editTitle', { name })}</h1>
        <p className="mt-1 text-sm text-muted">{t('form.typeFixed')}</p>
      </div>
      {record.trust_level === 'verified' ? <p className="text-sm text-muted">{t('form.verifiedWarning')}</p> : null}
      <InstitutionForm district={district} type={ty} record={record} districtUnitId={geo[0]?.parent_id ?? null} mandals={mandals}
        initialVillages={villages.filter((v) => v.level === 'village').map((v) => ({ id: v.id, label: v.name_en, hint: v.name_te ?? undefined }))}
        initialParents={parents.map((p) => ({ id: p.id, label: `${p.name_en}${p.official_code ? ` (${p.official_code})` : ''}`, hint: p.place_en ?? undefined, type: p.type_code }))}
        allowDistrict={s.overview.can.update_district} typeShorts={typeShorts} typeName={typeShort(ty, locale)} />
    </div>
  );
}
