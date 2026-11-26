import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import {
  classifyDbError, emailSchema, firstIssueKey, generateInviteToken, hashInviteToken, inviteFormSchema, inviteTokenSchema,
  invitationLink, isInvitationExpired, mfaVerifySchema, newPasswordSchema, passwordSchema, PASSWORD_MIN_LENGTH,
  resetCompleteSchema, safeNextPath, signInSchema, totpCodeSchema,
} from '../src/index';

describe('password policy (SECURITY_DESIGN §3, mirrors supabase/config.toml)', () => {
  it('requires at least 12 characters', () => {
    expect(PASSWORD_MIN_LENGTH).toBe(12);
    const r = passwordSchema.safeParse('Short1abcde');
    expect(r.success).toBe(false);
    if (!r.success) expect(firstIssueKey(r.error)).toBe('password_too_short');
    expect(passwordSchema.safeParse('Long-enough-1A').success).toBe(true);
  });
  it('requires lower, upper case and digits', () => {
    const r = passwordSchema.safeParse('alllowercaseletters1');
    expect(r.success).toBe(false);
    if (!r.success) expect(firstIssueKey(r.error)).toBe('password_needs_mix');
  });
  it('rejects absurdly long input', () => {
    expect(passwordSchema.safeParse(`Aa1${'x'.repeat(200)}`).success).toBe(false);
  });
  it('confirmation must match', () => {
    const r = newPasswordSchema.safeParse({ password: 'Long-enough-1A', confirm: 'Long-enough-1B' });
    expect(r.success).toBe(false);
    if (!r.success) expect(firstIssueKey(r.error)).toBe('password_mismatch');
  });
  it('sign-in does not reveal the policy', () => {
    expect(signInSchema.safeParse({ email: 'a@example.invalid', password: 'x' }).success).toBe(true);
    expect(signInSchema.safeParse({ email: 'a@example.invalid', password: '' }).success).toBe(false);
  });
});

describe('Zod schemas for server actions', () => {
  it('normalises email', () => {
    expect(emailSchema.parse('  Person@Example.INVALID ')).toBe('person@example.invalid');
    const r = emailSchema.safeParse('not-an-email');
    expect(r.success).toBe(false);
    if (!r.success) expect(firstIssueKey(r.error)).toBe('email_invalid');
  });
  it('TOTP codes are exactly six digits', () => {
    expect(totpCodeSchema.safeParse('123456').success).toBe(true);
    expect(totpCodeSchema.safeParse(' 123456 ').success).toBe(true);
    expect(totpCodeSchema.safeParse('12345').success).toBe(false);
    expect(totpCodeSchema.safeParse('12345a').success).toBe(false);
    expect(mfaVerifySchema.safeParse({ code: '000000', factorId: 'f'.repeat(101) }).success).toBe(false);
  });
  it('reset completion needs exactly one of token or code', () => {
    const base = { password: 'Long-enough-1A', confirm: 'Long-enough-1A' };
    expect(resetCompleteSchema.safeParse({ ...base, token: 'a'.repeat(43) }).success).toBe(true);
    expect(resetCompleteSchema.safeParse({ ...base, code: 'abcdef123' }).success).toBe(true);
    expect(resetCompleteSchema.safeParse(base).success).toBe(false);
    expect(resetCompleteSchema.safeParse({ ...base, token: 'a'.repeat(43), code: 'abcdef123' }).success).toBe(false);
    expect(resetCompleteSchema.safeParse({ ...base, token: '../../etc' }).success).toBe(false);
  });
  it('invite form: district code, email, uuid role, optional scope', () => {
    const roleId = '3f1c5c5e-6b0a-4c8e-9d7e-2b8f4a1d9c00';
    const ok = inviteFormSchema.parse({ district: 'some-district', email: 'A@Example.Invalid', roleId, scopeGeoUnitId: 'district', fullName: '' });
    expect(ok).toEqual({ district: 'some-district', email: 'a@example.invalid', roleId, scopeGeoUnitId: null, fullName: null });
    expect(inviteFormSchema.safeParse({ district: 'Bad Code', email: 'a@example.invalid', roleId }).success).toBe(false);
    expect(inviteFormSchema.safeParse({ district: 'd', email: 'a@example.invalid', roleId: 'project_director' }).success).toBe(false);
    expect(inviteFormSchema.safeParse({ district: 'd', email: 'a@example.invalid', roleId, scopeGeoUnitId: 'x' }).success).toBe(false);
  });
  it('post-sign-in redirects stay on this site', () => {
    expect(safeNextPath('/d/some-district/geography')).toBe('/d/some-district/geography');
    expect(safeNextPath('//evil.example')).toBeNull();
    expect(safeNextPath('https://evil.example')).toBeNull();
    expect(safeNextPath('/\\evil.example')).toBeNull();
    expect(safeNextPath('/login')).toBeNull();
    expect(safeNextPath('/mfa?x=1')).toBeNull();
    expect(safeNextPath(42)).toBeNull();
  });
});

describe('invitation tokens (only a SHA-256 hash is stored)', () => {
  it('generates 43-character base64url tokens with 256 bits of entropy', () => {
    const a = generateInviteToken();
    const b = generateInviteToken();
    expect(a).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(inviteTokenSchema.safeParse(a).success).toBe(true);
    expect(a).not.toBe(b);
  });
  it('hashes exactly like the database (encode(sha256(convert_to(token, UTF8)), hex))', async () => {
    const token = generateInviteToken();
    expect(await hashInviteToken(token)).toBe(createHash('sha256').update(token, 'utf8').digest('hex'));
    expect(await hashInviteToken(token)).toMatch(/^[0-9a-f]{64}$/);
  });
  it('refuses to hash something that is not a token', async () => {
    await expect(hashInviteToken('short')).rejects.toThrow();
  });
  it('expiry is exclusive and unparseable dates count as expired', () => {
    const now = new Date('2026-11-26T10:00:00Z');
    expect(isInvitationExpired('2026-11-26T10:00:01Z', now)).toBe(false);
    expect(isInvitationExpired('2026-11-26T10:00:00Z', now)).toBe(true);
    expect(isInvitationExpired(new Date('2026-11-25T00:00:00Z'), now)).toBe(true);
    expect(isInvitationExpired('garbage', now)).toBe(true);
  });
  it('builds the link on the portal origin', () => {
    expect(invitationLink('http://localhost:3001/', 'abc')).toBe('http://localhost:3001/invite/abc');
  });
});

describe('database errors are reduced to user-safe codes', () => {
  it('maps SQLSTATEs', () => {
    expect(classifyDbError('42501')).toBe('forbidden');
    expect(classifyDbError('23505')).toBe('conflict');
    expect(classifyDbError('23514')).toBe('invalid');
    expect(classifyDbError('P0002')).toBe('not_found');
    expect(classifyDbError('22023', 'invitation: expired')).toBe('expired');
    expect(classifyDbError(undefined)).toBe('unavailable');
  });
});
