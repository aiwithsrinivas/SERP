import { describe, expect, it } from 'vitest';
import { CHC_MANAGER_LINK_ROLE, centreRowSchema, chcRpc } from '@serp/db/chc';
import { IFC_FPO_LINK_ROLE, clusterRowSchema, ifcRpc } from '@serp/db/ifc';
import { LINK_ROLE_PATTERN, instLinkOptionSchema } from '@serp/db/institutions';
import { dashboardValueSchema } from '@serp/db/dashboard';
import { portalRpc } from '@serp/db';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import { centreFormSchema, clusterFormSchema } from '@/lib/agri-forms';
import { institutionHref, linkOptionLabel, linkedInstitution } from '@/lib/agri-view';
import { trustTone } from '@/lib/dashboard-view';

/**
 * Wave 1 links (pure): the institution link on CHC centres and IFC clusters (forms, read schemas, picker labels, record
 * link) and the register-backed dashboard value (schema, badge text). The database rules are tested in pgTAP 170.
 */
const D = 'test-district';
const U1 = '11111111-1111-4111-8111-111111111111';
const get = (o: unknown, path: string) => path.split('.').reduce<unknown>((x, k) => (x as Record<string, unknown> | undefined)?.[k], o);

describe('link forms', () => {
  it('the centre form carries the linked institution (empty = not linked; not a uuid = refused)', () => {
    const base = { district: D, nameEn: 'C', mandalId: U1, status: 'operational' };
    expect(centreFormSchema.parse({ ...base, managedByInstitutionId: U1 }).managedByInstitutionId).toBe(U1);
    expect(centreFormSchema.parse({ ...base, managedByInstitutionId: '' }).managedByInstitutionId).toBeNull();
    expect(centreFormSchema.parse(base).managedByInstitutionId).toBeNull();
    expect(centreFormSchema.safeParse({ ...base, managedByInstitutionId: 'x' }).success).toBe(false);
  });
  it('the cluster form carries the linked FPO', () => {
    const base = { district: D, clusterCode: 'K-1', nameEn: 'K', phase: 'I', geoUnitId: U1 };
    expect(clusterFormSchema.parse({ ...base, linkedFpoInstitutionId: U1 }).linkedFpoInstitutionId).toBe(U1);
    expect(clusterFormSchema.parse({ ...base, linkedFpoInstitutionId: '' }).linkedFpoInstitutionId).toBeNull();
    expect(clusterFormSchema.safeParse({ ...base, linkedFpoInstitutionId: 'not-a-uuid' }).success).toBe(false);
  });
  it('the save functions take the link as their last argument; the picker is in the catalogue', () => {
    expect(chcRpc.chc_save_centre.args.at(-1)).toBe('p_managed_by_institution_id');
    expect(ifcRpc.ifc_save_cluster.args.at(-1)).toBe('p_linked_fpo_institution_id');
    expect(portalRpc.inst_link_options.args).toEqual(['p_district_code', 'p_link_role', 'p_search', 'p_limit']);
    expect(portalRpc.inst_link_options.service).toBe(false);
  });
  it('the link roles are valid role codes (which TYPES have them is configuration)', () => {
    expect(LINK_ROLE_PATTERN.test(CHC_MANAGER_LINK_ROLE)).toBe(true);
    expect(LINK_ROLE_PATTERN.test(IFC_FPO_LINK_ROLE)).toBe(true);
    expect(LINK_ROLE_PATTERN.test('Bad-Role')).toBe(false);
    expect(LINK_ROLE_PATTERN.test(`a${'b'.repeat(40)}`)).toBe(false);
  });
});

