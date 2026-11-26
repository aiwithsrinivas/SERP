import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { generateSeeds } from './generate.ts';
import { inputPaths, loadInputs } from './inputs.ts';

/** `node src/cli.ts` writes supabase/seed/*.sql; `--check` fails if the committed files have drifted. */
const check = process.argv.includes('--check');
const files = generateSeeds(loadInputs());
let drift = 0;

for (const file of files) {
  const target = join(inputPaths.seedDir, file.name);
  if (check) {
    const current = existsSync(target) ? readFileSync(target, 'utf8') : '';
    if (current !== file.content) {
      drift++;
      console.error(`DRIFT ${file.name}: regenerate with pnpm db:seed:gen`);
    } else {
      console.log(`ok    ${file.name}`);
    }
  } else {
    writeFileSync(target, file.content);
    console.log(`wrote ${file.name} (${(file.content.length / 1024).toFixed(0)} KiB)`);
  }
}

if (drift > 0) process.exit(1);
