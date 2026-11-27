import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { accessDecision, generateInviteToken, generateTemporaryPassword, hashInviteToken, invitationLink, needsTwoStep, type CookieJar } from '@serp/auth';
import {
  geoRowSchema, historyRowSchema, myContextSchema, officeRowSchema, queueRowSchema, savedInstitutionSchema, savedItemSchema, siteListRowSchema, siteSchema,
  staffRowSchema, websiteOverviewSchema,
} from '@serp/db';
import { productCategorySchema, productItemSchema, publicProductSchema } from '@serp/db/products';
import { currentTotp, TOTP_PERIOD_SECONDS } from '../src/crypto';
import { findRepoRoot } from '../src/database';
import type { DemoUser } from '../src/demo-users';
import { getLocalStack, LOCAL_DRAFT_SLUG, LOCAL_DRAFT_TITLE, LOCAL_HOST_SUFFIX, LocalStandInRefused, readOutbox, type LocalStack } from '../src/index';

/**
 * Integration test of the local stand-in: a real PGlite with the real migrations and seeds, the local auth
 * provider, and the portal RPC functions called with per-request JWT claims, so real RLS decides every row.
 */

class Jar implements CookieJar {
  private store = new Map<string, string>();
  get(name: string) { return this.store.get(name); }
  getAll() { return [...this.store].map(([name, value]) => ({ name, value })); }
  set(name: string, value: string) { this.store.set(name, value); }
  delete(name: string) { this.store.delete(name); }
}

const root = findRepoRoot();
const dataDir = join(root, '.local', 'vitest-stack');
let stack: LocalStack;
let users: Record<string, DemoUser>;
const saved = { ...process.env };

beforeAll(async () => {
  Object.assign(process.env, {
    SERP_AUTH_MODE: 'local', SERP_LOCAL_DATA_DIR: dataDir, SERP_LOCAL_RESET: '1',
    SERP_SESSION_SECRET: 'vitest-session-secret-0123456789abcdef',
  });
  delete process.env.VERCEL; delete process.env.VERCEL_ENV; delete process.env.SERP_ENV;
  stack = await getLocalStack();
  const file = JSON.parse(readFileSync(join(dataDir, 'demo-credentials.json'), 'utf8')) as { users: DemoUser[] };
  users = Object.fromEntries(file.users.map((u) => [u.key, u]));
});

afterAll(async () => {
  await stack?.db.close();
  process.env = saved;
});

const sessions = new Map<string, Jar>();

/** Signs a demo user in once and reuses the session: a TOTP code (time step) can be used only once. */
async function signIn(key: string, withTotp = true) {
  const cached = sessions.get(key);
  if (cached) return stack.auth(cached);
  const jar = new Jar();
  sessions.set(key, jar);
  const auth = stack.auth(jar);
  const u = users[key]!;
  expect(await auth.signInWithPassword(u.email, u.password)).toMatchObject({ ok: true });
  if (withTotp && u.totpSecret) {
    // The next step: tests that verify by hand use the current step earlier, so steps only increase.
    const code = currentTotp(u.totpSecret, Date.now() + TOTP_PERIOD_SECONDS * 1000);
    expect(await stack.auth(jar).verifyTotp(null, code)).toEqual({ ok: true });
  }
  return stack.auth(jar);
}

const ctxOf = async (auth: ReturnType<LocalStack['auth']>) => myContextSchema.parse(await stack.rpc(auth, 'my_context', {}));

