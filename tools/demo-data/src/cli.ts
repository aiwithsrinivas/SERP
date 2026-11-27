import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { demoDir, generateDemo } from './generate.ts';

/** `node src/cli.ts` writes supabase/demo/{load,remove}.sql; `--check` fails if the committed files have drifted. */
const check = process.argv.includes('--check');
const { files } = generateDemo();
let drift = 0;
if (!check) mkdirSync(demoDir, { recursive: true });
for (const file of files) {
  const target = join(demoDir, file.name);
  if (check) {
    const current = existsSync(target) ? readFileSync(target, 'utf8') : '';
    if (current !== file.content) {
      drift++;
      console.error(`DRIFT supabase/demo/${file.name}: regenerate with pnpm demo:gen`);
    } else {
      console.log(`ok    supabase/demo/${file.name}`);
    }
  } else {
    writeFileSync(target, file.content);
    console.log(`wrote supabase/demo/${file.name} (${(file.content.length / 1024).toFixed(0)} KiB)`);
  }
}
if (drift > 0) process.exit(1);
