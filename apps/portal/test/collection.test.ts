import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import type { Indicator } from '@serp/db/dashboard';
import {
  facetCounts, filterItems, groupItems, initialOpen, matchesQuery, readView, selectedCount, sortItems, visibleSlice, writeView,
  type ItemLike,
} from '@/components/collection/logic';
import { figureErrorKey, newFigureParams, parseCorrectForm, safeFrom, toFormValue, updateHref, valueFields, withdrawFormSchema } from '@/lib/figure-forms';

/** The shared collection pattern (pure logic) and the editable-figures helpers (OPEN_DECISIONS #160-#165). */

const items: ItemLike[] = [
  { id: 'a', group: 'farm', search: 'Mini Dairy Units farm.mini_dairy', facets: { state: 'met', trust: 'reference' }, sort: { pct: 120, target: 40, name: 'Mini Dairy Units' } },
  { id: 'b', group: 'farm', search: 'Backyard Poultry', facets: { state: 'not_started', trust: 'reported' }, sort: { pct: 0, target: 300, name: 'Backyard Poultry' } },
  { id: 'c', group: 'nonfarm', search: 'Tailoring units', facets: { state: 'none', trust: 'none' }, sort: { pct: null, target: null, name: 'Tailoring units' } },
  { id: 'd', group: 'nonfarm', search: 'Kirana shops', facets: { state: 'in_progress', trust: 'reference' }, sort: { pct: 45.5, target: 12, name: 'Kirana shops' } },
];

describe('collection: search, chips, sort, groups', () => {
  it('matches every word of the query, case and accents ignored', () => {
    expect(matchesQuery(items[0]!, 'dairy MINI')).toBe(true);
    expect(matchesQuery(items[0]!, 'dairy goat')).toBe(false);
    expect(matchesQuery({ id: 'x', group: 'g', search: 'Café' }, 'cafe')).toBe(true);
    expect(matchesQuery(items[0]!, '   ')).toBe(true);
  });
  it('filters OR within a facet and AND across facets', () => {
    expect(filterItems(items, '', { state: ['met', 'in_progress'] }).map((i) => i.id)).toEqual(['a', 'd']);
    expect(filterItems(items, '', { state: ['met', 'in_progress'], trust: ['reference'] }).map((i) => i.id)).toEqual(['a', 'd']);
    expect(filterItems(items, '', { state: ['met'], trust: ['reported'] })).toEqual([]);
    expect(filterItems(items, 'units', {}).map((i) => i.id)).toEqual(['a', 'c']);
    expect(filterItems(items, '', { state: [] })).toHaveLength(4);
  });
  it('counts what choosing a chip would give (ignoring that facet\'s own selection)', () => {
    const counts = facetCounts(items, 'state', '', { state: ['met'], trust: ['reference'] });
    expect(Object.fromEntries(counts)).toEqual({ met: 1, in_progress: 1 });
    expect(selectedCount({ state: ['met'], trust: ['a', 'b'] })).toBe(3);
  });
  it('sorts stably with empty values last in both directions', () => {
    expect(sortItems(items, { id: 'lowest', key: 'pct', dir: 'asc' }).map((i) => i.id)).toEqual(['b', 'd', 'a', 'c']);
    expect(sortItems(items, { id: 'largest', key: 'target', dir: 'desc' }).map((i) => i.id)).toEqual(['b', 'a', 'd', 'c']);
    expect(sortItems(items, { id: 'name', key: 'name', dir: 'asc' }).map((i) => i.id)).toEqual(['b', 'd', 'a', 'c']);
    expect(sortItems(items, null).map((i) => i.id)).toEqual(['a', 'b', 'c', 'd']);
  });
  it('groups in the given order, shows the first N with "show all", and opens groups as configured', () => {
    const g = groupItems(items, ['nonfarm', 'farm', 'empty']);
    expect([...g.keys()]).toEqual(['nonfarm', 'farm', 'empty']);
    expect(g.get('empty')).toEqual([]);
    expect(visibleSlice([1, 2, 3, 4, 5], 3, false)).toEqual({ shown: [1, 2, 3], hidden: 2 });
    expect(visibleSlice([1, 2, 3, 4, 5], 3, true)).toEqual({ shown: [1, 2, 3, 4, 5], hidden: 0 });
    const counts = [{ id: 'x', count: 0 }, { id: 'y', count: 2 }];
    expect(initialOpen(counts, 'first')).toEqual(['y']);
    expect(initialOpen(counts, 'all')).toEqual(['x', 'y']);
    expect(initialOpen(counts, ['y', 'nope'])).toEqual(['y']);
  });
  it('remembers the view per browser and survives blocked storage', () => {
    const store = new Map<string, string>();
    const storage = { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => void store.set(k, v) };
    writeView(storage, 'k', 'table');
    expect(readView(storage, 'k', 'cards')).toBe('table');
    store.set('k', 'evil');
    expect(readView(storage, 'k', 'cards')).toBe('cards');
    const blocked = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('denied'); } };
    expect(readView(blocked, 'k', 'cards')).toBe('cards');
    expect(() => writeView(blocked, 'k', 'table')).not.toThrow();
    expect(readView(null, 'k', 'table')).toBe('table');
  });
});

