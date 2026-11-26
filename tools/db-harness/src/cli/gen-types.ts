import { readFileSync, writeFileSync } from 'node:fs';
import { freshDatabase } from '../database.ts';
import { generateTypes } from '../gen-types.ts';
import { paths } from '../paths.ts';

/** pnpm db:types — regenerate packages/db/src/database.types.ts; `--check` fails on drift (CI). */
const db = await freshDatabase({ seed: false });
const content = await generateTypes(db);
await db.close();

if (process.argv.includes('--check')) {
  const current = readFileSync(paths.dbTypes, 'utf8');
  if (current !== content) {
    console.error('DRIFT packages/db/src/database.types.ts: run pnpm db:types');
    process.exit(1);
  }
  console.log('ok    packages/db/src/database.types.ts is up to date');
} else {
  writeFileSync(paths.dbTypes, content);
  console.log(`wrote packages/db/src/database.types.ts (${content.split('\n').length} lines)`);
}
