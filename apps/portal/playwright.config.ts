import { defineConfig, devices } from '@playwright/test';

/**
 * E2E against the LOCAL STAND-IN (ADR-22): `next dev` with SERP_AUTH_MODE=local, a fresh PGlite database in
 * .local/e2e (SERP_LOCAL_RESET=1) and demo users written to .local/e2e/demo-credentials.json.
 * One worker: the in-process database is shared and TOTP codes are single-use per time step.
 */
import { PORT } from './e2e/port';

export default defineConfig({
  testDir: './e2e',
  globalSetup: './e2e/global-setup.ts',
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 90_000,
  expect: { timeout: 15_000 },
  reporter: [['list']],
  use: {
    baseURL: `http://localhost:${PORT}`,
    trace: 'retain-on-failure',
    locale: 'en-IN',
    timezoneId: 'Asia/Kolkata',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command: 'node scripts/dev-local.mjs',
    url: `http://localhost:${PORT}/login`,
    timeout: 300_000,
    reuseExistingServer: false,
    stdout: 'pipe',
    env: {
      PORT: String(PORT),
      SERP_LOCAL_DATA_DIR: '.local/e2e',
      SERP_LOCAL_RESET: '1',
      PORTAL_ORIGIN: `http://localhost:${PORT}`,
    },
  },
});
