import { describe, expect, it } from 'vitest';
import { formDefinitionSchema } from '@serp/db/forms';
import { sniffEvidenceType, stripMetadata } from '@/lib/evidence-file';
import { fieldErrorKey, reportFormSchema, reviewFormSchema, safeFieldPath, visitFormSchema } from '@/lib/field-forms';
import { fileSize, monthLabel, periodLabel, recentMonths, statusTone, whereLine } from '@/lib/field-view';
import { numberFromInput, sectionErrors, visibleSections } from '@/lib/form-steps';
import { pickMessages, SECTION_NAMESPACES } from '@/lib/client-messages';
import en from '../../../packages/i18n/messages/en.json';

const U = '0b3c6a4e-1111-4222-8333-444455556666';
const U2 = '1b3c6a4e-1111-4222-8333-444455556666';

describe('field view rules', () => {
  it('status tones and months', () => {
    expect(statusTone('accepted')).toBe('ok');
    expect(statusTone('returned')).toBe('bad');
    expect(recentMonths('2026-01-15', 3)).toEqual(['2026-01', '2025-12', '2025-11']);
    expect(monthLabel('en', '2026-11')).toBe('November 2026');
    expect(periodLabel('en', '2026-11-01', '2026-11-30')).toBe('November 2026');
    expect(periodLabel('en', '2026-11-03', '2026-11-30')).toContain('–');
    expect(fileSize(2048, 'en')).toBe('2 KB');
  });
  it('where line: subject, place, and the mandal of a village', () => {
    expect(whereLine('en', { subject_name_en: 'SHG A', subject_name_te: null, place_name_en: 'V', place_name_te: null, mandal_name_en: 'M',
      mandal_name_te: null, place_level: 'village' })).toBe('SHG A · V · M');
    expect(whereLine('en', { subject_name_en: null, subject_name_te: null, place_name_en: 'M', place_name_te: null, mandal_name_en: 'M',
      mandal_name_te: null, place_level: 'mandal' })).toBe('M');
  });
});

describe('field form schemas', () => {
  it('a visit: place from village, else mandal, else district; no GPS from the portal', () => {
    const v = visitFormSchema.parse({ district: 'abc', visitedOn: '2026-01-02', purpose: 'monitoring', districtUnitId: U, mandalId: U2 });
    expect(v.geoUnitId).toBe(U2);
    expect(v.locationConsent).toBe(false);
    expect(visitFormSchema.safeParse({ district: 'abc', visitedOn: '2999-01-01', purpose: 'monitoring', districtUnitId: U }).success).toBe(false);
    const bad = visitFormSchema.safeParse({ district: 'abc', visitedOn: '2026-01-02', purpose: 'monitoring', districtUnitId: U, subjectType: 'institution' });
    expect(bad.success).toBe(false);
  });
  it('a report: month bounds, answers JSON, a new report needs a form version', () => {
    const r = reportFormSchema.parse({ district: 'abc', month: '2026-02', formVersionId: U, districtUnitId: U, answers: '{"a":1}', intent: 'submit' });
    expect([r.periodStart, r.periodEnd, r.intent]).toEqual(['2026-02-01', '2026-02-28', 'submit']);
    expect(reportFormSchema.safeParse({ district: 'abc', month: '2026-02', districtUnitId: U }).success).toBe(false);
    expect(reportFormSchema.safeParse({ district: 'abc', month: '2026-02', formVersionId: U, districtUnitId: U, answers: '[1]' }).success).toBe(false);
  });
  it('a return needs a reason', () => {
    expect(reviewFormSchema.safeParse({ district: 'abc', id: U, decision: 'return' }).success).toBe(false);
    expect(reviewFormSchema.safeParse({ district: 'abc', id: U, decision: 'accept' }).success).toBe(true);
  });
  it('database refusals map to messages, never SQL text', () => {
    expect(fieldErrorKey('42501', 'field: you cannot review your own report')).toBe('field.errors.own_report');
    expect(fieldErrorKey('22023', 'field: say why the report is returned')).toBe('field.errors.return_note');
    expect(fieldErrorKey('22023', 'forms: answer people: required')).toBe('field.errors.answers');
    expect(fieldErrorKey('22023', 'field: the file is larger than the limit')).toBe('field.errors.too_large');
    expect(fieldErrorKey('XX000', 'boom')).toBe('field.errors.unavailable');
  });
  it('back paths stay in the field section of the same district', () => {
    expect(safeFieldPath('abc', '/d/abc/field/reports/x')).toBe('/d/abc/field/reports/x');
    expect(safeFieldPath('abc', '/d/other/field')).toBe('/d/abc/field');
    expect(safeFieldPath('abc', 'https://evil.example')).toBe('/d/abc/field');
  });
});

