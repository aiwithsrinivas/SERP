import { rmSync } from 'node:fs';
import { defineConfig, devices } from '@playwright/test';

/**
 * Hand-off check of the product catalogue (DATABASE_DESIGN §10.3): run AFTER the portal e2e spec products.spec.ts has
 * finished (its server stopped), on the SAME local database (.local/e2e, not reset). The portal spec writes
 * .local/e2e/products-handoff.json with the district and slug of the product it published through the PD / District Admin
 * workflow; this run serves the public site from that database and checks the product is there. Two processes never open
 * the PGlite directory at the same time: the portal run has ended before this one starts.
 *
 *   pnpm --filter @serp/portal exec playwright test e2e/products.spec.ts
 *   pnpm --filter @serp/public-web exec playwright test -c playwright.handoff.config.ts
 */
// eslint-disable-next-line no-restricted-properties -- test-runner port only (parallel worktrees), never app config
export const PORT = Number(process.env.E2E_PUBLIC_PORT ?? 3102);

// The Next data cache of an earlier public e2e run (another database) must not answer: start from an empty one.
for (const dir of ['.next/cache/fetch-cache', '.next/dev/cache/fetch-cache']) rmSync(dir, { recursive: true, force: true });

export default defineConfig({
  testDir: './e2e-handoff',
  globalTeardown: './e2e-handoff/teardown.ts',
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 180_000,
  expect: { timeout: 30_000 },
  reporter: [['list']],
  use: { baseURL: `http://localhost:${PORT}`, timezoneId: 'Asia/Kolkata', ...devices['Desktop Chrome'] },
  webServer: {
    command: 'node scripts/dev-local.mjs',
    url: `http://localhost:${PORT}/te`,
    timeout: 300_000,
    reuseExistingServer: false,
    stdout: 'pipe',
    env: { PORT: String(PORT), SERP_LOCAL_DATA_DIR: '.local/e2e' },
  },
});
