'use client';

import { useActionState, useState, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { BRANDING_ACCENTS, DOMAIN_STATUSES, MAINTENANCE_MODES, type DistrictStatus, type ModuleStatus } from '@serp/db/platform';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import {
  clearMaintenanceAction, onboardDistrictAction, resetFlagAction, saveDistrictProfileAction, saveDomainAction, setDistrictStatusAction,
  setFlagAction, setMaintenanceAction, setModuleAction, type PlatformFormState,
} from '@/app/actions/platform';

/**
 * Platform Control forms (client). Every form posts to a server action that validates again and calls one portal.* function;
 * the database decides. Destructive steps ask for a typed confirmation (the district code to suspend, the module key to
 * archive), checked on the server and in the database too.
 */
function Result({ state }: { state: PlatformFormState }) {
  const tr = useTranslations();
  if (state.error) return <Notice tone="error">{tr(state.error, state.errorValues ?? {})}</Notice>;
  if (state.done) return <Notice tone="ok">{tr(state.done)}</Notice>;
  return null;
}

function FieldError({ state, name, id }: { state: PlatformFormState; name: string; id: string }) {
  const tr = useTranslations();
  const key = state.fields?.[name];
  return key ? <p id={id} className="field-error">{tr(key)}</p> : null;
}

function Field({ id, label, state, name, hint, children }: {
  id: string; label: string; state: PlatformFormState; name: string; hint?: string; children: ReactNode;
}) {
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">{label}</label>
      {children}
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
      <FieldError state={state} name={name} id={`${id}-error`} />
    </div>
  );
}

const describedBy = (state: PlatformFormState, name: string, id: string, hint = false) =>
  [state.fields?.[name] ? `${id}-error` : null, hint ? `${id}-hint` : null].filter(Boolean).join(' ') || undefined;

// ---------------------------------------------------------------------------------------------
// District record
// ---------------------------------------------------------------------------------------------
export interface ProfileValues {
  nameEn: string; nameTe: string; defaultLocale: 'te' | 'en'; accent: string; tagline_en: string; tagline_te: string;
  address_en: string; address_te: string; phone: string; email: string; hours_en: string; hours_te: string;
}

export function DistrictProfileForm({ ctx, district, rowVersion, values }: { ctx: string; district: string; rowVersion: number; values: ProfileValues }) {
  const t = useTranslations('platform.district');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(saveDistrictProfileAction, {});
  const input = (name: keyof ProfileValues, max: number, opts: { type?: string; lang?: string; autoComplete?: string } = {}) => {
    const id = `pc-prof-${name}`;
    return (
      <Field id={id} label={t(`fields.${name}`)} state={state} name={name}>
        <input id={id} name={name} className="input" type={opts.type ?? 'text'} maxLength={max} defaultValue={values[name]} lang={opts.lang}
          autoComplete={opts.autoComplete ?? 'off'} aria-invalid={state.fields?.[name] ? true : undefined} aria-describedby={describedBy(state, name, id)} />
      </Field>
    );
  };
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-4 p-4" noValidate data-testid="pc-profile-form" aria-labelledby="pc-prof-title">
      <h2 id="pc-prof-title" className="font-semibold">{t('profileTitle')}</h2>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <fieldset className="pc-grid">
        <legend className="pc-legend">{t('namesLegend')}</legend>
        {input('nameEn', 120)}
        {input('nameTe', 200, { lang: 'te' })}
        <Field id="pc-prof-locale" label={t('fields.defaultLocale')} state={state} name="defaultLocale">
          <select id="pc-prof-locale" name="defaultLocale" className="input" defaultValue={values.defaultLocale}>
            <option value="te">{t('locale.te')}</option>
            <option value="en">{t('locale.en')}</option>
          </select>
        </Field>
      </fieldset>
      <fieldset className="pc-grid">
        <legend className="pc-legend">{t('brandingLegend')}</legend>
        <Field id="pc-prof-accent" label={t('fields.accent')} state={state} name="accent">
          <select id="pc-prof-accent" name="accent" className="input" defaultValue={values.accent}>
            <option value="">{t('accentDefault')}</option>
            {BRANDING_ACCENTS.map((a) => <option key={a} value={a}>{t(`accent.${a}`)}</option>)}
          </select>
        </Field>
        {input('tagline_en', 160)}
        {input('tagline_te', 320, { lang: 'te' })}
      </fieldset>
      <fieldset className="pc-grid">
        <legend className="pc-legend">{t('contactLegend')}</legend>
        {input('address_en', 300)}
        {input('address_te', 600, { lang: 'te' })}
        {input('phone', 20, { type: 'tel', autoComplete: 'tel' })}
        {input('email', 254, { type: 'email', autoComplete: 'email' })}
        {input('hours_en', 120)}
        {input('hours_te', 240, { lang: 'te' })}
      </fieldset>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('save')}</button>
      <Result state={state} />
    </form>
  );
}

