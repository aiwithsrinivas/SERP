import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { typeLabel, typePlural, typeShort } from '@serp/db/institutions';
import { InstitutionForm } from '@/components/institutions/institution-form';
import { localName } from '@/lib/names';
import { INST_PERMISSIONS, placeLevels } from '@/lib/institutions-view';
import { districtGeo } from '@/server/data';
import { parentOptions, requireInstitutions } from '@/server/institutions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('institutions'))('add') };
}

/**
 * Add an institution: choose the type (configuration), then the form. Needs inst.institution.create (else 403); an
 * area-scoped user (APM, CRP) sees only the places of their area and cannot place a record at district level.
 */
// helpKey: institutions.registry
export default async function NewInstitutionPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ type?: string }>;
}) {
  const { district } = await params;
  const s = await requireInstitutions(district, INST_PERMISSIONS.create);
  const [t, locale, q] = await Promise.all([getTranslations('institutions'), getLocale(), searchParams]);
  const root = `/d/${district}/institutions`;
  const ty = s.types.find((x) => x.code === q.type) ?? null;
  const allowDistrict = s.overview.can.create_district;
  const possible = (code: string) => {
    const x = s.types.find((y) => y.code === code)!;
    const levels = placeLevels(x);
    return levels.some((l) => l !== 'district') || allowDistrict;
  };

  if (!ty) {
    return (
      <div className="grid max-w-5xl gap-5">
        <nav aria-label="breadcrumb" className="text-sm"><Link href={root} className="link">{t('form.backOverview')}</Link></nav>
        <div>
          <h1 className="text-2xl font-semibold">{t('add')}</h1>
          <p className="mt-1 text-sm text-muted">{t('form.chooseTypeIntro')}</p>
        </div>
        <ul className="qa-grid" data-testid="type-choice">
          {s.types.map((x) => (
            <li key={x.code}>
              {possible(x.code) ? (
                <Link href={`${root}/new?type=${x.code}`} className="qa">
                  <span className="badge">{typeShort(x, locale)}</span>
                  <span className="grid flex-1 gap-0.5">
                    <span className="font-semibold">{typeLabel(x, locale)}</span>
                    <span className="text-xs text-muted">{t('form.typeLevels', { levels: x.geo_levels.map((l) => t(`levels.${l}`)).join(' / ') })}</span>
                  </span>
                </Link>
              ) : (
                <div className="qa" aria-disabled="true">
                  <span className="badge">{typeShort(x, locale)}</span>
                  <span className="grid flex-1 gap-0.5">
                    <span className="font-semibold">{typeLabel(x, locale)}</span>
                    <span className="text-xs text-muted">{t('form.districtOnly')}</span>
                  </span>
                </div>
              )}
            </li>
          ))}
        </ul>
      </div>
    );
  }

  const [geo, parents] = await Promise.all([districtGeo(s.be, district, null), ty.parent_types.length ? parentOptions(s.be, district, ty.code, null) : []]);
  const mandals = geo.filter((g) => g.level === 'mandal').map((m) => ({ id: m.id, label: localName(locale, m.name_en, m.name_te) }));
  const villages = mandals.length === 1 ? (await districtGeo(s.be, district, mandals[0]!.id)).filter((v) => v.level === 'village')
    .map((v) => ({ id: v.id, label: v.name_en, hint: v.name_te ?? undefined })) : [];
  const districtUnit = geo[0]?.parent_id ?? null;
  const typeShorts = Object.fromEntries(s.types.map((x) => [x.code, typeShort(x, locale)]));
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`${root}/list/${ty.code}`} className="link">{t('record.back', { type: typePlural(ty, locale) })}</Link>
      </nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('form.newTitle', { type: typeLabel(ty, locale) })}</h1>
        <p className="mt-1 text-sm text-muted"><Link href={`${root}/new`} className="link">{t('form.otherType')}</Link></p>
      </div>
      <InstitutionForm district={district} type={ty} record={null} districtUnitId={districtUnit} mandals={mandals} initialVillages={villages}
        initialParents={parents.map((p) => ({ id: p.id, label: `${p.name_en}${p.official_code ? ` (${p.official_code})` : ''}`, hint: p.place_en ?? undefined, type: p.type_code }))}
        allowDistrict={allowDistrict} typeShorts={typeShorts} typeName={typeShort(ty, locale)} />
    </div>
  );
}
