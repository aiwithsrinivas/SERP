import { defineConfig, devices } from '@playwright/test';

/**
 * E2E of the public district sites against the LOCAL STAND-IN (ADR-22, ADR-24): `next dev` with SERP_PUBLIC_DATA=local,
 * a fresh PGlite database in .local/e2e-public (SERP_LOCAL_RESET=1), read as role anon through public_site.*.
 * The stand-in maps <district code>.localhost for every switched-on site, so host-based resolution is tested too.
 */
// eslint-disable-next-line no-restricted-properties -- test-runner port only (parallel worktrees), never app config
export const PORT = Number(process.env.E2E_PUBLIC_PORT ?? 3102);

export default defineConfig({
  testDir: './e2e',
  globalSetup: './e2e/global-setup.ts',
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 120_000,
  expect: { timeout: 20_000 },
  reporter: [['list']],
  use: { baseURL: `http://localhost:${PORT}`, trace: 'retain-on-failure', timezoneId: 'Asia/Kolkata' },
  projects: [
    { name: 'desktop', use: { ...devices['Desktop Chrome'], viewport: { width: 1366, height: 900 } }, grepInvert: /@phone/ },
    { name: 'phone', use: { ...devices['Pixel 7'] }, grep: /@phone/ },
  ],
  webServer: {
    command: 'node scripts/dev-local.mjs',
    url: `http://localhost:${PORT}/te`,
    timeout: 300_000,
    reuseExistingServer: false,
    stdout: 'pipe',
    env: { PORT: String(PORT), SERP_LOCAL_DATA_DIR: '.local/e2e-public', SERP_LOCAL_RESET: '1' },
  },
});
