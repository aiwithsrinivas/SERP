import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  dashboardHomeSchema, dashboardValueSchema, indexValues, mainNumber, progressPct, settingList, settingNumber, sortTargets,
  summarise, targetRows, targetState, type DashboardValue, type Indicator, type Programme,
} from '@serp/db/dashboard';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import dashboards from '../../../supabase/seed/data/dashboards.json';
import indicatorsFile from '../../../supabase/seed/data/indicators.json';
import programmesFile from '../../../supabase/seed/data/programmes.json';
import { barWidth, boardHref, breakdownOf, formatFigure, formatPct, trustTone, valueText } from '@/lib/dashboard-view';
import { boardParams, errorParam, figureErrorKey, figureFilters, parseAmount, parseFigureForm } from '@/lib/figure-forms';

/** PD dashboard slice 1: view logic, the record-a-figure validation and "no indicator literal in app code". */

const v = (o: Partial<DashboardValue>): DashboardValue => dashboardValueSchema.parse({
  scope: 'district', report_id: '00000000-0000-4000-8000-000000000001', indicator_code: 'x.a', programme_code: null, sector_code: null,
  value: null, target_value: null, achieved_value: null, unit: 'count', trust_level: 'reference', source_system: 'serp_pd_dashboard',
  source_note_en: 'note', source_note_te: null, as_of: '2026-11-24', captured_on: '2026-11-24', period_label: null, quality_flag: null,
  quality_note_en: null, verified_at: null, alternatives: [], ...o,
});

const prog = (code: string, category: string, name: string, sort: number): Programme =>
  ({ code, category_code: category, name_en: name, name_te: null, full_name_en: null, name_confirmed: true, name_note_en: null, sort_order: sort });

const indicator = (o: Partial<Indicator>): Indicator => ({
  code: 'x.a', category_code: 'x', name_en: 'X', name_te: 'ఎక్స్', definition_en: null, definition_te: null, definition_note_en: null,
  unit: 'count', shape: 'value', target_label_en: null, target_label_te: null, achieved_label_en: null, achieved_label_te: null,
  direction: 'up', dimension: 'none', method: 'aggregate', sort_order: 10, ...o,
});

describe('figure index and numbers', () => {
  it('parses numerics that arrive as strings (PostgREST) and dates as Date objects (PGlite)', () => {
    const row = dashboardValueSchema.parse({ ...v({}), value: '829254', as_of: new Date('2026-11-24T00:00:00Z') });
    expect(row.value).toBe(829254);
    expect(row.as_of).toBe('2026-11-24');
  });
  it('looks figures up by scope, indicator, programme and sector', () => {
    const idx = indexValues([
      v({ indicator_code: 'x.a', value: 5 }),
      v({ scope: 'state', indicator_code: 'x.a', value: 50 }),
      v({ indicator_code: 'x.p', programme_code: 'p.one', target_value: 10, achieved_value: 4 }),
      v({ indicator_code: 'x.s', sector_code: 'trading', target_value: 3, achieved_value: 1 }),
    ]);
    expect(mainNumber(idx.get('district', 'x.a'))).toBe(5);
    expect(mainNumber(idx.get('state', 'x.a'))).toBe(50);
    expect(mainNumber(idx.get('district', 'x.p', 'p.one'))).toBe(4);
    expect(idx.get('district', 'x.p')).toBeNull();
    expect(idx.list('district', 'x.s')).toHaveLength(1);
    expect(idx.any('district')).toBe(true);
    expect(indexValues([v({ scope: 'state' })]).any('district')).toBe(false);
  });
  it('progress: share of target with one decimal; none without a target', () => {
    expect(progressPct(68, 210)).toBe(32.4);
    expect(progressPct(0, 0)).toBeNull();
    expect(progressPct(5, null)).toBeNull();
    expect(progressPct(794, 654)).toBe(121.4);
    expect(barWidth(121.4)).toBe(100);
    expect(barWidth(null)).toBe(0);
  });
  it('target states are facts, not thresholds', () => {
    expect(targetState(0, 0)).toBe('not_active');
    expect(targetState(4, 0)).toBe('not_started');
    expect(targetState(210, 68)).toBe('in_progress');
    expect(targetState(3, 3)).toBe('met');
  });
});