export function DistrictStatusForm({ ctx, district, rowVersion, options }: {
  ctx: string; district: string; rowVersion: number; options: DistrictStatus[];
}) {
  const t = useTranslations('platform.status');
  const ts = useTranslations('platform.districtStatus');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(setDistrictStatusAction, {});
  const [status, setStatus] = useState<string>('');
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-3 p-4" noValidate data-testid="pc-status-form" aria-labelledby="pc-status-title">
      <h2 id="pc-status-title" className="font-semibold">{t('title')}</h2>
      <p className="text-xs text-muted">{t('help')}</p>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <div className="pc-grid">
        <Field id="pc-status-new" label={t('new')} state={state} name="status">
          <select id="pc-status-new" name="status" className="input" value={status} onChange={(e) => setStatus(e.target.value)}
            aria-invalid={state.fields?.status ? true : undefined} aria-describedby={describedBy(state, 'status', 'pc-status-new')}>
            <option value="">{t('choose')}</option>
            {options.map((o) => <option key={o} value={o}>{ts(o)}</option>)}
          </select>
        </Field>
        <Field id="pc-status-reason" label={t('reason')} state={state} name="reason">
          <input id="pc-status-reason" name="reason" className="input" maxLength={500} autoComplete="off"
            aria-invalid={state.fields?.reason ? true : undefined} aria-describedby={describedBy(state, 'reason', 'pc-status-reason')} />
        </Field>
      </div>
      {status === 'suspended' ? (
        <Field id="pc-status-confirm" label={t('confirm', { code: district })} state={state} name="confirm" hint={t('confirmHint')}>
          <input id="pc-status-confirm" name="confirm" className="input" maxLength={64} autoComplete="off" spellCheck={false}
            aria-invalid={state.fields?.confirm ? true : undefined} aria-describedby={describedBy(state, 'confirm', 'pc-status-confirm', true)} />
        </Field>
      ) : null}
      <button type="submit" className={status === 'suspended' ? 'btn btn-danger w-fit' : 'btn btn-primary w-fit'} disabled={pending} aria-busy={pending}>
        {t('submit')}
      </button>
      <Result state={state} />
    </form>
  );
}

