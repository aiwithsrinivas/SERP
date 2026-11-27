import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { generateBatch } from './generate.ts';
import { batchDirs, loadBatch, repoRoot } from './inputs.ts';

/** `node src/cli.ts` writes load.sql + remove.sql of every batch under supabase/data/drda; `--check` fails on drift. */
const check = process.argv.includes('--check');
let drift = 0;
const dirs = batchDirs();
for (const dir of dirs) {
  for (const file of generateBatch(loadBatch(dir))) {
    const target = join(dir, file.name);
    const rel = relative(repoRoot, target).split(sep).join('/');
    if (check) {
      const current = existsSync(target) ? readFileSync(target, 'utf8') : '';
      if (current !== file.content) {
        drift++;
        console.error(`DRIFT ${rel}: regenerate with pnpm --filter @serp/drda-data gen`);
      } else console.log(`ok    ${rel}`);
    } else {
      writeFileSync(target, file.content);
      console.log(`wrote ${rel} (${(file.content.length / 1024).toFixed(0)} KiB)`);
    }
  }
}
if (dirs.length === 0) console.log('no DRDA batches under supabase/data/drda');
if (drift > 0) process.exit(1);
