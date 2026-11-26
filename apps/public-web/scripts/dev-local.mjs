// pnpm dev:public:local — runs the public district sites against the LOCAL STAND-IN (ADR-22, ADR-24): in-process
// PGlite with the real migrations and seeds, read as role anon through the same public_site.* functions as production.
// Local only: it refuses to run when VERCEL / VERCEL_ENV is set or SERP_ENV is staging/production (so does the stand-in).
// Open http://localhost:3000/te (list of district sites), http://localhost:3000/te/<district code> (path mode) or
// http://<district code>.localhost:3000/te (host mode: the stand-in maps <code>.localhost for every switched-on site).
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const app = resolve(here, '..');
const root = resolve(app, '..', '..');

const serpEnv = (process.env.SERP_ENV ?? '').toLowerCase();
if (process.env.VERCEL || process.env.VERCEL_ENV || ['staging', 'stage', 'production', 'prod', 'preview'].includes(serpEnv)) {
  console.error('dev:public:local refuses to run: this looks like a hosted environment (VERCEL / VERCEL_ENV / SERP_ENV).');
  process.exit(1);
}

mkdirSync(join(root, '.local'), { recursive: true });
const secretFile = join(root, '.local', 'session-secret');
if (!existsSync(secretFile)) writeFileSync(secretFile, randomBytes(32).toString('base64url'));

const port = process.env.PORT ?? '3000';
const env = {
  ...process.env,
  SERP_PUBLIC_DATA: 'local',
  SERP_AUTH_MODE: 'local', // the stand-in's explicit opt-in (guard.ts); the public site itself has no sign-in
  SERP_SESSION_SECRET: process.env.SERP_SESSION_SECRET ?? readFileSync(secretFile, 'utf8').trim(),
  SERP_LOCAL_DATA_DIR: process.env.SERP_LOCAL_DATA_DIR ?? '.local/public-dev',
  NEXT_TELEMETRY_DISABLED: '1',
};
// Never mix in a real Supabase configuration: the local site reads only the local database.
delete env.NEXT_PUBLIC_SUPABASE_URL;
delete env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
if (process.env.SERP_LOCAL_RESET === '1') {
  env.SERP_LOCAL_RESET_TOKEN = randomBytes(12).toString('hex');
  delete env.SERP_LOCAL_RESET;
}

const require = createRequire(join(app, 'package.json'));
const nextBin = require.resolve('next/dist/bin/next');
const child = spawn(process.execPath, [nextBin, 'dev', '--port', port], { cwd: app, env, stdio: 'inherit' });
for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => child.kill(sig));
child.on('exit', (code) => process.exit(code ?? 0));