describe('editable figures: Update link, pre-fill, correction, withdrawal', () => {
  const pair: Indicator = {
    code: 't.s', category_code: 'x', name_en: 'X', name_te: null, definition_en: null, definition_te: null, definition_note_en: null,
    unit: 'count', shape: 'pair', target_label_en: 'Identified', target_label_te: null, achieved_label_en: 'Achieved', achieved_label_te: null,
    direction: 'up', dimension: 'programme', method: 'aggregate', sort_order: 1,
  };
  it('builds the Update link pointed at the key, with a safe way back', () => {
    expect(updateHref('dist', { indicator: 't.s', programme: 'farm.x' }, '/d/dist/targets')).toBe('/d/dist/figures/new?indicator=t.s&programme=farm.x&from=%2Fd%2Fdist%2Ftargets');
    expect(updateHref('dist', { indicator: 'c.a' })).toBe('/d/dist/figures/new?indicator=c.a');
    expect(safeFrom('dist', '/d/dist')).toBe('/d/dist');
    expect(safeFrom('dist', '/d/dist?tab=a#w-targets')).toBe('/d/dist?tab=a#w-targets');
    expect(safeFrom('dist', '/d/district-two')).toBeNull();
    expect(safeFrom('dist', 'https://evil.example/d/dist')).toBeNull();
    expect(safeFrom('dist', '//evil.example')).toBeNull();
    expect(safeFrom('dist', '/d/dist/\\evil')).toBeNull();
    expect(newFigureParams({ indicator: 't.s', programme: "farm.x'; drop", sector: 'trading', from: '/elsewhere' }, 'dist'))
      .toEqual({ indicator: 't.s', programme: null, sector: 'trading', from: null });
  });
  it('pre-fills the value fields with the value shown now, as typed digits', () => {
    expect(valueFields({ value: null, target_value: 1605, achieved_value: 87.5 })).toEqual({ value: '', targetValue: '1605', achievedValue: '87.5' });
    expect(valueFields(null)).toEqual({});
    expect(toFormValue(829254)).toBe('829254');
  });
  it('validates a correction against the row\'s own indicator and breakdown, never the browser\'s', () => {
    const row = { programme_code: 'farm.x', sector_code: null };
    const fields = {
      district: 'dist', id: '00000000-0000-4000-8000-000000000001', rowVersion: '2', programmeCode: 'farm.other', indicatorCode: 'evil.code',
      targetValue: '40', achievedValue: '12', asOf: '2026-11-20', sourceNoteEn: 'DRDA MIS (corrected)',
    };
    const ok = parseCorrectForm(fields, pair, row, { today: '2026-11-27' });
    expect(ok).toMatchObject({ ok: true, data: { id: fields.id, rowVersion: 2, targetValue: 40, achievedValue: 12, district: 'dist' } });
    expect(parseCorrectForm({ ...fields, achievedValue: '' }, pair, row, { today: '2026-11-27' }))
      .toMatchObject({ ok: false, fields: { achievedValue: 'programmes.validation.required' } });
    expect(parseCorrectForm({ ...fields, rowVersion: 'x' }, pair, row, { today: '2026-11-27' }).ok).toBe(false);
    expect(parseCorrectForm(fields, null, row, { today: '2026-11-27' }).ok).toBe(false);
  });
  it('needs a reason to withdraw and maps the new refusals to messages', () => {
    const base = { district: 'dist', id: '00000000-0000-4000-8000-000000000001', rowVersion: '3' };
    expect(withdrawFormSchema.safeParse({ ...base, reason: ' x ' }).success).toBe(false);
    expect(withdrawFormSchema.safeParse({ ...base, reason: 'Typed into the wrong row' }).success).toBe(true);
    expect(figureErrorKey('42501', 'figures: you cannot verify a figure you corrected')).toBe('programmes.errors.ownCorrection');
    expect(figureErrorKey('22023', 'figures: withdrawing a figure needs a reason')).toBe('programmes.errors.reason');
    expect(figureErrorKey('22023', 'figures: only a reported figure can be corrected')).toBe('programmes.errors.wrongState');
  });
});

