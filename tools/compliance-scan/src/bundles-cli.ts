import { existsSync, readFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import { clientBundleFiles, LOCAL_STAND_IN_PATTERNS, localStandInScanFiles, repoRoot, scanText, walk } from './scan.ts';
import type { Finding } from './scan.ts';

/**
 * pnpm bundle-scan — run after `pnpm build`. Fails when a secret-key pattern appears in any client chunk of
 * any app, or when apps/public-web source refers to the secret key or the server-only db entry at all.
 */
const apps = ['apps/portal', 'apps/public-web'];
const findings: Finding[] = [];
let scanned = 0;

for (const app of apps) {
  const dir = join(repoRoot, app);
  if (!existsSync(join(dir, '.next'))) {
    console.error(`bundle-scan: ${app} has no .next build output; run pnpm build first`);
    process.exit(1);
  }
  for (const file of clientBundleFiles(dir)) {
    scanned++;
    findings.push(...scanText(readFileSync(file, 'utf8'), relative(repoRoot, file)));
  }
}

// public-web must not even reference secrets or the server-only db entry in its source.
const publicSources = walk(join(repoRoot, 'apps/public-web/src'), () => true);
for (const file of publicSources) {
  const text = readFileSync(file, 'utf8');
  findings.push(...scanText(text, relative(repoRoot, file), [
    { rule: 'public_web_server_db_import', pattern: /@serp\/db\/server/ },
    { rule: 'secret_env_name', pattern: /SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY|service_role/ },
  ]));
}

// The local stand-in (ADR-22) must never be part of a production build of either app (portal, public sites):
// neither client chunks nor server output. `next build` aliases @serp/local-stack to a stub in both apps
// (ADR-24 for public-web); this proves it by searching every built file for its marker.
const standInCounts: string[] = [];
for (const app of apps) {
  const files = localStandInScanFiles(join(repoRoot, app));
  standInCounts.push(`${files.length} ${app.split('/')[1]}`);
  for (const file of files) {
    findings.push(...scanText(readFileSync(file, 'utf8'), relative(repoRoot, file), LOCAL_STAND_IN_PATTERNS, false));
  }
}

console.log(`bundle-scan: ${scanned} client files in ${apps.join(', ')}; ${publicSources.length} public-web source files; build files checked for the local stand-in: ${standInCounts.join(', ')}`);
for (const f of findings) console.log(`  ${f.rule.padEnd(28)} ${f.file}:${f.line}  ${f.match}`);
console.log(findings.length === 0 ? 'bundle-scan: PASS (no secret-key patterns)' : `bundle-scan: FAIL (${findings.length} findings)`);
process.exit(findings.length === 0 ? 0 : 1);