describe('local stand-in', () => {
  it('refuses to start a second time with VERCEL set (fresh process state)', async () => {
    const g = globalThis as unknown as { __serpLocalStack?: { promise?: Promise<unknown> } };
    const kept = g.__serpLocalStack;
    g.__serpLocalStack = {};
    process.env.VERCEL = '1';
    try {
      await expect(getLocalStack()).rejects.toBeInstanceOf(LocalStandInRefused);
    } finally {
      delete process.env.VERCEL;
      g.__serpLocalStack = kept;
    }
  });

  it('seeds demo users for both pilots from configuration, with example.invalid emails', () => {
    expect(Object.keys(users).sort()).toEqual(['apm1', 'crp1', 'da1', 'dpm1', 'ended1', 'ifc1', 'pd1', 'pd2', 'super']);
    expect(Object.values(users).every((u) => u.email.endsWith('@example.invalid'))).toBe(true);
    expect(users.pd1!.districtCode).not.toBe(users.pd2!.districtCode);
    expect(users.apm1!.scopeName).toBeTruthy();
  });

  it('wrong password is refused; repeated failures back off', async () => {
    const auth = stack.auth(new Jar());
    expect(await auth.signInWithPassword(users.dpm1!.email, 'Wrong-password-1')).toEqual({ ok: false, reason: 'invalid' });
    let last: unknown;
    for (let i = 0; i < 6; i++) last = await auth.signInWithPassword('nobody.here@example.invalid', 'Wrong-password-1');
    expect(last).toMatchObject({ ok: false, reason: 'locked' });
  });

  it('two-step is optional (OPEN_DECISIONS #45): an enrolled PD is still asked for the code, then reaches aal2', async () => {
    const jar = new Jar();
    const auth = stack.auth(jar);
    expect(await auth.signInWithPassword(users.pd1!.email, users.pd1!.password)).toMatchObject({ ok: true });
    let ctx = await ctxOf(stack.auth(jar));
    expect(ctx.aal).toBe('aal1');
    expect(ctx.mfa_required).toBe(false);
    // The role no longer requires it, but this user has a verified factor, so the portal asks for the code.
    expect(needsTwoStep(ctx, await stack.auth(jar).getAssurance())).toBe(true);
    expect(await stack.auth(jar).verifyTotp(null, '000000')).toMatchObject({ ok: false });
    expect(await stack.auth(jar).verifyTotp(null, currentTotp(users.pd1!.totpSecret!))).toEqual({ ok: true });
    ctx = await ctxOf(stack.auth(jar));
    expect(ctx.aal).toBe('aal2');
    expect(ctx.districts.map((d) => d.code)).toEqual([users.pd1!.districtCode]);
  });

  it('a TOTP code cannot be replayed', async () => {
    const u = users.da1!;
    // A code three steps ahead is outside the ±1 step window.
    const jar = new Jar();
    await stack.auth(jar).signInWithPassword(u.email, u.password);
    expect((await stack.auth(jar).verifyTotp(null, currentTotp(u.totpSecret!, Date.now() + 3 * TOTP_PERIOD_SECONDS * 1000))).ok).toBe(false);
    // A valid code works once; the same code in a second session is refused.
    const jar2 = new Jar();
    await stack.auth(jar2).signInWithPassword(u.email, u.password);
    const fresh = currentTotp(u.totpSecret!);
    expect(await stack.auth(jar2).verifyTotp(null, fresh)).toEqual({ ok: true });
    const jar3 = new Jar();
    await stack.auth(jar3).signInWithPassword(u.email, u.password);
    expect(await stack.auth(jar3).verifyTotp(null, fresh)).toEqual({ ok: false, reason: 'invalid' });
  });

  it('enrolment: an unenrolled PD enrols a factor and reaches aal2', async () => {
    const jar = new Jar();
    await stack.auth(jar).signInWithPassword(users.pd2!.email, users.pd2!.password);
    expect((await stack.auth(jar).getAssurance()).verifiedFactors).toBe(0);
    const e = await stack.auth(jar).enrollTotp();
    expect(e.uri).toMatch(/^otpauth:\/\/totp\//);
    expect(e.qrImageUrl).toMatch(/^data:image\/svg\+xml/);
    expect(await stack.auth(jar).verifyTotp(e.factorId, currentTotp(e.secret))).toEqual({ ok: true });
    expect(await stack.auth(jar).getAssurance()).toEqual({ current: 'aal2', next: 'aal2', verifiedFactors: 1 });
  });

  it('APM sees only the villages of its own mandal through the RPC (RLS)', async () => {
    const auth = await signIn('apm1');
    const district = users.apm1!.districtCode!;
    const mandals = geoRowSchema.array().parse(await stack.rpc(auth, 'district_geo', { p_district_code: district, p_parent_id: null }));
    expect(mandals).toHaveLength(1);
    expect(mandals[0]!.name_en).toBe(users.apm1!.scopeName);
    const villages = geoRowSchema.array().parse(await stack.rpc(auth, 'district_geo', { p_district_code: district, p_parent_id: mandals[0]!.id }));
    expect(villages.length).toBe(mandals[0]!.child_count);

    const pd = await signIn('pd1');
    const all = geoRowSchema.array().parse(await stack.rpc(pd, 'district_geo', { p_district_code: district, p_parent_id: null }));
    expect(all.length).toBeGreaterThan(1);
    const other = all.find((m) => m.id !== mandals[0]!.id)!;
    expect(await stack.rpc(auth, 'district_geo', { p_district_code: district, p_parent_id: other.id })).toEqual([]);
  });

  it('a PD sees nothing of the other pilot', async () => {
    const pd = await signIn('pd1');
    expect(await stack.rpc(pd, 'district_geo', { p_district_code: users.pd2!.districtCode!, p_parent_id: null })).toEqual([]);
    expect(await stack.rpc(pd, 'district_staff', { p_district_code: users.pd2!.districtCode! })).toEqual([]);
  });

  it('an ended assignment signs in but has no access', async () => {
    const auth = await signIn('ended1');
    const ctx = await ctxOf(auth);
    expect(ctx.has_active_assignment).toBe(false);
    expect(ctx.districts).toEqual([]);
  });

  it('invite -> deliver (local outbox) -> preview -> accept -> sign in as the new APM', async () => {
    const da = await signIn('da1');
    const district = users.da1!.districtCode!;
    const roles = (await stack.rpc(da, 'invite_roles', { p_district_code: district })) as { id: string; level: number }[];
    const crp = roles.reduce((lo, r) => (r.level < lo.level ? r : lo));
    const token = generateInviteToken();
    const created = await stack.rpc(da, 'create_invitation', {
      p_district_code: district, p_email: 'Invitee.Vitest@Example.Invalid', p_full_name: 'Demo Invitee',
      p_role_id: crp.id, p_scope_geo_unit_id: null, p_token_hash: await hashInviteToken(token),
    });
    expect(created).toHaveLength(1);
    await stack.invitations.deliver({ to: 'invitee.vitest@example.invalid', link: invitationLink('http://localhost:3001', token), districtName: district, roleName: 'x', expiresAt: 'x' });
    expect(readOutbox(dataDir).some((m) => m.link.endsWith(token))).toBe(true);

    expect((await stack.invitations.preview(token))?.status).toBe('pending');
    expect(await stack.invitations.accept(token, { fullName: 'Demo Invitee', password: 'Invitee-pass-123' })).toEqual({ ok: true, email: 'invitee.vitest@example.invalid' });
    expect(await stack.invitations.accept(token, { fullName: 'Demo Invitee', password: 'Invitee-pass-123' })).toEqual({ ok: false, reason: 'used' });

    const jar = new Jar();
    expect(await stack.auth(jar).signInWithPassword('invitee.vitest@example.invalid', 'Invitee-pass-123')).toMatchObject({ ok: true });
    const ctx = await ctxOf(stack.auth(jar));
    expect(ctx.has_active_assignment).toBe(true);
    expect(ctx.districts.map((d) => d.code)).toEqual([district]);

    const staff = staffRowSchema.array().parse(await stack.rpc(da, 'district_staff', { p_district_code: district }));
    expect(staff.some((s) => s.email === 'invitee.vitest@example.invalid')).toBe(true);
  });

  it('a refused acceptance leaves no account behind', async () => {
    const pd = await signIn('pd1');
    void pd;
    const token = generateInviteToken();
    // An unknown token: nothing is created.
    expect(await stack.invitations.accept(token, { fullName: 'X', password: 'Whatever-pass-1' })).toEqual({ ok: false, reason: 'not_found' });
    const n = await stack.db.query<{ n: number }>(`select count(*)::int as n from auth.users where email like 'x%@example.invalid'`);
    expect(n.rows[0]?.n).toBe(0);
  });

  it('password reset via the local outbox link', async () => {
    const auth = stack.auth(new Jar());
    await auth.requestPasswordReset(users.dpm1!.email, 'http://localhost:3001/reset');
    await auth.requestPasswordReset('unknown.person@example.invalid', 'http://localhost:3001/reset');
    const mail = readOutbox(dataDir).filter((m) => m.kind === 'password_reset');
    expect(mail.map((m) => m.to)).toEqual([users.dpm1!.email]);
    const token = new URL(mail[0]!.link).searchParams.get('token')!;
    expect(await auth.completePasswordReset({ token }, 'Brand-new-pass-42')).toEqual({ ok: true });
    expect(await auth.completePasswordReset({ token }, 'Brand-new-pass-43')).toEqual({ ok: false, reason: 'invalid' });
    expect(await stack.auth(new Jar()).signInWithPassword(users.dpm1!.email, users.dpm1!.password)).toEqual({ ok: false, reason: 'invalid' });
    expect(await stack.auth(new Jar()).signInWithPassword(users.dpm1!.email, 'Brand-new-pass-42')).toMatchObject({ ok: true });
    users.dpm1 = { ...users.dpm1!, password: 'Brand-new-pass-42' }; // later tests sign in with the new password
  });

  it('a forged session cookie is ignored', async () => {
    const jar = new Jar();
    jar.set('serp_local_session', 'eyJmYWtlIjoxfQ.forged');
    expect(await stack.auth(jar).getSession()).toBeNull();
  });

  it('the invitation token hash matches what was stored', async () => {
    const t = generateInviteToken();
    expect(await hashInviteToken(t)).toMatch(/^[0-9a-f]{64}$/);
  });
});

describe('public site transport (ADR-24): role anon through public_site.*', () => {
  it('lists the switched-on sites with their local <code>.localhost hostname', async () => {
    const sites = siteListRowSchema.array().parse(await stack.publicRpc('sites', {}));
    expect(sites.length).toBeGreaterThanOrEqual(2);
    for (const s of sites) expect(s.primary_hostname).toBe(`${s.code}${LOCAL_HOST_SUFFIX}`);
    const resolved = await stack.publicRpc('resolve_host', { p_hostname: `${sites[0]?.code}${LOCAL_HOST_SUFFIX}` });
    expect(resolved).toEqual([{ code: sites[0]?.code }]);
  });
  it('never returns the seeded draft page, and an unknown district has no site', async () => {
    const sites = siteListRowSchema.array().parse(await stack.publicRpc('sites', {}));
    const code = sites[0]?.code ?? '';
    expect(await stack.publicRpc('page', { p_code: code, p_kind: 'page', p_slug: LOCAL_DRAFT_SLUG })).toEqual([]);
    expect(JSON.stringify(await stack.publicRpc('pages', { p_code: code, p_kind: null }))).not.toContain(LOCAL_DRAFT_TITLE);
    expect(await stack.publicRpc('site', { p_code: 'no-such-district' })).toBeNull();
    expect(siteSchema.parse(await stack.publicRpc('site', { p_code: code })).lgd.mandals).toBeGreaterThan(0);
  });
  it('anon cannot reach the portal functions', async () => {
    await expect(stack.db.transaction(async (tx) => {
      await tx.query(`select set_config('request.jwt.claims', '{"role":"anon"}', true), set_config('role', 'anon', true)`);
      return tx.query('select portal.my_context()');
    })).rejects.toThrow(/permission denied/);
  });
});

describe('Website Manager (DATABASE_DESIGN §10.2): published in the portal = visible through the public transport', () => {
  const office = (district: string, id: string | null, name: string, submit: boolean) => ({
    p_district_code: district, p_id: id, p_row_version: null, p_kind: 'drda', p_geo_unit_id: null, p_name_en: name, p_name_te: null,
    p_address_en: 'Office address', p_address_te: null, p_phone: null, p_email: null, p_hours_en: null, p_hours_te: null,
    p_services_en: null, p_services_te: null, p_sort_order: '10', p_submit: submit ? 'true' : 'false',
  });
  const move = (district: string, id: string, action: string, note: string | null = null) => ({
    p_district_code: district, p_item_type: 'office', p_id: id, p_action: action, p_note: note,
  });

  it('DPM drafts and submits, PD approves (cannot publish), DA publishes and withdraws; anon sees only the published state', async () => {
    const district = users.dpm1!.districtCode!;
    const name = `Website manager test office ${Date.now()}`;
    const dpm = await signIn('dpm1');
    const saved = savedItemSchema.array().length(1).parse(await stack.rpc(dpm, 'website_save_office', office(district, null, name, false)))[0]!;
    expect(saved.saved_status).toBe('draft');
    const publicNames = async () => (officeRowSchema.array().parse(await stack.publicRpc('offices', { p_code: district }))).map((o) => o.name_en);
    expect(await publicNames()).not.toContain(name);

    expect(await stack.rpc(dpm, 'website_transition', move(district, saved.saved_id, 'submit'))).toBe('in_review');
    await expect(stack.rpc(dpm, 'website_transition', move(district, saved.saved_id, 'approve'))).rejects.toMatchObject({ code: '42501' });

    const pd = await signIn('pd1');
    expect(await stack.rpc(pd, 'website_transition', move(district, saved.saved_id, 'approve'))).toBe('approved');
    await expect(stack.rpc(pd, 'website_transition', move(district, saved.saved_id, 'publish'))).rejects.toMatchObject({ code: '42501' });
    expect(await publicNames()).not.toContain(name);

    const da = await signIn('da1');
    expect(await stack.rpc(da, 'website_transition', move(district, saved.saved_id, 'publish'))).toBe('published');
    expect(await publicNames()).toContain(name);

    const queue = queueRowSchema.array().parse(await stack.rpc(pd, 'website_queue', { p_district_code: district }));
    expect(queue.map((q) => q.id)).not.toContain(saved.saved_id);
    const history = historyRowSchema.array().parse(await stack.rpc(pd, 'website_history', { p_district_code: district, p_item_type: 'office', p_id: saved.saved_id }));
    expect(history.filter((h) => h.event === 'status').map((h) => h.to_status).sort()).toEqual(['approved', 'in_review', 'published']);

    expect(await stack.rpc(da, 'website_transition', move(district, saved.saved_id, 'withdraw', 'Test over'))).toBe('withdrawn');
    expect(await publicNames()).not.toContain(name);
    const overview = websiteOverviewSchema.parse(await stack.rpc(da, 'website_overview', { p_district_code: district }));
    expect(overview.can).toMatchObject({ publish: true, approve: false });
  });

  it('a user of the other pilot cannot see the items of the first pilot', async () => {
    const pd2 = await signIn('pd2', false);
    expect(await stack.rpc(pd2, 'website_offices', { p_district_code: users.dpm1!.districtCode!, p_id: null })).toEqual([]);
    expect(await stack.rpc(pd2, 'website_overview', { p_district_code: users.dpm1!.districtCode! })).toBeNull();
  });
});

describe('Institution Registry and Data Exchange (DATABASE_DESIGN §4.5, §9.1) through the string-argument transport', () => {
  it('DPM adds an MS and uploads a VO file; PD commits; the imported VO is linked; another district sees nothing', async () => {
    const district = users.dpm1!.districtCode!;
    const tag = Date.now().toString(36);
    const dpm = await signIn('dpm1');
    const mandals = geoRowSchema.array().parse(await stack.rpc(dpm, 'district_geo', { p_district_code: district, p_parent_id: null }));
    const mandal = mandals[0]!;
    const ms = savedInstitutionSchema.parse((await stack.rpc(dpm, 'inst_save', {
      p_district_code: district, p_id: null, p_row_version: null, p_type_code: 'ms', p_geo_unit_id: mandal.id, p_official_code: `T-MS-${tag}`,
      p_name_en: `Transport MS ${tag}`, p_name_te: null, p_formed_on: '2015-04-05', p_status: 'active', p_parent_id: null, p_details: null,
    }) as unknown[])[0]);
    const batch = String(await stack.rpc(dpm, 'exchange_upload', {
      p_district_code: district, p_template_code: 'inst.vo', p_external_system: 'district_register', p_file_name: 'vos.csv', p_file_kind: 'csv',
      p_file_sha256: 'ab'.repeat(32), p_file_bytes: '120', p_sheet_name: null,
      p_headers: JSON.stringify(['Code', 'Name', 'Mandal', 'MS code']),
      p_rows: JSON.stringify([[`T-VO-${tag}`, `Transport VO ${tag}`, mandal.name_en, `T-MS-${tag}`]]),
    }));
    const counts = await stack.rpc(dpm, 'exchange_map', {
      p_district_code: district, p_batch_id: batch, p_mapping: JSON.stringify({ official_code: 'Code', name_en: 'Name', mandal: 'Mandal', parent_code: 'MS code' }),
    });
    expect(counts).toEqual({ insert: 1 });
    // The DPM may commit too (OPEN_DECISIONS #281); here the PD commits, so the DPM can verify afterwards.
    const pd = await signIn('pd1');
    expect(await stack.rpc(pd, 'exchange_commit', { p_district_code: district, p_batch_id: batch })).toEqual({ inserted: 1, updated: 0, skipped: 0 });
    const vos = await stack.rpc(pd, 'inst_list', {
      p_district_code: district, p_type_code: 'vo', p_mandal_id: null, p_status: null, p_completeness: null, p_trust: null,
      p_search: `Transport VO ${tag}`, p_limit: '10', p_offset: '0',
    }) as { id: string; parent_id: string }[];
    expect(vos).toHaveLength(1);
    expect(vos[0]!.parent_id).toBe(ms.saved_id);
    // The PD committed (wrote) the record, so the PD cannot verify it; the DPM can.
    await expect(stack.rpc(pd, 'inst_verify', { p_district_code: district, p_item: 'institution', p_id: vos[0]!.id, p_action: 'verify' }))
      .rejects.toMatchObject({ code: '42501' });
    expect(await stack.rpc(dpm, 'inst_verify', { p_district_code: district, p_item: 'institution', p_id: vos[0]!.id, p_action: 'verify' }))
      .toBe('verified');
    const pd2 = await signIn('pd2', false);
    expect(await stack.rpc(pd2, 'inst_get', { p_district_code: district, p_id: vos[0]!.id })).toBeNull();
    expect(await stack.rpc(pd2, 'exchange_batches', { p_district_code: district, p_id: null })).toEqual([]);
  });
});

describe('local stand-in: admin Add user (ROLE_PERMISSION_MATRIX §1.3)', () => {
  it('DA records the request, the job creates the account, the user must change the temporary password, then works', async () => {
    const da = await signIn('da1');
    const district = users.da1!.districtCode!;
    const roles = (await stack.rpc(da, 'invite_roles', { p_district_code: district })) as { id: string; level: number }[];
    const lowest = roles.reduce((lo, r) => (r.level < lo.level ? r : lo));
    const requestId = (await stack.rpc(da, 'add_user_begin', {
      p_district_code: district, p_email: 'Added.Vitest@Example.Invalid', p_full_name: 'Demo Added', p_role_id: lowest.id, p_scope_geo_unit_id: null,
    })) as string;
    const temporaryPassword = generateTemporaryPassword();
    const created = await stack.userAdmin.createAccount({
      requestId, email: 'added.vitest@example.invalid', fullName: 'Demo Added', officePhone: '08922 123456', temporaryPassword,
    });
    expect(created).toMatchObject({ ok: true });
    // Never stored in clear: only the scrypt hash.
    const stored = await stack.db.query<{ password_hash: string }>(
      `select c.password_hash from local_auth.credentials c join auth.users u on u.id = c.user_id where u.email = 'added.vitest@example.invalid'`);
    expect(stored.rows[0]?.password_hash.startsWith('scrypt$')).toBe(true);
    expect(stored.rows[0]?.password_hash).not.toContain(temporaryPassword);

    const jar = new Jar();
    expect(await stack.auth(jar).signInWithPassword('added.vitest@example.invalid', temporaryPassword)).toMatchObject({ ok: true });
    const user = stack.auth(jar);
    let ctx = await ctxOf(user);
    expect(ctx.user?.must_change_password).toBe(true);
    expect(accessDecision(ctx, await user.getAssurance())).toEqual({ kind: 'change_password' });
    expect(ctx.districts).toEqual([]);

    expect(await user.changePassword(temporaryPassword)).toEqual({ ok: false, reason: 'same' });
    expect(await user.changePassword('Own-pass-Vitest-1')).toEqual({ ok: true });
    await stack.userAdmin.passwordChanged(created.ok ? created.userId : '');
    ctx = await ctxOf(user);
    expect(ctx.user?.must_change_password).toBe(false);
    expect(ctx.districts.map((d) => d.code)).toEqual([district]);
    expect(await stack.auth(new Jar()).signInWithPassword('added.vitest@example.invalid', temporaryPassword)).toEqual({ ok: false, reason: 'invalid' });
    expect(await stack.auth(new Jar()).signInWithPassword('added.vitest@example.invalid', 'Own-pass-Vitest-1')).toMatchObject({ ok: true });

    // Reset: a new temporary password, the old sessions end, the change is forced again.
    const userId = created.ok ? created.userId : '';
    expect(await stack.rpc(da, 'reset_user_password', { p_district_code: district, p_user_id: userId })).toBe(true);
    const again = generateTemporaryPassword();
    expect(await stack.userAdmin.setTemporaryPassword(userId, again)).toEqual({ ok: true });
    expect(await stack.auth(jar).getSession()).toBeNull();
    const jar2 = new Jar();
    expect(await stack.auth(jar2).signInWithPassword('added.vitest@example.invalid', again)).toMatchObject({ ok: true });
    expect((await ctxOf(stack.auth(jar2))).user?.must_change_password).toBe(true);
  });

  it('a refused completion leaves no account behind; an existing email is reported', async () => {
    const da = await signIn('da1');
    const district = users.da1!.districtCode!;
    const roles = (await stack.rpc(da, 'invite_roles', { p_district_code: district })) as { id: string; level: number }[];
    const lowest = roles.reduce((lo, r) => (r.level < lo.level ? r : lo));
    const requestId = (await stack.rpc(da, 'add_user_begin', {
      p_district_code: district, p_email: 'refused.vitest@example.invalid', p_full_name: 'Refused', p_role_id: lowest.id, p_scope_geo_unit_id: null,
    })) as string;
    // The email in the job differs from the recorded request: the database refuses, the transaction leaves nothing.
    expect(await stack.userAdmin.createAccount({
      requestId, email: 'other.vitest@example.invalid', fullName: 'Refused', officePhone: null, temporaryPassword: generateTemporaryPassword(),
    })).toEqual({ ok: false, reason: 'invalid' });
    const n = await stack.db.query<{ n: number }>(`select count(*)::int as n from auth.users where email in ('refused.vitest@example.invalid', 'other.vitest@example.invalid')`);
    expect(n.rows[0]?.n).toBe(0);
    expect(await stack.userAdmin.createAccount({
      requestId, email: users.pd1!.email, fullName: 'X', officePhone: null, temporaryPassword: generateTemporaryPassword(),
    })).toEqual({ ok: false, reason: 'account_exists' });
  });

  it('a PD cannot add users (RLS)', async () => {
    const pd = await signIn('pd1');
    const district = users.pd1!.districtCode!;
    const da = await signIn('da1');
    const roles = (await stack.rpc(da, 'invite_roles', { p_district_code: district })) as { id: string }[];
    await expect(stack.rpc(pd, 'add_user_begin', {
      p_district_code: district, p_email: 'pd.add@example.invalid', p_full_name: 'X', p_role_id: roles[0]!.id, p_scope_geo_unit_id: null,
    })).rejects.toMatchObject({ code: '42501' });
  });
});

describe('Product catalogue (DATABASE_DESIGN §10.3): published in the portal = visible through the public transport, producer hidden', () => {
  const save = (district: string, name: string, category: string) => ({
    p_district_code: district, p_id: null, p_row_version: null, p_slug: null, p_category: category, p_name_en: name, p_name_te: null,
    p_te_working: 'false', p_description_en: 'Made by the group', p_description_te: null, p_unit_en: null, p_unit_te: null, p_price_inr: null,
    p_min_order_en: null, p_min_order_te: null, p_availability_en: 'All year', p_availability_te: null, p_producer_type: 'shg',
    p_producer_institution_id: null, p_consent_recorded_on: new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10),
    p_note_en: null, p_note_te: null, p_sort_order: '10', p_submit: 'true',
  });
  const move = (district: string, id: string, action: string, note: string | null = null) => ({ p_district_code: district, p_id: id, p_action: action, p_note: note });

  it('DPM sends for review, PD approves, DA publishes; anon reads it with no producer column; withdrawn = gone', async () => {
    const district = users.dpm1!.districtCode!;
    const name = `Local stack test product ${Date.now()}`;
    const dpm = await signIn('dpm1');
    const categories = productCategorySchema.array().parse(await stack.rpc(dpm, 'product_categories', { p_district_code: district }));
    expect(categories.length).toBeGreaterThan(0);
    const saved = savedItemSchema.array().length(1).parse(await stack.rpc(dpm, 'product_save', save(district, name, categories[0]!.key)))[0]!;
    expect(saved.saved_status).toBe('in_review');
    const publicNames = async () => publicProductSchema.array().parse(await stack.publicRpc('products', { p_code: district })).map((p) => p.name_en);
    expect(await publicNames()).not.toContain(name);

    const pd = await signIn('pd1');
    expect(await stack.rpc(pd, 'product_transition', move(district, saved.saved_id, 'approve'))).toBe('approved');
    await expect(stack.rpc(pd, 'product_transition', move(district, saved.saved_id, 'publish'))).rejects.toMatchObject({ code: '42501' });
    const da = await signIn('da1');
    expect(await stack.rpc(da, 'product_transition', move(district, saved.saved_id, 'publish'))).toBe('published');
    expect(await publicNames()).toContain(name);
    const one = await stack.publicRpc('product', { p_code: district, p_slug: productItemSchema.parse(
      (await stack.rpc(da, 'products', { p_district_code: district, p_id: saved.saved_id }) as unknown[])[0]).slug });
    expect(JSON.stringify(one)).not.toMatch(/producer_institution|consent|source_record/);

    expect(await stack.rpc(da, 'product_transition', move(district, saved.saved_id, 'withdraw', 'Test over'))).toBe('withdrawn');
    expect(await publicNames()).not.toContain(name);
  });
});

