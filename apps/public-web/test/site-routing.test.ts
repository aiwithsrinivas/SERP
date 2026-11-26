import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import districts from '../../../supabase/seed/data/districts.json';
import {
  encodeSiteToken, homeFromPathname, isPageSlug, originOf, PAGE_SLUGS, parseHostHeader, parseSiteToken, rewriteTarget, sitePath,
} from '@/lib/site-routing';

const host = { hostname: 'site.example.org', port: null };

describe('Host header parsing', () => {
  it('lower-cases, strips a trailing dot and keeps the port', () => {
    expect(parseHostHeader('Site.Example.ORG.')).toEqual({ hostname: 'site.example.org', port: null });
    expect(parseHostHeader('district.localhost:3102')).toEqual({ hostname: 'district.localhost', port: '3102' });
  });
  it('rejects missing, malformed and injected hosts (no default district)', () => {
    for (const bad of [null, '', 'a b', 'evil.org/path', 'x_y.org', '-a.org', 'a..b', 'host:port', `${'a'.repeat(64)}.org`]) {
      expect(parseHostHeader(bad), String(bad)).toBeNull();
    }
  });
});

describe('proxy rewrite (no database in the proxy)', () => {
  it('the locale root and page slugs are host-mode candidates', () => {
    expect(rewriteTarget('/te', host)).toBe('/te/h~site.example.org');
    expect(rewriteTarget('/en/about', host)).toBe('/en/h~site.example.org/about');
    expect(rewriteTarget('/en/schemes/some-scheme', host)).toBe('/en/h~site.example.org/schemes/some-scheme');
  });
  it('any other first segment is a path-mode district code', () => {
    expect(rewriteTarget('/en/some-district', host)).toBe('/en/p~site.example.org~some-district');
    expect(rewriteTarget('/te/some-district/contact', { hostname: 'localhost', port: '3000' })).toBe('/te/p~localhost_3000~some-district/contact');
  });
  it('leaves non-localised paths to the locale middleware', () => {
    expect(rewriteTarget('/', host)).toBeNull();
    expect(rewriteTarget('/xx/about', host)).toBeNull();
  });
  it('internal tokens and odd segments cannot be requested directly', () => {
    expect(rewriteTarget('/en/h~evil.org/about', host)).toBe('/en/_invalid');
    expect(rewriteTarget('/en/p~evil.org~x', host)).toBe('/en/_invalid');
    expect(rewriteTarget('/en/Some_District', host)).toBe('/en/_invalid');
  });
});

describe('site tokens', () => {
  it('round-trip host and path tokens, with ports', () => {
    for (const t of [
      { kind: 'host', host } as const,
      { kind: 'host', host: { hostname: 'a.localhost', port: '3102' } } as const,
      { kind: 'path', host, code: 'some-district' } as const,
    ]) expect(parseSiteToken(encodeSiteToken(t))).toEqual(t);
  });
  it('rejects malformed tokens and page slugs as district codes', () => {
    for (const bad of ['x', 'h~', 'h~bad host', 'p~host', 'p~host~Bad', 'p~host~about', 'p~a~b~c', 'q~host']) {
      expect(parseSiteToken(bad), bad).toBeNull();
    }
  });
});

describe('links per mode', () => {
  it('host mode has no district segment; path mode has one', () => {
    expect(sitePath({ mode: 'host', code: 'd' }, 'te', 'home')).toBe('/te');
    expect(sitePath({ mode: 'host', code: 'd' }, 'en', 'about', 'ps-team')).toBe('/en/about#ps-team');
    expect(sitePath({ mode: 'path', code: 'd' }, 'te', 'home')).toBe('/te/d');
    expect(sitePath({ mode: 'path', code: 'd' }, 'en', 'contact')).toBe('/en/d/contact');
  });
  it('origins: https for real hosts, http for localhost', () => {
    expect(originOf(host)).toBe('https://site.example.org');
    expect(originOf({ hostname: 'x.localhost', port: '3000' })).toBe('http://x.localhost:3000');
  });
  it('a 404 links to the locale root', () => {
    expect(homeFromPathname('/en/nowhere/at/all')).toBe('/en');
    expect(homeFromPathname('/zz')).toBe('/');
  });
});

describe('district codes never collide with page slugs (configuration check)', () => {
  // Codes are derived from LGD names (tools/seed-gen districtCode) unless overridden in districts.json.
  const csv = readFileSync(new URL('../../../data/lgd/andhra_pradesh/districts.csv', import.meta.url), 'utf8');
  const names = csv.split(/\r?\n/).slice(1).filter(Boolean).map((l) => l.split(',')[1] ?? '');
  const code = (n: string) => n.normalize('NFKD').toLowerCase().replaceAll('&', ' and ').replaceAll('.', '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
  it('no LGD-derived or overridden code is a page slug', () => {
    const codes = [...names.map(code), ...Object.values(districts.code_overrides as Record<string, string>)];
    expect(codes.length).toBeGreaterThan(0);
    expect(codes.filter(isPageSlug)).toEqual([]);
    expect(PAGE_SLUGS.length).toBeGreaterThan(10);
  });
});
