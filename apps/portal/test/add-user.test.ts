import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { CreateAccountResult, NewAccount, SetPasswordResult, UserAdminService } from '@serp/auth';
import { RpcError, portalRpc } from '@serp/db';
import type { UserAdminBackend } from '@/server/users';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';

/**
 * Admin "Add user" server action and orchestration (apps/portal/src/server/users.ts, staff/user-actions.ts) against a
 * fake backend: the order of the steps (database first, then the server-only job), compensation when a step fails,
 * that the temporary password is returned once and never logged or sent to the database. The database rules
 * themselves are tested in pgTAP 230; the end-to-end flow in e2e/users.spec.ts.
 */

const DISTRICT = 'test-district';
const ADMIN = '00000000-0000-4000-8000-00000000000a';
const ROLE = '00000000-0000-4000-8000-0000000000b1';
const REQUEST = '00000000-0000-4000-8000-0000000000c1';
const NEW_USER = '00000000-0000-4000-8000-0000000000d1';

interface Fake {
  rpc: ReturnType<typeof vi.fn>;
  userAdmin: () => Promise<UserAdminService>;
  createAccount: ReturnType<typeof vi.fn<(a: NewAccount) => Promise<CreateAccountResult>>>;
  setTemporaryPassword: ReturnType<typeof vi.fn<(id: string, pw: string) => Promise<SetPasswordResult>>>;
  calls: string[];
}

function fakeBackend(): Fake {
  const calls: string[] = [];
  const createAccount = vi.fn(async (a: NewAccount): Promise<CreateAccountResult> => {
    calls.push(`job:createAccount:${a.requestId}`);
    return { ok: true, userId: NEW_USER };
  });
  const setTemporaryPassword = vi.fn(async (id: string): Promise<SetPasswordResult> => {
    calls.push(`job:setTemporaryPassword:${id}`);
    return { ok: true };
  });
  const rpc = vi.fn(async (name: string) => {
    calls.push(`rpc:${name}`);
    if (name === 'add_user_begin') return REQUEST;
    if (name === 'set_user_status') return true;
    return true;
  });
  return {
    rpc, createAccount, setTemporaryPassword, calls,
    userAdmin: async () => ({ createAccount, setTemporaryPassword, passwordChanged: vi.fn() }),
  };
}

let be: Fake;
vi.mock('next/cache', () => ({ revalidatePath: vi.fn() }));
vi.mock('@/server/session', () => ({
  requireDistrict: vi.fn(async () => ({ be, session: { userId: ADMIN, email: 'da@example.invalid', aal: 'aal2' } })),
}));

const { addUserAction, resetPasswordAction, setUserStatusAction } = await import('@/app/(app)/d/[district]/staff/user-actions');
const { addUser, resetUserPassword } = await import('@/server/users');
const asBackend = (f: Fake) => f as unknown as UserAdminBackend;

function form(values: Record<string, string>): FormData {
  const f = new FormData();
  for (const [k, v] of Object.entries(values)) f.set(k, v);
  return f;
}
const valid = { district: DISTRICT, fullName: 'Asha Devi', email: 'Asha.Devi@Example.Invalid', officePhone: '08922 123456', roleId: ROLE, scopeGeoUnitId: 'district' };

const consoleSpies: ReturnType<typeof vi.spyOn>[] = [];
beforeEach(() => {
  be = fakeBackend();
  for (const m of ['log', 'info', 'warn', 'error', 'debug'] as const) consoleSpies.push(vi.spyOn(console, m));
});
afterEach(() => {
  for (const s of consoleSpies.splice(0)) s.mockRestore();
});
const logged = () => consoleSpies.flatMap((s) => s.mock.calls).map((c) => JSON.stringify(c)).join('\n');

