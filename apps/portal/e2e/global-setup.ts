import { ORIGIN } from './port';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { dataDir } from './helpers';

/**
 * Waits until the local stand-in has built its database and written the demo users (the first request to the
 * dev server triggers it). Playwright's web-server probe alone can return earlier.
 */
export default async function globalSetup(): Promise<void> {
  const deadline = Date.now() + 240_000;
  const file = join(dataDir, 'demo-credentials.json');
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${ORIGIN}/login`);
      if (res.ok && existsSync(file)) return;
    } catch {
      // server still starting
    }
    await new Promise((r) => setTimeout(r, 1000));
  }
  throw new Error(`local stand-in did not become ready (${file} missing)`);
}