describe('evidence files', () => {
  it('the type comes from the signature, not the name', () => {
    expect(sniffEvidenceType(new Uint8Array([0xff, 0xd8, 0xff, 0xe0]))).toBe('image/jpeg');
    expect(sniffEvidenceType(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))).toBe('image/png');
    expect(sniffEvidenceType(new TextEncoder().encode('%PDF-1.7'))).toBe('application/pdf');
    expect(sniffEvidenceType(new TextEncoder().encode('GIF89a'))).toBeNull();
  });
  it('JPEG: the EXIF segment is removed, the rest kept', () => {
    const exif = [0xff, 0xe1, 0x00, 0x08, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00];
    const jfif = [0xff, 0xe0, 0x00, 0x04, 0x01, 0x02];
    const scan = [0xff, 0xda, 0x00, 0x02, 0x11, 0x22, 0xff, 0xd9];
    const out = stripMetadata('image/jpeg', new Uint8Array([0xff, 0xd8, ...exif, ...jfif, ...scan]));
    expect([...out]).toEqual([0xff, 0xd8, ...jfif, ...scan]);
  });
  it('PNG: eXIf and text chunks are removed', () => {
    const chunk = (type: string, data: number[]) => [0, 0, 0, data.length, ...[...type].map((c) => c.charCodeAt(0)), ...data, 1, 2, 3, 4];
    const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
    const ihdr = chunk('IHDR', [9, 9]);
    const iend = chunk('IEND', []);
    const out = stripMetadata('image/png', new Uint8Array([...sig, ...ihdr, ...chunk('eXIf', [7]), ...chunk('tEXt', [8]), ...iend]));
    expect([...out]).toEqual([...sig, ...ihdr, ...iend]);
  });
});

describe('form renderer helpers (field app reuse)', () => {
  const def = formDefinitionSchema.parse({ sections: [
    { key: 'a', title_en: 'A', fields: [{ key: 'held', type: 'yes_no', required: true, label_en: 'Held?' }] },
    { key: 'b', title_en: 'B', fields: [{ key: 'people', type: 'count', required: true, label_en: 'People', show_if: { field: 'held', equals: true } }] },
  ] });
  it('numbers typed with Indian commas', () => {
    expect(numberFromInput('1,25,000')).toBe(125000);
    expect(numberFromInput('')).toBeUndefined();
    expect(numberFromInput('ten')).toBe('ten');
  });
  it('steps skip sections whose questions do not apply; Next checks only the current step', () => {
    expect(visibleSections(def, { held: false })).toEqual([0]);
    expect(visibleSections(def, { held: true })).toEqual([0, 1]);
    expect(sectionErrors(def, {}, 0)).toEqual({ held: 'required' });
    expect(sectionErrors(def, { held: true }, 0)).toEqual({});
  });
  it('the field section sends the field and forms messages to the browser', () => {
    const picked = pickMessages(en as never, SECTION_NAMESPACES.field);
    expect(Object.keys(picked).sort()).toEqual(['chc', 'field', 'forms', 'website']);
  });
});
