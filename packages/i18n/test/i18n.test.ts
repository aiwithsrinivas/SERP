import { describe, expect, it } from 'vitest';
import en from '../messages/en.json';
import te from '../messages/te.json';
import { defaultLocale, formatDate, formatNumber, formatRupees, getMessages, isLocale, locales } from '../src/index';

function keys(obj: unknown, prefix = ''): string[] {
  if (typeof obj !== 'object' || obj === null) return [prefix];
  return Object.entries(obj).flatMap(([k, v]) => keys(v, prefix ? `${prefix}.${k}` : k));
}

describe('message catalogues', () => {
  it('te and en have exactly the same keys', () => {
    expect(keys(te).sort()).toEqual(keys(en).sort());
  });
  it('no message is empty', () => {
    for (const cat of [en, te]) {
      for (const key of keys(cat)) {
        const value = key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown>)[k], cat);
        expect(typeof value === 'string' && value.trim().length > 0, key).toBe(true);
      }
    }
  });
  it('Telugu strings are in Telugu script (not copied English)', () => {
    expect(te.portal.title).toMatch(/[ఀ-౿]/);
    expect(te.common.notFoundTitle).toMatch(/[ఀ-౿]/);
  });
  it('getMessages returns the catalogue for a locale', () => {
    expect(getMessages('en').portal.title).toBe(en.portal.title);
    expect(getMessages('te').portal.title).toBe(te.portal.title);
  });
});

describe('locale config', () => {
  it('supports te and en with Telugu as default', () => {
    expect(locales).toEqual(['te', 'en']);
    expect(defaultLocale).toBe('te');
    expect(isLocale('te')).toBe(true);
    expect(isLocale('hi')).toBe(false);
    expect(isLocale(undefined)).toBe(false);
  });
});

describe('formatters (Indian conventions)', () => {
  it('groups digits in lakhs and crores', () => {
    expect(formatNumber(1234567, 'en')).toBe('12,34,567');
    expect(formatNumber(123456789, 'en')).toBe('12,34,56,789');
  });
  it('formats rupees', () => {
    expect(formatRupees(500000, 'en')).toBe('₹5,00,000');
  });
  it('formats dates in IST', () => {
    // 2026-11-24T20:00Z is already 25 Nov in India.
    expect(formatDate('2026-11-24T20:00:00Z', 'en')).toContain('25');
  });
});