export function DomainRowForm({ ctx, district, hostname, rowVersion, status, primary }: {
  ctx: string; district: string; hostname: string; rowVersion: number; status: string; primary: boolean;
}) {
  const t = useTranslations('platform.domains');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(saveDomainAction, {});
  const base = `pc-dom-${hostname.replace(/[^a-z0-9]/g, '-')}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="pc-row-form" noValidate data-testid="pc-domain-row" data-hostname={hostname}>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="hostname" value={hostname} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <code className="pc-host">{hostname}</code>
      <label htmlFor={`${base}-status`} className="sr-only">{t('statusFor', { hostname })}</label>
      <select id={`${base}-status`} name="status" className="input" defaultValue={status}>
        {DOMAIN_STATUSES.map((s) => <option key={s} value={s}>{t(`status.${s}`)}</option>)}
      </select>
      <label className="pc-check"><input type="checkbox" name="primary" defaultChecked={primary} /> {t('primary')}</label>
      <button type="submit" className="btn btn-ghost" disabled={pending} aria-busy={pending}>{t('save')}<span className="sr-only">: {hostname}</span></button>
      <div className="pc-row-result"><Result state={state} /></div>
    </form>
  );
}

export function DomainAddForm({ ctx, district }: { ctx: string; district: string }) {
  const t = useTranslations('platform.domains');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(saveDomainAction, {});
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-3" noValidate data-testid="pc-domain-add" aria-labelledby="pc-dom-add">
      <h3 id="pc-dom-add" className="text-sm font-semibold">{t('add')}</h3>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <div className="pc-grid">
        <Field id="pc-dom-host" label={t('hostname')} state={state} name="hostname" hint={t('hostnameHint')}>
          <input id="pc-dom-host" name="hostname" className="input" maxLength={253} autoComplete="off" spellCheck={false} inputMode="url"
            aria-invalid={state.fields?.hostname ? true : undefined} aria-describedby={describedBy(state, 'hostname', 'pc-dom-host', true)} />
        </Field>
        <Field id="pc-dom-status" label={t('statusLabel')} state={state} name="status">
          <select id="pc-dom-status" name="status" className="input" defaultValue="pending">
            {DOMAIN_STATUSES.map((s) => <option key={s} value={s}>{t(`status.${s}`)}</option>)}
          </select>
        </Field>
      </div>
      <label className="pc-check"><input type="checkbox" name="primary" /> {t('primary')}</label>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('addSubmit')}</button>
      <Result state={state} />
    </form>
  );
}

// ---------------------------------------------------------------------------------------------
// Onboarding
// ---------------------------------------------------------------------------------------------
export function OnboardForm({ ctx, districts, modules, defaults }: {
  ctx: string;
  districts: { code: string; label: string }[];
  modules: { key: string; label: string; dependsOn: string }[];
  defaults: string[];
}) {
  const t = useTranslations('platform.onboard');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(onboardDistrictAction, {});
  const [useDefaults, setUseDefaults] = useState(true);
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-4 p-4" noValidate data-testid="pc-onboard-form" aria-labelledby="pc-onb-title">
      <h2 id="pc-onb-title" className="font-semibold">{t('formTitle')}</h2>
      <input type="hidden" name="ctx" value={ctx} />
      <div className="pc-grid">
        <Field id="pc-onb-district" label={t('district')} state={state} name="district" hint={t('districtHint')}>
          <select id="pc-onb-district" name="district" className="input" defaultValue=""
            aria-invalid={state.fields?.district ? true : undefined} aria-describedby={describedBy(state, 'district', 'pc-onb-district', true)}>
            <option value="">{t('choose')}</option>
            {districts.map((d) => <option key={d.code} value={d.code}>{d.label}</option>)}
          </select>
        </Field>
        <Field id="pc-onb-te" label={t('nameTe')} state={state} name="nameTe">
          <input id="pc-onb-te" name="nameTe" className="input" maxLength={200} lang="te" autoComplete="off" />
        </Field>
        <Field id="pc-onb-locale" label={t('defaultLocale')} state={state} name="defaultLocale">
          <select id="pc-onb-locale" name="defaultLocale" className="input" defaultValue="te">
            <option value="te">{t('locale.te')}</option>
            <option value="en">{t('locale.en')}</option>
          </select>
        </Field>
      </div>
      <fieldset className="grid gap-2">
        <legend className="pc-legend">{t('modulesLegend')}</legend>
        <label className="pc-check">
          <input type="checkbox" name="useDefaults" checked={useDefaults} onChange={(e) => setUseDefaults(e.target.checked)} /> {t('useDefaults')}
        </label>
        <p className="text-xs text-muted">{t('modulesHelp')}</p>
        {useDefaults ? null : (
          <ul className="pc-checks">
            {modules.map((m) => (
              <li key={m.key}>
                <label className="pc-check">
                  <input type="checkbox" name="modules[]" value={m.key} defaultChecked={defaults.includes(m.key)} /> {m.label}
                  {m.dependsOn ? <span className="text-xs text-muted"> · {t('needs', { modules: m.dependsOn })}</span> : null}
                </label>
              </li>
            ))}
          </ul>
        )}
      </fieldset>
      <p className="text-xs text-muted">{t('nothingPublic')}</p>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('submit')}</button>
      <Result state={state} />
    </form>
  );
}

// ---------------------------------------------------------------------------------------------
// Modules
// ---------------------------------------------------------------------------------------------
export function ModuleForm({ ctx, district, module, label, rowVersion, moves }: {
  ctx: string; district: string; module: string; label: string; rowVersion: number | null; moves: ModuleStatus[];
}) {
  const t = useTranslations('platform.modules');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(setModuleAction, {});
  const [status, setStatus] = useState<string>(moves[0] ?? '');
  const base = `pc-mod-${module}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-2" noValidate data-testid="pc-module-form" data-module={module}>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="module" value={module} />
      <input type="hidden" name="rowVersion" value={rowVersion === null ? '' : String(rowVersion)} />
      <div className="pc-row-form">
        <label htmlFor={`${base}-status`} className="sr-only">{t('changeFor', { module: label })}</label>
        <select id={`${base}-status`} name="status" className="input" value={status} onChange={(e) => setStatus(e.target.value)}>
          {moves.map((m) => <option key={m} value={m}>{t(`move.${m}`)}</option>)}
        </select>
        <button type="submit" className={status === 'enabled' ? 'btn btn-primary' : 'btn btn-ghost'} disabled={pending} aria-busy={pending}>
          {t('apply')}<span className="sr-only">: {label}</span>
        </button>
      </div>
      {status === 'archived' ? (
        <Field id={`${base}-confirm`} label={t('confirm', { key: module })} state={state} name="confirm" hint={t('confirmHint')}>
          <input id={`${base}-confirm`} name="confirm" className="input" maxLength={60} autoComplete="off" spellCheck={false}
            aria-invalid={state.fields?.confirm ? true : undefined} aria-describedby={describedBy(state, 'confirm', `${base}-confirm`, true)} />
        </Field>
      ) : null}
      <Result state={state} />
    </form>
  );
}

