import { freshDatabase } from '../database.ts';
import { runTapSuite } from '../pgtap.ts';

/** pnpm db:test — migrations + seeds into PGlite, then every pgTAP file. Output modelled on pg_prove. */
const started = Date.now();
const db = await freshDatabase({ seed: true, cache: !process.argv.includes('--no-cache') });
const results = await runTapSuite(db);

let tests = 0;
let failedTests = 0;
for (const r of results) {
  tests += r.passed + r.failed;
  failedTests += r.failed;
  const status = r.ok ? 'ok' : 'FAILED';
  console.log(`${r.file.padEnd(48, '.')} ${status} (${r.passed + r.failed}${r.planned !== null ? `/${r.planned}` : ''})`);
  for (const f of r.failures) console.log(`    ${f}`);
  if (!r.ok) for (const d of r.diagnostics) console.log(`    ${d}`);
  if (r.error) console.log(`    error: ${r.error}`);
  if (r.planned !== null && r.planned !== r.passed + r.failed) console.log(`    planned ${r.planned} but ran ${r.passed + r.failed}`);
}

const failedFiles = results.filter((r) => !r.ok).length;
console.log(`Files=${results.length}, Tests=${tests}, Passed=${tests - failedTests}, Failed=${failedTests}, ${((Date.now() - started) / 1000).toFixed(1)}s`);
console.log(`Result: ${failedFiles === 0 && results.length > 0 ? 'PASS' : 'FAIL'}`);
await db.close();
process.exit(failedFiles === 0 && results.length > 0 ? 0 : 1);
