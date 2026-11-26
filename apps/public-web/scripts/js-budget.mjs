// pnpm --filter @serp/public-web budget — run after `next build`. Measures the JavaScript the browser downloads for a
// page of the public site (framework + root layout + page client chunks, gzip) and fails above the budget of
// PUBLIC_WEBSITE_SITEMAP §5 (home page JS < 150 KB). Measured from the build output, so no data API is needed.
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const app = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const next = join(app, '.next');
const BUDGET_KB = 150;
const routes = { home: '[locale]/[site]/page', about: '[locale]/[site]/about/page', contact: '[locale]/[site]/contact/page' };

if (!existsSync(join(next, 'build-manifest.json'))) {
  console.error('js-budget: no build output; run pnpm build first');
  process.exit(1);
}
const build = JSON.parse(readFileSync(join(next, 'build-manifest.json'), 'utf8'));
const root = build.rootMainFiles ?? [];

function entryFiles(route) {
  const file = join(next, 'server', 'app', `${route}_client-reference-manifest.js`);
  // The manifest is a script assigning globalThis.__RSC_MANIFEST[route]; evaluate it in an isolated scope.
  const sandbox = { __RSC_MANIFEST: {} };
  new Function('globalThis', readFileSync(file, 'utf8'))(sandbox);
  const manifest = Object.values(sandbox.__RSC_MANIFEST)[0] ?? {};
  const entries = manifest.entryJSFiles ?? {};
  return [...new Set(Object.entries(entries).filter(([k]) => /\/src\/app\/\[locale\]\/(layout|\[site\]\/(.*\/)?page)$/.test(k)).flatMap(([, v]) => v))];
}

let failed = false;
for (const [name, route] of Object.entries(routes)) {
  const files = [...new Set([...root, ...entryFiles(route)])];
  let raw = 0;
  let gz = 0;
  for (const f of files) {
    const buf = readFileSync(join(next, f));
    raw += buf.length;
    gz += gzipSync(buf, { level: 9 }).length;
  }
  const kb = (n) => (n / 1024).toFixed(1);
  const ok = gz / 1024 < BUDGET_KB;
  failed ||= !ok;
  console.log(`js-budget: ${name.padEnd(8)} ${files.length} files, ${kb(raw)} KB raw, ${kb(gz)} KB gzip (budget ${BUDGET_KB} KB) ${ok ? 'PASS' : 'FAIL'}`);
}
process.exit(failed ? 1 : 0);