// ---------------------------------------------------------------------------------------------
// Feature flags
// ---------------------------------------------------------------------------------------------
export function FlagForm({ ctx, district, flagKey, scope, enabled, rowVersion, label }: {
  ctx: string; district: string; flagKey: string; scope: 'platform' | 'district'; enabled: boolean; rowVersion: number | null; label: string;
}) {
  const t = useTranslations('platform.flags');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(setFlagAction, {});
  const base = `pc-flag-${scope}-${flagKey.replace(/[^a-z0-9]/g, '-')}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-2" noValidate data-testid="pc-flag-form" data-scope={scope} data-key={flagKey}>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={flagKey} />
      <input type="hidden" name="scope" value={scope} />
      <input type="hidden" name="rowVersion" value={rowVersion === null ? '' : String(rowVersion)} />
      <input type="hidden" name="enabled" value={enabled ? 'false' : 'true'} />
      <Field id={`${base}-reason`} label={t('reasonFor', { label })} state={state} name="reason">
        <input id={`${base}-reason`} name="reason" className="input" maxLength={500} autoComplete="off"
          aria-invalid={state.fields?.reason ? true : undefined} aria-describedby={describedBy(state, 'reason', `${base}-reason`)} />
      </Field>
      <button type="submit" className={enabled ? 'btn btn-ghost w-fit' : 'btn btn-primary w-fit'} disabled={pending} aria-busy={pending}>
        {enabled ? t('turnOff') : t('turnOn')}<span className="sr-only">: {label}</span>
      </button>
      <Result state={state} />
    </form>
  );
}

export function FlagResetForm({ ctx, district, flagKey, rowVersion, label }: {
  ctx: string; district: string; flagKey: string; rowVersion: number; label: string;
}) {
  const t = useTranslations('platform.flags');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(resetFlagAction, {});
  const base = `pc-flagr-${flagKey.replace(/[^a-z0-9]/g, '-')}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-2" noValidate data-testid="pc-flag-reset">
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="key" value={flagKey} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <Field id={`${base}-reason`} label={t('resetReasonFor', { label })} state={state} name="reason">
        <input id={`${base}-reason`} name="reason" className="input" maxLength={500} autoComplete="off" />
      </Field>
      <button type="submit" className="btn btn-ghost w-fit" disabled={pending} aria-busy={pending}>{t('reset')}<span className="sr-only">: {label}</span></button>
      <Result state={state} />
    </form>
  );
}

// ---------------------------------------------------------------------------------------------
// Maintenance
// ---------------------------------------------------------------------------------------------
export function MaintenanceForm({ ctx, district, scope, mode, messageEn, messageTe, title, testId }: {
  ctx: string; district: string; scope: 'platform' | 'district'; mode: string; messageEn: string; messageTe: string; title: string; testId: string;
}) {
  const t = useTranslations('platform.maintenance');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(setMaintenanceAction, {});
  const base = `pc-mnt-${scope}`;
  return (
    <form onSubmit={submitWithoutReset(action)} className="card grid gap-3 p-4" noValidate data-testid={testId} aria-labelledby={`${base}-title`}>
      <h2 id={`${base}-title`} className="font-semibold">{title}</h2>
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="scope" value={scope} />
      <fieldset className="grid gap-2">
        <legend className="text-sm font-medium">{t('mode')}</legend>
        {MAINTENANCE_MODES.map((m) => (
          <label key={m} className="pc-check">
            <input type="radio" name="mode" value={m} defaultChecked={mode === m} /> {t(`modes.${m}`)}
          </label>
        ))}
      </fieldset>
      <div className="pc-grid">
        <Field id={`${base}-en`} label={t('messageEn')} state={state} name="messageEn">
          <input id={`${base}-en`} name="messageEn" className="input" maxLength={300} defaultValue={messageEn} autoComplete="off" />
        </Field>
        <Field id={`${base}-te`} label={t('messageTe')} state={state} name="messageTe">
          <input id={`${base}-te`} name="messageTe" className="input" maxLength={600} defaultValue={messageTe} lang="te" autoComplete="off" />
        </Field>
      </div>
      <button type="submit" className="btn btn-primary w-fit" disabled={pending} aria-busy={pending}>{t('save')}</button>
      <Result state={state} />
    </form>
  );
}

export function MaintenanceClearForm({ ctx, district, label }: { ctx: string; district: string; label: string }) {
  const t = useTranslations('platform.maintenance');
  const [state, action, pending] = useActionState<PlatformFormState, FormData>(clearMaintenanceAction, {});
  return (
    <form onSubmit={submitWithoutReset(action)} className="grid gap-2" noValidate data-testid="pc-maintenance-clear">
      <input type="hidden" name="ctx" value={ctx} />
      <input type="hidden" name="district" value={district} />
      <button type="submit" className="btn btn-ghost w-fit" disabled={pending} aria-busy={pending}>{t('clear')}<span className="sr-only">: {label}</span></button>
      <Result state={state} />
    </form>
  );
}
