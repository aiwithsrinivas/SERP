import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { extname, join, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

export const repoRoot = resolve(fileURLToPath(new URL('.', import.meta.url)), '..', '..', '..');

export interface Finding {
  file: string;
  line: number;
  rule: string;
  match: string;
}

export function walk(dir: string, accept: (file: string) => boolean, skipDirs: ReadonlySet<string> = new Set()): string[] {
  if (!existsSync(dir)) return [];
  const out: string[] = [];
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) {
      if (!skipDirs.has(entry)) out.push(...walk(full, accept, skipDirs));
    } else if (accept(full)) {
      out.push(full);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// 1. Secret-key scan of client bundles (SECURITY_DESIGN §5 "Secret key leaked from the client bundle").
// ---------------------------------------------------------------------------------------------
export const SECRET_PATTERNS: readonly { rule: string; pattern: RegExp }[] = [
  { rule: 'supabase_secret_key', pattern: /sb_secret_[A-Za-z0-9_-]{8,}/ },
  { rule: 'secret_env_name', pattern: /SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY/ },
];

const JWT = /eyJ[A-Za-z0-9_-]+\.(eyJ[A-Za-z0-9_-]+)\.[A-Za-z0-9_-]+/g;

/** Legacy Supabase keys are JWTs: decode every JWT-shaped token and flag role = service_role. */
function serviceRoleJwts(line: string): string[] {
  const hits: string[] = [];
  for (const m of line.matchAll(JWT)) {
    try {
      const payload = JSON.parse(Buffer.from(m[1] ?? '', 'base64url').toString('utf8')) as { role?: unknown };
      if (payload.role === 'service_role') hits.push(m[0]);
    } catch {
      // payload is not JSON: not a Supabase key
    }
  }
  return hits;
}

export function scanText(text: string, file: string, patterns = SECRET_PATTERNS, checkJwts = true): Finding[] {
  const findings: Finding[] = [];
  const short = (s: string) => s.slice(0, 24) + (s.length > 24 ? '…' : '');
  text.split('\n').forEach((line, i) => {
    for (const { rule, pattern } of patterns) {
      const m = pattern.exec(line);
      if (m) findings.push({ file, line: i + 1, rule, match: short(m[0]) });
    }
    if (checkJwts) {
      for (const jwt of serviceRoleJwts(line)) findings.push({ file, line: i + 1, rule: 'service_role_jwt', match: short(jwt) });
    }
  });
  return findings;
}

/** Files that can reach a browser: Next.js static chunks plus client reference manifests. */
export function clientBundleFiles(appDir: string): string[] {
  return walk(join(appDir, '.next', 'static'), (f) => ['.js', '.mjs', '.css', '.json', '.txt'].includes(extname(f)));
}

// ---------------------------------------------------------------------------------------------
// 2. No-hard-coding scan (GOVERNMENT_COMPLIANCE §4): district and mandal names from the LGD snapshot
//    must not appear as literals in application code. Data, seeds, tests and docs are not scanned.
// ---------------------------------------------------------------------------------------------
export const CODE_ROOTS = ['apps', 'packages', 'modules'];
export const CODE_EXTENSIONS = new Set(['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs']);
export const SKIP_DIRS = new Set(['node_modules', '.next', '.turbo', 'test', 'tests', '__tests__', 'coverage']);

export function isScannedSource(file: string): boolean {
  if (!CODE_EXTENSIONS.has(extname(file))) return false;
  if (/\.(test|spec|stories)\.[cm]?[jt]sx?$/.test(file)) return false;
  if (file.endsWith(`${sep}database.types.ts`)) return false; // generated from the schema, carries no data
  return true;
}

export function buildNamePattern(names: readonly string[]): RegExp {
  const escaped = [...new Set(names.map((n) => n.trim()).filter((n) => n.length >= 4))]
    .sort((a, b) => b.length - a.length)
    .map((n) => n.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s+'));
  return new RegExp(`(?<![A-Za-z])(${escaped.join('|')})(?![A-Za-z])`, 'i');
}

export function scanForLiterals(files: readonly string[], pattern: RegExp, root = repoRoot): Finding[] {
  const findings: Finding[] = [];
  for (const file of files) {
    readFileSync(file, 'utf8').split('\n').forEach((line, i) => {
      const m = pattern.exec(line);
      if (m) findings.push({ file: relative(root, file), line: i + 1, rule: 'district_or_mandal_literal', match: m[0] });
    });
  }
  return findings;
}

// ---------------------------------------------------------------------------------------------
// 3. Local stand-in exclusion (ADR-22): production build output of the portal must not contain the local
//    stand-in (PGlite database, local auth, demo users). The marker string lives only in its source.
// ---------------------------------------------------------------------------------------------
export const LOCAL_STAND_IN_PATTERNS: readonly { rule: string; pattern: RegExp }[] = [
  { rule: 'local_stand_in_marker', pattern: /SERP_LOCAL_STAND_IN_7f3a9c/ },
  { rule: 'local_auth_schema', pattern: /local_auth\.(credentials|sessions|factors)/ },
];

/** Every file of a production `next build` (server and static), excluding the dev server's and cache folders. */
export function localStandInScanFiles(appDir: string): string[] {
  const next = join(appDir, '.next');
  return walk(next, (f) => ['.js', '.mjs', '.cjs', '.json', '.txt', '.html', '.rsc', '.map'].includes(extname(f)), new Set(['cache', 'dev', 'types']));
}