describe('strategic-targets board', () => {
  const programmes = [
    prog('f.a', 'cat.farm', 'Beta', 10), prog('f.b', 'cat.farm', 'Alpha', 20), prog('f.c', 'cat.farm', 'Gamma', 30),
    prog('n.a', 'cat.nonfarm', 'Delta', 10),
  ];
  const idx = indexValues([
    v({ indicator_code: 't.s', programme_code: 'f.a', target_value: 210, achieved_value: 68 }),
    v({ indicator_code: 't.s', programme_code: 'f.b', target_value: 3, achieved_value: 3 }),
    v({ indicator_code: 't.s', programme_code: 'f.c', target_value: 0, achieved_value: 0 }),
  ]);
  const rows = targetRows(programmes, ['cat.farm'], idx, 't.s').map((r) => ({ ...r, name: r.programme.name_en }));
  it('lists the programmes of the tab in registry order, each with its figure', () => {
    expect(rows.map((r) => r.programme.code)).toEqual(['f.a', 'f.b', 'f.c']);
    expect(rows[0]?.pct).toBe(32.4);
  });
  it('sorts lowest progress first (no target last), largest first, or A–Z', () => {
    expect(sortTargets(rows, 'lowest').map((r) => r.name)).toEqual(['Beta', 'Alpha', 'Gamma']);
    expect(sortTargets(rows, 'largest').map((r) => r.name)).toEqual(['Beta', 'Alpha', 'Gamma']);
    expect(sortTargets(rows, 'name').map((r) => r.name)).toEqual(['Alpha', 'Beta', 'Gamma']);
  });
  it('summarises with counts only (no sum across programmes of different units)', () => {
    const s = summarise(rows);
    expect(s).toEqual({ programmes: 3, withFigure: 3, notStarted: 0, notActive: 1, met: 1 });
    expect(Object.keys(s)).not.toContain('identified');
  });
  it('a district without figures has rows but no figure (awaiting state)', () => {
    const empty = targetRows(programmes, ['cat.farm'], indexValues([]), 't.s');
    expect(summarise(empty).withFigure).toBe(0);
  });
  it('board parameters fall back to safe defaults and links keep only known parameters', () => {
    expect(boardParams({ tab: 'evil', sort: 'drop' }, ['cat.farm', 'cat.nonfarm'])).toEqual({ tab: 'cat.farm', sort: 'lowest' });
    expect(boardParams({ tab: 'cat.nonfarm', sort: 'name' }, ['cat.farm', 'cat.nonfarm'])).toEqual({ tab: 'cat.nonfarm', sort: 'name' });
    expect(boardHref('/d/x/targets', 'cat.farm', 'name', '#w')).toBe('/d/x/targets?tab=cat.farm&sort=name#w');
  });
  it('widget settings are read defensively', () => {
    expect(settingList({ a: ['x', 2, 'y'] }, 'a')).toEqual(['x', 'y']);
    expect(settingList({ a: 'x' }, 'a')).toEqual(['x']);
    expect(settingNumber({ limit: 8 }, 'limit', 5)).toBe(8);
    expect(settingNumber({ limit: 'many' }, 'limit', 5)).toBe(5);
  });
});

describe('display', () => {
  it('formats figures with Indian grouping and their unit', () => {
    expect(formatFigure(829254, 'count', 'en', 'crore')).toBe('8,29,254');
    expect(formatFigure(87.71, 'percent', 'en', 'crore')).toBe('87.71%');
    expect(formatFigure(483, 'inr_crore', 'en', 'crore')).toBe('₹483 crore');
    expect(formatFigure(null, 'count', 'en', 'crore')).toBe('—');
    expect(formatPct(32.4, 'en')).toBe('32.4%');
  });
  it('trust badges have a tone per level, and the text always names the level', () => {
    expect(trustTone('reference')).toBe('ref');
    expect(trustTone('reported')).toBe('warn');
    expect(trustTone('verified')).toBe('info');
    for (const level of ['reference', 'reported', 'verified', 'approved', 'published'] as const) {
      expect(typeof (en.dashboard.trust as Record<string, string>)[level]).toBe('string');
      expect(typeof (te.dashboard.trust as Record<string, string>)[level]).toBe('string');
    }
  });
  it('names a breakdown and a pair value from the registries', () => {
    const progs = new Map([['p.one', prog('p.one', 'c', 'Mini Dairy Units', 1)]]);
    const t = (k: string) => (k === 'programmes.sectors.trading' ? 'Trading' : k);
    expect(breakdownOf('en', t, () => true, { programme_code: 'p.one', sector_code: null }, progs)).toBe('Mini Dairy Units');
    expect(breakdownOf('en', t, () => true, { programme_code: null, sector_code: 'trading' }, progs)).toBe('Trading');
    const pair = indicator({ shape: 'pair', target_label_en: 'Identified', achieved_label_en: 'Achieved' });
    expect(valueText('en', 'crore', { value: null, target_value: 210, achieved_value: 68, unit: 'count' }, pair)).toBe('Achieved 68 · Identified 210');
  });
});

