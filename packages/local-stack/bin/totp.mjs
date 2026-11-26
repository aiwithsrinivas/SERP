// pnpm local:totp <user-key> — prints the current TOTP code of a demo user of the LOCAL stand-in (ADR-22).
import { readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import * as OTPAuth from 'otpauth';

const root = resolve(import.meta.dirname, '..', '..', '..');
const dir = process.env.SERP_LOCAL_DATA_DIR ? resolve(root, process.env.SERP_LOCAL_DATA_DIR) : join(root, '.local', 'portal-dev');
const { users } = JSON.parse(readFileSync(join(dir, 'demo-credentials.json'), 'utf8'));
const key = process.argv[2];
const user = users.find((u) => u.key === key || u.email === key);
if (!user) {
  console.error(`unknown demo user "${key}". Known: ${users.map((u) => u.key).join(', ')}`);
  process.exit(1);
}
if (!user.totpSecret) {
  console.error(`${user.email} has no pre-enrolled TOTP factor`);
  process.exit(1);
}
const totp = new OTPAuth.TOTP({ algorithm: 'SHA1', digits: 6, period: 30, secret: OTPAuth.Secret.fromBase32(user.totpSecret) });
const left = 30 - (Math.floor(Date.now() / 1000) % 30);
console.log(`${user.email}: ${totp.generate()} (valid for about ${left} s; each code works once)`);
