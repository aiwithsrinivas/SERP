import { z } from 'zod';

/**
 * Input validation for every auth server action and route handler (CLAUDE.md coding standards). The password
 * policy mirrors supabase/config.toml ([auth] minimum_password_length = 8, password_requirements =
 * "lower_upper_letters_digits") so both paths reject the same passwords (SECURITY_DESIGN §3).
 */
export const PASSWORD_MIN_LENGTH = 8;
export const PASSWORD_MAX_LENGTH = 128;

export const emailSchema = z.string().trim().toLowerCase().max(254, 'email_invalid').pipe(z.email('email_invalid'));

/** New passwords (invite acceptance, reset): policy-checked. Each failing rule has its own message key. */
export const passwordSchema = z
  .string()
  .min(PASSWORD_MIN_LENGTH, 'password_too_short')
  .max(PASSWORD_MAX_LENGTH, 'password_too_long')
  .refine((v) => /[a-z]/.test(v) && /[A-Z]/.test(v) && /[0-9]/.test(v), 'password_needs_mix');

/** Sign-in never reveals the policy: any non-empty password up to the maximum is checked by the provider. */
export const signInSchema = z.object({
  email: emailSchema,
  password: z.string().min(1, 'password_required').max(PASSWORD_MAX_LENGTH),
  next: z.string().optional(),
});

export const totpCodeSchema = z.string().trim().regex(/^\d{6}$/, 'code_format');

export const mfaVerifySchema = z.object({
  code: totpCodeSchema,
  factorId: z.string().min(1).max(100).optional(),
});

export const resetRequestSchema = z.object({ email: emailSchema });

export const newPasswordSchema = z
  .object({ password: passwordSchema, confirm: z.string() })
  .refine((v) => v.password === v.confirm, { message: 'password_mismatch', path: ['confirm'] });

export const resetCompleteSchema = z
  .object({
    token: z.string().regex(/^[A-Za-z0-9_-]{20,200}$/).optional(),
    code: z.string().regex(/^[A-Za-z0-9_-]{6,200}$/).optional(),
    password: passwordSchema,
    confirm: z.string(),
  })
  .refine((v) => v.password === v.confirm, { message: 'password_mismatch', path: ['confirm'] })
  .refine((v) => Boolean(v.token) !== Boolean(v.code), { message: 'reset_link_invalid', path: ['token'] });

export const districtCodeSchema = z.string().regex(/^[a-z0-9]+(-[a-z0-9]+)*$/).max(64);
export const localeSchema = z.enum(['te', 'en']);
export const sidebarStateSchema = z.enum(['expanded', 'rail']);
export const uuidSchema = z.uuid();

export const inviteFormSchema = z.object({
  district: districtCodeSchema,
  email: emailSchema,
  fullName: z.string().trim().max(200).optional().transform((v) => (v ? v : null)),
  roleId: uuidSchema,
  scopeGeoUnitId: z
    .union([uuidSchema, z.literal(''), z.literal('district')])
    .optional()
    .transform((v) => (v && v !== 'district' ? v : null)),
});
export type InviteForm = z.infer<typeof inviteFormSchema>;

/** Office phone (optional): digits, spaces, brackets and hyphens with an optional leading +; same rule as iam.profiles.office_phone. */
export const officePhoneSchema = z
  .string()
  .trim()
  .max(20, 'phone_invalid')
  .optional()
  .transform((v) => (v ? v : null))
  .refine((v) => v === null || /^\+?[0-9][0-9 ()-]{5,19}$/.test(v), 'phone_invalid');

/** Admin Add user (ROLE_PERMISSION_MATRIX §1.3): the official email is the sign-in id; the name is required. */
export const addUserFormSchema = z.object({
  district: districtCodeSchema,
  fullName: z.string().trim().min(1, 'name_required').max(200, 'name_required'),
  email: emailSchema,
  officePhone: officePhoneSchema,
  roleId: uuidSchema,
  scopeGeoUnitId: z
    .union([uuidSchema, z.literal(''), z.literal('district')])
    .optional()
    .transform((v) => (v && v !== 'district' ? v : null)),
});
export type AddUserForm = z.infer<typeof addUserFormSchema>;

/** Reset password / deactivate / reactivate target. */
export const userTargetSchema = z.object({ district: districtCodeSchema, userId: uuidSchema });
export const userStatusFormSchema = userTargetSchema.extend({ status: z.enum(['active', 'suspended']) });

/**
 * Where to go after sign-in: only same-origin absolute paths (no protocol-relative `//host`, no backslashes),
 * so a crafted `next` cannot redirect off-site (OWASP ASVS 5.1.5).
 */
export function safeNextPath(value: unknown): string | null {
  if (typeof value !== 'string' || value.length === 0 || value.length > 512) return null;
  if (!value.startsWith('/') || value.startsWith('//') || value.includes('\\')) return null;
  if (/[\u0000-\u001f]/.test(value)) return null;
  if (/^\/(login|mfa|reset|invite|session|password)(\/|$|\?)/.test(value)) return null;
  return value;
}

/** First message key of a failed Zod parse, for inline field errors (te/en catalogue keys). */
export function firstIssueKey(error: z.ZodError): string {
  return error.issues[0]?.message ?? 'invalid';
}