describe('linked institution on the record pages', () => {
  const visible = { id: U1, name_en: 'Green FPO', name_te: 'పచ్చ ఎఫ్‌పీఓ', type: 'fpo', official_code: 'FPO-1', status: 'active' };
  it('not linked: nothing', () => {
    expect(linkedInstitution('en', { id: null, name_en: null, name_te: null, type: null, official_code: null, status: null })).toBeNull();
  });
  it('linked and readable: the name in the interface language, with type and status', () => {
    expect(linkedInstitution('en', visible)).toEqual({ id: U1, name: 'Green FPO', typeCode: 'fpo', officialCode: 'FPO-1', status: 'active', visible: true });
    expect(linkedInstitution('te', visible)?.name).toBe('పచ్చ ఎఫ్‌పీఓ');
    expect(linkedInstitution('te', { ...visible, name_te: null })?.name).toBe('Green FPO');
  });
  it('linked but not readable by the viewer (RLS): only that it is linked, never a name or type', () => {
    const l = linkedInstitution('en', { id: U1, name_en: null, name_te: null, type: 'fpo', official_code: 'X', status: 'active' });
    expect(l).toEqual({ id: U1, name: null, typeCode: null, officialCode: null, status: null, visible: false });
    expect(institutionHref(D, l, true)).toBeNull();
  });
  it('the record link needs a readable institution AND the registry permission', () => {
    const l = linkedInstitution('en', visible);
    expect(institutionHref(D, l, true)).toBe(`/d/${D}/institutions/${U1}`);
    expect(institutionHref(D, l, false)).toBeNull();
    expect(institutionHref(D, null, true)).toBeNull();
  });
  it('picker labels: type badge, name, code and mandal; a district-level record has no place', () => {
    const o = { name_en: 'Green FPO', name_te: null, official_code: 'FPO-1', mandal_en: 'Mandal A', mandal_te: 'మండలం ఎ', place_en: 'Village B', place_te: null, place_level: 'village' };
    expect(linkOptionLabel('en', 'FPO', o)).toBe('FPO · Green FPO · FPO-1 · Mandal A');
    expect(linkOptionLabel('te', 'FPO', o)).toBe('FPO · Green FPO · FPO-1 · మండలం ఎ');
    expect(linkOptionLabel('en', null, { ...o, official_code: null, mandal_en: null, mandal_te: null, place_level: 'district', place_en: 'District' }))
      .toBe('Green FPO');
  });
  it('the read schemas accept rows with and without the linked institution', () => {
    const extra = { managed_by_name_en: null, managed_by_name_te: null, managed_by_type: null, managed_by_official_code: null, managed_by_status: null };
    expect(Object.keys(centreRowSchema.shape)).toEqual(expect.arrayContaining(Object.keys(extra)));
    expect(Object.keys(clusterRowSchema.shape)).toEqual(expect.arrayContaining(['linked_fpo_name_en', 'linked_fpo_type', 'linked_fpo_status']));
    const opt = instLinkOptionSchema.parse({
      id: U1, type_code: 'fpo', name_en: 'Green FPO', name_te: null, official_code: null, status: 'active', place_level: 'mandal',
      place_en: 'M', place_te: null, mandal_en: 'M', mandal_te: null,
    });
    expect(opt.type_code).toBe('fpo');
  });
  it('every new label has te and en text', () => {
    for (const path of [
      'chc.shared.link.notLinked', 'chc.shared.link.notVisible', 'chc.shared.link.search', 'chc.shared.link.searchHint', 'chc.shared.link.none',
      'chc.shared.link.searching', 'chc.shared.link.found', 'chc.shared.link.noMatch', 'chc.shared.link.status.dormant',
      'chc.centre.fields.managedByInstitution', 'chc.centre.fields.managedByInstitutionHint', 'ifc.cluster.fields.fpoHint',
      'chc.errors.link', 'dashboard.sources.register', 'dashboard.overview.fromRegister',
    ]) {
      expect(typeof get(en, path), path).toBe('string');
      expect(get(te, path), path).toMatch(/[ఀ-౿]/);
    }
  });
});

describe('register values on the dashboard', () => {
  const row = {
    scope: 'district', report_id: null, indicator_code: 'x.count', programme_code: null, sector_code: null, value: '3', target_value: null,
    achieved_value: null, unit: 'count', trust_level: 'reported', source_system: 'register', source_note_en: 'Counted from the Institution Registry',
    source_note_te: null, as_of: '2026-11-26', captured_on: '2026-11-26', period_label: null, quality_flag: null, quality_note_en: null,
    verified_at: null, alternatives: [{ report_id: U1, value: 10, target_value: null, achieved_value: null, trust_level: 'reference', source_system: 'serp_pd_dashboard', as_of: '2026-11-24' }],
  };
  it('a register value parses: no source row, trust reported, the reference kept as an alternative', () => {
    const v = dashboardValueSchema.parse(row);
    expect(v).toMatchObject({ report_id: null, value: 3, trust_level: 'reported', source_system: 'register' });
    expect(v.alternatives[0]?.trust_level).toBe('reference');
    expect(trustTone(v.trust_level)).toBe('warn');
  });
});