describe('collection CSS stays namespaced', () => {
  it('every class in collection.css starts with col-', () => {
    const css = readFileSync(resolve(__dirname, '..', 'src', 'components', 'collection', 'collection.css'), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
    const classes = [...css.matchAll(/\.([a-zA-Z][\w-]*)/g)].map((m) => m[1]!).filter((c) => !/^\d/.test(c));
    expect(classes.filter((c) => !c.startsWith('col-') && c !== 'col')).toEqual([]);
  });
  it('no screen defines its own generic kpi / meter / grid class in a new stylesheet', () => {
    const dir = resolve(__dirname, '..', 'src', 'components', 'collection');
    const files = readdirSync(dir).filter((f) => statSync(join(dir, f)).isFile());
    for (const f of files) expect(readFileSync(join(dir, f), 'utf8')).not.toMatch(/className="(kpi|meter|grid-cards)"/);
  });
});

describe('client messages: only what the browser needs (OPEN_DECISIONS #166)', () => {
  it('picks namespaces and dotted sub-trees, merging overlaps and skipping unknown paths', async () => {
    const { pickMessages, BASE_NAMESPACES, SECTION_NAMESPACES } = await import('@/lib/client-messages');
    const all = { common: { a: 'A' }, website: { form: { english: 'English' }, other: 'x' }, chc: { shared: { s: 'S' }, big: 'B' } };
    expect(pickMessages(all, ['common', 'website.form', 'chc.shared', 'nope.path'])).toEqual({
      common: { a: 'A' }, website: { form: { english: 'English' } }, chc: { shared: { s: 'S' } },
    });
    expect(pickMessages(all, ['chc.shared', 'chc'])).toEqual({ chc: { shared: { s: 'S' }, big: 'B' } });
    expect(BASE_NAMESPACES).toContain('collection');
    expect(Object.keys(SECTION_NAMESPACES)).toEqual(expect.arrayContaining(['figures', 'schemes', 'institutions', 'market', 'website']));
  });
  it('every namespace sent to the browser exists in both catalogues', async () => {
    const { BASE_NAMESPACES, SECTION_NAMESPACES } = await import('@/lib/client-messages');
    const en = (await import('../../../packages/i18n/messages/en.json')).default as Record<string, unknown>;
    const te = (await import('../../../packages/i18n/messages/te.json')).default as Record<string, unknown>;
    const has = (m: Record<string, unknown>, p: string) => p.split('.').reduce<unknown>((o, k) => (o && typeof o === 'object' ? (o as Record<string, unknown>)[k] : undefined), m) !== undefined;
    for (const p of [...BASE_NAMESPACES, ...Object.values(SECTION_NAMESPACES).flat()]) {
      expect(has(en, p), `en ${p}`).toBe(true);
      expect(has(te, p), `te ${p}`).toBe(true);
    }
  });
});