describe('record a figure (server validation against the registry)', () => {
  const opts = { today: '2026-11-26', programmes: new Set(['p.one']), sectors: new Set(['trading']) };
  const pair = indicator({ code: 't.s', shape: 'pair', dimension: 'programme', target_label_en: 'Identified', achieved_label_en: 'Achieved' });
  const base = { district: 'some-district', indicatorCode: 't.s', programmeCode: 'p.one', targetValue: '40', achievedValue: '12', asOf: '2026-11-20', sourceNoteEn: 'DRDA MIS export' };
  it('accepts a complete pair figure and parses Indian grouping', () => {
    const r = parseFigureForm({ ...base, targetValue: '1,605' }, pair, opts);
    expect(r.ok && r.data).toMatchObject({ indicatorCode: 't.s', programmeCode: 'p.one', targetValue: 1605, achievedValue: 12, value: null });
    expect(parseAmount('8,29,254')).toBe(829254);
    expect(Number.isNaN(parseAmount('12a'))).toBe(true);
  });
  it('requires the programme, both numbers, a past date and a source; nothing is assumed', () => {
    const r = parseFigureForm({ district: 'some-district', indicatorCode: 't.s', asOf: '2026-12-01' }, pair, opts);
    expect(r.ok).toBe(false);
    if (!r.ok) {
      expect(r.fields).toMatchObject({
        programmeCode: 'programmes.validation.required', targetValue: 'programmes.validation.required',
        achievedValue: 'programmes.validation.required', asOf: 'programmes.validation.future', sourceNoteEn: 'programmes.validation.required',
      });
    }
  });
  it('checks units: whole counts, % at most 100, no negatives; unknown programmes and sectors refused', () => {
    const count = indicator({ code: 'c.a' });
    const pct = indicator({ code: 'c.p', unit: 'percent' });
    const sector = indicator({ code: 'c.s', dimension: 'sector' });
    const f = (ind: Indicator, extra: Record<string, string>) => parseFigureForm({ ...base, indicatorCode: ind.code, ...extra }, ind, opts);
    expect(f(count, { value: '10.5' })).toMatchObject({ ok: false, fields: { value: 'programmes.validation.whole' } });
    expect(f(pct, { value: '101' })).toMatchObject({ ok: false, fields: { value: 'programmes.validation.percent' } });
    expect(f(count, { value: '-1' })).toMatchObject({ ok: false, fields: { value: 'programmes.validation.number' } });
    expect(f(pair, { programmeCode: 'p.nope' })).toMatchObject({ ok: false, fields: { programmeCode: 'programmes.validation.invalid' } });
    expect(f(sector, { value: '3', sectorCode: 'nope' })).toMatchObject({ ok: false, fields: { sectorCode: 'programmes.validation.invalid' } });
    expect(f(sector, { value: '3', sectorCode: 'trading' }).ok).toBe(true);
  });
  it('refuses an indicator the registry does not have, or a mismatch between the form and the registry', () => {
    expect(parseFigureForm(base, null, opts)).toMatchObject({ ok: false, fields: { indicatorCode: 'programmes.validation.required' } });
    expect(parseFigureForm({ ...base, indicatorCode: 'other.code' }, pair, opts).ok).toBe(false);
  });
  it('maps database refusals to plain messages, never the SQL text', () => {
    expect(figureErrorKey('42501', 'figures: you cannot verify a figure you recorded')).toBe('programmes.errors.ownFigure');
    expect(figureErrorKey('42501', 'permission denied')).toBe('programmes.errors.forbidden');
    expect(figureErrorKey('40001')).toBe('programmes.errors.stale');
    expect(figureErrorKey('22023', 'figures: only a reported figure can be verified')).toBe('programmes.errors.wrongState');
    expect(figureErrorKey('22023', 'figures: a count is a whole number')).toBe('programmes.errors.invalid');
    expect(figureErrorKey('XX000')).toBe('programmes.errors.unavailable');
    expect(errorParam('ownFigure')).toBe('ownFigure');
    expect(errorParam('<script>')).toBeNull();
    for (const key of ['forbidden', 'ownFigure', 'stale', 'invalid', 'wrongState', 'unavailable']) {
      expect(typeof (en.programmes.errors as Record<string, string>)[key]).toBe('string');
      expect(typeof (te.programmes.errors as Record<string, string>)[key]).toBe('string');
    }
  });
  it('list filters accept only known values', () => {
    expect(figureFilters({ scope: 'all', category: 'cbo', trust: 'verified' }, ['cbo'])).toEqual({ scope: 'all', category: 'cbo', trust: 'verified' });
    expect(figureFilters({ scope: 'x', category: 'y', trust: 'z' }, ['cbo'])).toEqual({ scope: 'district', category: null, trust: null });
  });
});

