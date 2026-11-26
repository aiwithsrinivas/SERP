import { ORIGIN } from './port';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { expect, type BrowserContext, type Page } from '@playwright/test';
import * as OTPAuth from 'otpauth';
import en from '../../../packages/i18n/messages/en.json' with { type: 'json' };

export { en };

export const dataDir = resolve(__dirname, '..', '..', '..', '.local', 'e2e');

export interface DemoUser {
  key: string; email: string; name: string; password: string; roleName: string;
  districtCode: string | null; scopeName: string | null; totpSecret: string | null;
}

const OVERRIDES = join(dataDir, 'password-overrides.json');
const TOTP_OVERRIDES = join(dataDir, 'totp-overrides.json');

/**
 * Demo users of this e2e database, with passwords changed by earlier tests (e.g. the reset test) and two-step
 * verification turned on by earlier tests (e.g. pd2 in auth.spec) applied, so later specs can still sign them in.
 */
export function users(): Record<string, DemoUser> {
  const file = JSON.parse(readFileSync(join(dataDir, 'demo-credentials.json'), 'utf8')) as { users: DemoUser[] };
  const changed = existsSync(OVERRIDES) ? (JSON.parse(readFileSync(OVERRIDES, 'utf8')) as Record<string, string>) : {};
  const totp = existsSync(TOTP_OVERRIDES) ? (JSON.parse(readFileSync(TOTP_OVERRIDES, 'utf8')) as Record<string, string>) : {};
  return Object.fromEntries(file.users.map((u) => [u.key, { ...u, password: changed[u.key] ?? u.password, totpSecret: totp[u.key] ?? u.totpSecret }]));
}

export function rememberPassword(key: string, password: string): void {
  const changed = existsSync(OVERRIDES) ? (JSON.parse(readFileSync(OVERRIDES, 'utf8')) as Record<string, string>) : {};
  writeFileSync(OVERRIDES, JSON.stringify({ ...changed, [key]: password }));
}

/** Records a TOTP secret a test enrolled for a demo user (users() then answers the challenge for that user). */
export function rememberTotp(key: string, secret: string): void {
  const known = existsSync(TOTP_OVERRIDES) ? (JSON.parse(readFileSync(TOTP_OVERRIDES, 'utf8')) as Record<string, string>) : {};
  writeFileSync(TOTP_OVERRIDES, JSON.stringify({ ...known, [key]: secret }));
}

export function outbox(): { to: string; kind: string; link: string }[] {
  const file = join(dataDir, 'mail-outbox.jsonl');
  if (!existsSync(file)) return [];
  return readFileSync(file, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l) as { to: string; kind: string; link: string });
}

/** English UI for assertions (Telugu is the default; the Telugu test switches explicitly). */
export async function english(context: BrowserContext): Promise<void> {
  await context.addCookies([{ name: 'NEXT_LOCALE', value: 'en', url: ORIGIN }]);
}

/**
 * A TOTP code (generated in the test, RFC 6238) for a time step the server has not seen for this secret yet:
 * the server accepts steps now-1..now+1 and refuses replays, so successive sign-ins use increasing steps and
 * wait only when both the current and the next step are used.
 */
const STEPS = join(dataDir, 'totp-steps.json');
export async function freshCode(secret: string): Promise<string> {
  const used = existsSync(STEPS) ? (JSON.parse(readFileSync(STEPS, 'utf8')) as Record<string, number>) : {};
  for (;;) {
    const now = Math.floor(Date.now() / 30_000);
    const last = used[secret] ?? -Infinity;
    // Not now-1: on a slow machine it can expire between generating the code and the server checking it (the
    // sign-in then waits on /mfa until the test times out). The current or next step is always still valid.
    const step = [now, now + 1].find((s) => s > last);
    if (step !== undefined) {
      used[secret] = step;
      writeFileSync(STEPS, JSON.stringify(used));
      const totp = new OTPAuth.TOTP({ algorithm: 'SHA1', digits: 6, period: 30, secret: OTPAuth.Secret.fromBase32(secret) });
      return totp.generate({ timestamp: step * 30_000 + 1000 });
    }
    await new Promise((r) => setTimeout(r, 2000));
  }
}

export async function signInPassword(page: Page, email: string, password: string): Promise<void> {
  await page.goto('/login');
  await page.getByLabel(en.auth.login.email).fill(email);
  await page.getByLabel(en.auth.login.password, { exact: true }).fill(password);
  await page.getByRole('button', { name: en.auth.login.submit }).click();
}

/** Full sign-in of a demo user, including the TOTP challenge when the user has a factor. */
export async function signIn(page: Page, key: string): Promise<DemoUser> {
  const u = users()[key]!;
  await english(page.context());
  await signInPassword(page, u.email, u.password);
  if (u.totpSecret) {
    await expect(page.getByRole('heading', { name: en.auth.mfa.title })).toBeVisible();
    await page.getByLabel(en.auth.mfa.code).fill(await freshCode(u.totpSecret));
    await page.getByRole('button', { name: en.auth.mfa.verify }).click();
  }
  await page.waitForURL((url) => !/\/(login|mfa)/.test(url.pathname));
  return u;
}
