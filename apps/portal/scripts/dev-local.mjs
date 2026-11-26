// pnpm dev:local — runs the portal dev server against the LOCAL STAND-IN (ADR-22): in-process PGlite with the
// real migrations and seeds, local auth, demo users. Never use this for anything but local development.
// It refuses to run when VERCEL / VERCEL_ENV is set or SERP_ENV is staging/production (and so does the stand-in).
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
  console.error('dev:local refuses to run: this looks like a hosted environment (VERCEL / VERCEL_ENV / SERP_ENV).');
  process.exit(1);
}

mkdirSync(join(root, '.local'), { recursive: true });
const secretFile = join(root, '.local', 'session-secret');
if (!existsSync(secretFile)) writeFileSync(secretFile, randomBytes(32).toString('base64url'));

const port = process.env.PORT ?? '3001';
const env = {
  ...process.env,
  SERP_AUTH_MODE: 'local',
  SERP_SESSION_SECRET: process.env.SERP_SESSION_SECRET ?? readFileSync(secretFile, 'utf8').trim(),
  SERP_LOCAL_DATA_DIR: process.env.SERP_LOCAL_DATA_DIR ?? '.local/portal-dev',
  PORTAL_ORIGIN: process.env.PORTAL_ORIGIN ?? `http://localhost:${port}`,
  // The local public site (pnpm dev:public:local) for the Website Manager's live links.
  PUBLIC_SITE_BASE_URL: process.env.PUBLIC_SITE_BASE_URL ?? 'http://localhost:3000',
  NEXT_TELEMETRY_DISABLED: '1',
};
// SERP_LOCAL_RESET=1: rebuild the local database once for this server run (all of next dev's processes share the token).
if (process.env.SERP_LOCAL_RESET === '1') {
  env.SERP_LOCAL_RESET_TOKEN = randomBytes(12).toString('hex');
  delete env.SERP_LOCAL_RESET;
}

const require = createRequire(join(app, 'package.json'));
const nextBin = require.resolve('next/dist/bin/next');
const child = spawn(process.execPath, [nextBin, 'dev', '--port', port], { cwd: app, env, stdio: 'inherit' });
for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => child.kill(sig));
child.on('exit', (code) => process.exit(code ?? 0));
