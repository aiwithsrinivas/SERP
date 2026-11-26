import { sep } from 'node:path';
import { describe, expect, it } from 'vitest';
import { buildNamePattern, isScannedSource, LOCAL_STAND_IN_PATTERNS, scanText } from '../src/scan.ts';

const b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');

describe('secret-key scan', () => {
  it('finds new-style secret keys and secret env names', () => {
    const found = scanText('const a = "sb_secret_abcdEFGH1234";\nprocess.env.SUPABASE_SECRET_KEY', 'x.js');
    expect(found.map((f) => f.rule)).toEqual(['supabase_secret_key', 'secret_env_name']);
    expect(found[0]?.line).toBe(1);
  });
  it('finds a legacy service_role JWT', () => {
    const jwt = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({ role: 'service_role', iss: 'supabase' })}.sig_part`;
    expect(scanText(`k="${jwt}"`, 'x.js').map((f) => f.rule)).toContain('service_role_jwt');
  });
  it('ignores publishable keys and anon JWTs', () => {
    const anon = `${b64({ alg: 'HS256' })}.${b64({ role: 'anon' })}.sig`;
    expect(scanText(`a="sb_publishable_abcdEFGH1234"; b="${anon}"`, 'x.js')).toEqual([]);
  });
});

describe('literal scan', () => {
  const pattern = buildNamePattern(['Vizianagaram', 'Parvathipuram Manyam', 'Ntr', 'Kurupam']);
  it('flags district and mandal names as whole words, case-insensitive', () => {
    expect(pattern.test('const d = "vizianagaram";')).toBe(true);
    expect(pattern.test('label: "Parvathipuram  Manyam"')).toBe(true);
    expect(pattern.test("if (mandal === 'Kurupam')")).toBe(true);
  });
  it('does not flag substrings or names shorter than 4 letters', () => {
    expect(pattern.test('const kurupamX = 1')).toBe(false);
    expect(pattern.test('entry.ntr')).toBe(false);
  });
  it('scans only application sources, not tests or generated types', () => {
    expect(isScannedSource('apps/portal/src/app/page.tsx')).toBe(true);
    expect(isScannedSource('packages/i18n/test/i18n.test.ts')).toBe(false);
    expect(isScannedSource(['packages', 'db', 'src', 'database.types.ts'].join(sep))).toBe(false);
    expect(isScannedSource('packages/i18n/messages/en.json')).toBe(false);
  });
});

describe('local stand-in exclusion (ADR-22)', () => {
  it('flags the stand-in marker and local_auth tables in build output', () => {
    const text = 'x="SERP_LOCAL_STAND_IN_7f3a9c";\nselect 1 from local_auth.sessions';
    expect(scanText(text, 'chunk.js', LOCAL_STAND_IN_PATTERNS, false).map((f) => f.rule)).toEqual(['local_stand_in_marker', 'local_auth_schema']);
  });
  it('passes ordinary build output', () => {
    expect(scanText('export default function Page(){}', 'page.js', LOCAL_STAND_IN_PATTERNS, false)).toEqual([]);
  });
});