describe('local file store (stand-in for Supabase Storage, field evidence)', () => {
  it('uploads and downloads only as the storage rule allows (authz.field_evidence_object), never overwrites', async () => {
    const crp = await signIn('crp1');
    const district = users.crp1!.districtCode!;
    const mandal = (await stack.db.query<{ id: string }>(
      `select g.id from geo.geo_units g join core.districts d on d.id = g.district_id where d.code = $1 and g.level = 'mandal' and g.name_en = $2`,
      [district, users.apm1!.scopeName])).rows[0]!.id;
    const visit = (await stack.rpc(crp, 'field_save_visit', {
      p_district_code: district, p_id: null, p_row_version: null, p_geo_unit_id: mandal, p_subject_type: null, p_subject_id: null,
      p_visited_on: null, p_purpose: 'monitoring', p_notes: 'Vitest visit', p_location_consent: 'false', p_location_precision: 'none',
      p_latitude: null, p_longitude: null, p_accuracy_m: null, p_task_id: null, p_source: 'portal', p_client_uuid: null,
    }) as { saved_id: string }[])[0]!.saved_id;
    const bytes = new TextEncoder().encode('%PDF-1.4 vitest');
    const added = (await stack.rpc(crp, 'field_add_evidence', {
      p_district_code: district, p_visit_id: visit, p_report_id: null, p_mime_type: 'application/pdf', p_bytes: String(bytes.length),
      p_sha256: 'ab'.repeat(32), p_caption: null, p_captured_at: null, p_location_consent: 'false', p_location_precision: 'none',
      p_latitude: null, p_longitude: null, p_accuracy_m: null, p_client_uuid: null,
    }) as { evidence_id: string; storage_bucket: string; storage_path: string }[])[0]!;
    expect(added.storage_path.startsWith(`district/${district}/field/`)).toBe(true);
    expect(added.storage_path.endsWith(`/${added.evidence_id}.pdf`)).toBe(true);

    const dpm = await signIn('dpm1');
    await expect(stack.uploadFile(dpm, added.storage_bucket, added.storage_path, bytes)).rejects.toThrow(/not allowed/);
    await expect(stack.uploadFile(crp, added.storage_bucket, '../../etc/passwd', bytes)).rejects.toThrow(/unknown bucket or path/);
    await stack.uploadFile(crp, added.storage_bucket, added.storage_path, bytes);
    expect(await stack.downloadFile(crp, added.storage_bucket, added.storage_path)).toBeNull(); // not confirmed yet
    await stack.rpc(crp, 'field_confirm_evidence', { p_district_code: district, p_id: added.evidence_id });
    await expect(stack.uploadFile(crp, added.storage_bucket, added.storage_path, bytes)).rejects.toThrow();
    expect((await stack.downloadFile(crp, added.storage_bucket, added.storage_path))?.contentType).toBe('application/pdf');
    expect((await stack.downloadFile(dpm, added.storage_bucket, added.storage_path))?.bytes).toEqual(bytes); // field.evidence.read (D)
    expect(await stack.downloadFile(await signIn('pd2'), added.storage_bucket, added.storage_path)).toBeNull(); // another district
  });
});
