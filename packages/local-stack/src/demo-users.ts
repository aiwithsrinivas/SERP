import { randomBytes, randomUUID } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { hashPassword, newTotpSecret, totpFor } from './crypto';

/**
 * LOCAL ONLY demo users (never in supabase/seed). Pilot districts come from the seeded configuration
 * (core.districts.status = 'pilot', ordered by LGD code) and the APM's mandal is the first mandal of the first
 * pilot by LGD order: no district, mandal or role literal is needed beyond the role-template keys used to grant
 * the assignments (data, like the seed). Names are obviously fake; emails use the reserved .invalid TLD.
 * Passwords are random per database build and written, with the TOTP secrets, to the git-ignored
 * `<dataDir>/demo-credentials.json`.
 */

export interface DemoUser {
  key: string;
  email: string;
  name: string;
  password: string;
  roleKey: string;
  roleName: string;
  districtCode: string | null;
  scopeName: string | null;
  validFrom: string;
  validTo: string | null;
  totpSecret: string | null;
  otpauthUri: string | null;
  note: string;
}

interface Plan {
  key: string;
  name: string;
  roleKey: string;
  district: 'none' | 'pilot1' | 'pilot2';
  scope?: 'first_mandal';
  enrolTotp: boolean;
  ended?: boolean;
  note: string;
}

const PLANS: Plan[] = [
  { key: 'super', name: 'Demo Super Admin', roleKey: 'platform_super_admin', district: 'none', enrolTotp: true, note: 'All districts. Two-step verification turned on (pre-enrolled), so a code is asked at sign-in.' },
  { key: 'pd1', name: 'Demo PD One', roleKey: 'project_director', district: 'pilot1', enrolTotp: true, note: 'PD of the first pilot. Two-step verification turned on (pre-enrolled).' },
  { key: 'pd2', name: 'Demo PD Two', roleKey: 'project_director', district: 'pilot2', enrolTotp: false, note: 'PD of the second pilot. Two-step verification off: signs in with a password and can turn it on in My account.' },
  { key: 'da1', name: 'Demo District Admin', roleKey: 'district_admin', district: 'pilot1', enrolTotp: true, note: 'District Admin of the first pilot: can invite. Two-step verification turned on (pre-enrolled).' },
  { key: 'dpm1', name: 'Demo DPM', roleKey: 'dpm', district: 'pilot1', enrolTotp: false, note: 'DPM of the first pilot. Two-step verification off.' },
  { key: 'apm1', name: 'Demo APM', roleKey: 'apm', district: 'pilot1', scope: 'first_mandal', enrolTotp: false, note: 'APM scoped to one mandal of the first pilot.' },
  { key: 'crp1', name: 'Demo CRP', roleKey: 'crp', district: 'pilot1', scope: 'first_mandal', enrolTotp: false, note: 'Community Resource Person in the same mandal as the demo APM (first pilot): records visits and sends field reports (field slice).' },
  { key: 'ifc1', name: 'Demo IFC Anchor', roleKey: 'ifc_anchor', district: 'pilot1', scope: 'first_mandal', enrolTotp: false, note: 'IFC Anchor Person in the same mandal as the demo APM (first pilot): IFC consolidated reports (field slice).' },
  { key: 'ended1', name: 'Demo Ended Assignment', roleKey: 'dpm', district: 'pilot1', ended: true, enrolTotp: false, note: 'Assignment ended yesterday: signs in, then sees "no access".' },
];

function demoPassword(): string {
  // Satisfies the policy (8+ chars, lower, upper, digit) and is unique per database build.
  return `Demo-${randomBytes(9).toString('base64url')}-7aZ`;
}

const isoDay = (offsetDays: number) => new Date(Date.now() + offsetDays * 86_400_000).toISOString().slice(0, 10);

export async function seedDemoUsers(db: PGlite, dataDir: string): Promise<DemoUser[]> {
  const pilots = (await db.query<{ id: string; code: string }>(
    `select id, code from core.districts where status = 'pilot' and deleted_at is null order by lgd_code`)).rows;
  if (pilots.length < 2) throw new Error('local stand-in: the seeds configure fewer than two pilot districts');
  const [p1, p2] = pilots as [{ id: string; code: string }, { id: string; code: string }];
  const mandal = (await db.query<{ id: string; name_en: string }>(
    `select g.id, g.name_en from geo.geo_units g
      where g.district_id = $1 and g.level = 'mandal' and g.valid_to is null order by g.lgd_code, g.code limit 1`, [p1.id])).rows[0];
  if (!mandal) throw new Error('local stand-in: the first pilot has no mandal');

  const users: DemoUser[] = [];
  for (const plan of PLANS) {
    const role = (await db.query<{ id: string; name_en: string }>(
      'select id, name_en from iam.roles where key = $1 and district_id is null', [plan.roleKey])).rows[0];
    if (!role) throw new Error(`local stand-in: role template ${plan.roleKey} is not seeded`);
    const district = plan.district === 'pilot1' ? p1 : plan.district === 'pilot2' ? p2 : null;
    const id = randomUUID();
    const email = `${plan.key}@example.invalid`;
    const password = demoPassword();
    const validFrom = plan.ended ? isoDay(-60) : isoDay(0);
    const validTo = plan.ended ? isoDay(0) : null; // exclusive: ended at the start of today
    const totpSecret = plan.enrolTotp ? newTotpSecret() : null;

    await db.transaction(async (tx) => {
      await tx.query(
        `insert into auth.users (id, email, aud, role, email_confirmed_at, raw_user_meta_data)
         values ($1, $2, 'authenticated', 'authenticated', now(), jsonb_build_object('full_name', $3::text))`, [id, email, plan.name]);
      await tx.query('insert into local_auth.credentials (user_id, password_hash) values ($1, $2)', [id, await hashPassword(password)]);
      await tx.query(`update iam.profiles set status = 'active', full_name = $2 where id = $1`, [id, plan.name]);
      await tx.query(
        `insert into iam.user_assignments (user_id, role_id, district_id, scope_geo_unit_id, valid_from, valid_to)
         values ($1, $2, $3, $4, $5::date, $6::date)`,
        [id, role.id, district?.id ?? null, plan.scope === 'first_mandal' ? mandal.id : null, validFrom, validTo]);
      if (totpSecret) {
        await tx.query(`insert into local_auth.factors (user_id, secret, status, verified_at) values ($1, $2, 'verified', now())`, [id, totpSecret]);
      }
    });

    users.push({
      key: plan.key, email, name: plan.name, password, roleKey: plan.roleKey, roleName: role.name_en,
      districtCode: district?.code ?? null, scopeName: plan.scope === 'first_mandal' ? mandal.name_en : null,
      validFrom, validTo, totpSecret, otpauthUri: totpSecret ? totpFor(totpSecret, email).toString() : null, note: plan.note,
    });
  }

  writeFileSync(join(dataDir, 'demo-credentials.json'), JSON.stringify({
    $comment: 'LOCAL DEVELOPMENT ONLY (git-ignored). Random passwords per local database build. Add totpSecret to an authenticator app, or run `pnpm local:totp <key>`.',
    users,
  }, null, 2));
  return users;
}