describe('addUserAction', () => {
  it('records the request in the database first, then creates the account, and returns the temporary password once', async () => {
    const state = await addUserAction({}, form(valid));
    expect(be.calls).toEqual(['rpc:add_user_begin', `job:createAccount:${REQUEST}`]);
    expect(be.rpc).toHaveBeenCalledWith('add_user_begin', {
      p_district_code: DISTRICT, p_email: 'asha.devi@example.invalid', p_full_name: 'Asha Devi', p_role_id: ROLE, p_scope_geo_unit_id: null,
    });
    const sent = be.createAccount.mock.calls[0]![0];
    expect(sent).toMatchObject({ requestId: REQUEST, email: 'asha.devi@example.invalid', fullName: 'Asha Devi', officePhone: '08922 123456' });
    expect(state.created).toEqual({ userId: NEW_USER, email: 'asha.devi@example.invalid', fullName: 'Asha Devi', temporaryPassword: sent.temporaryPassword });
    expect(sent.temporaryPassword).toMatch(/^[A-Za-z0-9]{4}(-[A-Za-z0-9]{4}){3}$/);
  });
  it('never sends the temporary password to the database and never logs it', async () => {
    const state = await addUserAction({}, form(valid));
    const pw = state.created!.temporaryPassword;
    expect(JSON.stringify(be.rpc.mock.calls)).not.toContain(pw);
    expect(logged()).not.toContain(pw);
    expect(consoleSpies.every((s) => s.mock.calls.length === 0)).toBe(true);
  });
  it('a new password every time', async () => {
    const a = await addUserAction({}, form(valid));
    const b = await addUserAction({}, form(valid));
    expect(a.created!.temporaryPassword).not.toBe(b.created!.temporaryPassword);
  });
  it('validation errors stop before the database: field and i18n key', async () => {
    expect(await addUserAction({}, form({ ...valid, email: 'nope' }))).toEqual({ error: 'auth.errors.email_invalid', field: 'email' });
    expect(await addUserAction({}, form({ ...valid, fullName: ' ' }))).toEqual({ error: 'users.errors.name_required', field: 'fullName' });
    expect(await addUserAction({}, form({ ...valid, officePhone: 'call me' }))).toEqual({ error: 'users.errors.phone_invalid', field: 'officePhone' });
    expect(await addUserAction({}, form({ ...valid, roleId: 'project_director' }))).toEqual({ error: 'users.errors.invalid', field: 'roleId' });
    expect(be.rpc).not.toHaveBeenCalled();
    expect(be.createAccount).not.toHaveBeenCalled();
  });
  it('a refusal by the database (RLS) creates nothing', async () => {
    be.rpc.mockImplementationOnce(async () => { throw new RpcError('42501', 'new row violates row-level security policy'); });
    expect(await addUserAction({}, form(valid))).toEqual({ error: 'users.errors.forbidden' });
    expect(be.createAccount).not.toHaveBeenCalled();
  });
  it('compensation: a failed account creation withdraws the recorded request', async () => {
    be.createAccount.mockResolvedValueOnce({ ok: false, reason: 'account_exists' });
    expect(await addUserAction({}, form(valid))).toEqual({ error: 'users.errors.account_exists' });
    expect(be.createAccount).toHaveBeenCalledTimes(1);
    expect(be.calls).toEqual(['rpc:add_user_begin', 'rpc:revoke_invitation']);
    expect(be.rpc).toHaveBeenLastCalledWith('revoke_invitation', { p_invitation_id: REQUEST });
  });
  it('compensation also when the job throws (outage): nothing is reported as created', async () => {
    be.createAccount.mockRejectedValueOnce(new Error('network'));
    const state = await addUserAction({}, form(valid));
    expect(state).toEqual({ error: 'users.errors.unavailable' });
    expect(be.rpc).toHaveBeenLastCalledWith('revoke_invitation', { p_invitation_id: REQUEST });
  });
  it('every error key exists in English and Telugu', () => {
    const keys = ['forbidden', 'conflict', 'invalid', 'expired', 'not_found', 'unavailable', 'account_exists', 'not_authorised', 'weak_password', 'phone_invalid', 'name_required', 'self'];
    for (const k of keys) {
      expect(typeof (en.users.errors as Record<string, string>)[k], k).toBe('string');
      expect(typeof (te.users.errors as Record<string, string>)[k], k).toBe('string');
    }
  });
});