describe('configuration, not code (CLAUDE.md principle 4)', () => {
  const codes = [...indicatorsFile.indicators.map((i) => i.code), ...programmesFile.programmes.map((p) => p.code)];
  const files = (dir: string): string[] => readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    return statSync(p).isDirectory() ? files(p) : /\.(ts|tsx)$/.test(f) ? [p] : [];
  });
  const sources = [
    ...files(resolve(__dirname, '..', 'src')),
    resolve(__dirname, '..', '..', '..', 'packages', 'db', 'src', 'dashboard.ts'),
    resolve(__dirname, '..', '..', '..', 'modules', 'dashboard', 'manifest.ts'),
    resolve(__dirname, '..', '..', '..', 'modules', 'programmes', 'manifest.ts'),
  ];
  it('no indicator or programme code is written in app code (tiles come from config.dashboard_widgets)', () => {
    const hits = sources.flatMap((file) => {
      const text = readFileSync(file, 'utf8');
      return codes.filter((c) => new RegExp(`['"\`]${c.replace('.', '\\.')}['"\`]`).test(text)).map((c) => `${file}: ${c}`);
    });
    expect(hits).toEqual([]);
  }, 30_000); // scans every app source file; slow on a busy machine (turbo runs packages in parallel)
  it('every widget names indicators and programmes of the registries', () => {
    const known = new Set(codes);
    for (const d of dashboards.dashboards) {
      for (const w of d.widgets as { indicator: string; of?: string; sub?: string[]; programme?: string }[]) {
        for (const c of [w.indicator, w.of, w.programme, ...(w.sub ?? [])].filter((x): x is string => Boolean(x))) expect(known.has(c), c).toBe(true);
      }
    }
  });
  it('the home dashboard schema accepts what portal.dashboard_home returns, including "no template"', () => {
    const home = { district: { id: '00000000-0000-4000-8000-000000000002', code: 'd', name_en: 'D', name_te: null, status: 'pilot' }, dashboard: null,
      can: { figures_read: true, figures_create: false, figures_verify: false } };
    expect(dashboardHomeSchema.parse(home).dashboard).toBeNull();
  });
  it('every sector, unit, source and category label exists in te and en', () => {
    for (const cat of [en, te]) {
      for (const s of ['agriculture', 'apiculture', 'fisheries', 'horticulture', 'livestock', 'sericulture', 'manufacturing', 'services', 'trading']) {
        expect(typeof (cat.programmes.sectors as Record<string, string>)[s]).toBe('string');
      }
      for (const c of new Set(indicatorsFile.indicators.map((i) => i.category))) {
        expect(typeof (cat.programmes.indicatorCategories as Record<string, string>)[c], c).toBe('string');
      }
      for (const s of ['serp_pd_dashboard', 'serp_public_site', 'portal']) expect(typeof (cat.dashboard.sources as Record<string, string>)[s]).toBe('string');
    }
  });
});