describe('reset password and status', () => {
  it('reset: the database flags the account first, then the job sets the temporary password', async () => {
    const state = await resetPasswordAction({}, form({ district: DISTRICT, userId: NEW_USER }));
    expect(be.calls).toEqual(['rpc:reset_user_password', `job:setTemporaryPassword:${NEW_USER}`]);
    expect(state.done).toBe('reset');
    expect(state.temporaryPassword).toBe(be.setTemporaryPassword.mock.calls[0]![1]);
    expect(logged()).not.toContain(state.temporaryPassword!);
  });
  it('reset refused by the database: no password is set', async () => {
    be.rpc.mockImplementationOnce(async () => { throw new RpcError('42501', 'reset password: not allowed for this user'); });
    expect(await resetPasswordAction({}, form({ district: DISTRICT, userId: NEW_USER }))).toEqual({ error: 'users.errors.forbidden' });
    expect(be.setTemporaryPassword).not.toHaveBeenCalled();
  });
  it('reset and deactivation of one\'s own account are refused before the database', async () => {
    expect(await resetPasswordAction({}, form({ district: DISTRICT, userId: ADMIN }))).toEqual({ error: 'users.errors.self' });
    expect(await setUserStatusAction({}, form({ district: DISTRICT, userId: ADMIN, status: 'suspended' }))).toEqual({ error: 'users.errors.self' });
    expect(be.rpc).not.toHaveBeenCalled();
  });
  it('deactivate / reactivate go through portal.set_user_status', async () => {
    expect(await setUserStatusAction({}, form({ district: DISTRICT, userId: NEW_USER, status: 'suspended' }))).toEqual({ done: 'deactivated' });
    expect(be.rpc).toHaveBeenCalledWith('set_user_status', { p_district_code: DISTRICT, p_user_id: NEW_USER, p_status: 'suspended' });
    be.rpc.mockResolvedValueOnce(false);
    expect(await setUserStatusAction({}, form({ district: DISTRICT, userId: NEW_USER, status: 'active' }))).toEqual({ done: 'unchanged' });
    expect(await setUserStatusAction({}, form({ district: DISTRICT, userId: NEW_USER, status: 'invited' }))).toEqual({ error: 'users.errors.invalid' });
  });
});

describe('orchestration helpers and the RPC catalogue', () => {
  it('uses the injected generator (so the strength rules live in one place: @serp/auth)', async () => {
    const out = await addUser(asBackend(be), {
      district: DISTRICT, fullName: 'X', email: 'x@example.invalid', officePhone: null, roleId: ROLE, scopeGeoUnitId: null,
    }, () => 'Fixed-Temp-1234');
    expect(out).toMatchObject({ ok: true, temporaryPassword: 'Fixed-Temp-1234' });
    const reset = await resetUserPassword(asBackend(be), DISTRICT, NEW_USER, () => 'Fixed-Temp-5678');
    expect(reset).toEqual({ ok: true, temporaryPassword: 'Fixed-Temp-5678' });
  });
  it('a job failure after the reset flag is reported (the flag stays: the user must change the password anyway)', async () => {
    be.setTemporaryPassword.mockResolvedValueOnce({ ok: false, reason: 'unavailable' });
    expect(await resetUserPassword(asBackend(be), DISTRICT, NEW_USER)).toEqual({ ok: false, error: 'unavailable' });
  });
  it('the completion and the end of the forced change are service-only; the rest runs as the administrator', () => {
    expect(portalRpc.add_user_complete.service).toBe(true);
    expect(portalRpc.password_changed.service).toBe(true);
    for (const n of ['add_user_begin', 'reset_user_password', 'set_user_status', 'district_user', 'district_user_controls'] as const) {
      expect(portalRpc[n].service, n).toBe(false);
    }
  });
});
