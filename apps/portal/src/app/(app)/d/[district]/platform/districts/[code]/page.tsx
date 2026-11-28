import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { districtCodeSchema } from '@serp/auth';
import { BRANDING_KEYS, CONTACT_KEYS, type PlatformDistrict } from '@serp/db/platform';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { DistrictProfileForm, DistrictStatusForm, DomainAddForm, DomainRowForm, type ProfileValues } from '@/components/platform/platform-forms';
import { formatDay, localName } from '@/lib/names';
import { districtStatusTone, maintenanceTone, nextStatuses, publiclyVisible } from '@/lib/platform-view';
import { platformDistrict, requirePlatformTab } from '@/server/platform';
import { requireDistrict, type DistrictSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('platform'))('district.title') };
}

/**
 * A district record (Platform Control): names, LGD code (read-only), status with reason (typed confirmation to suspend),
 * branding and contact as form fields with a read-only JSON view, and the domains (configuration only: no DNS or hosting
 * change is made from here). Super Admin only.
 */
// helpKey: core.platform
export default async function DistrictRecordPage({ params, searchParams }: {
  params: Promise<{ district: string; code: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ district, code }, sp] = await Promise.all([params, searchParams]);
  const s = await requireDistrict(district);
  requirePlatformTab(s.permissions, 'districts');
  if (!districtCodeSchema.safeParse(code).success) notFound();
  const t = await getTranslations('platform');
  return (
    <div className="grid max-w-5xl gap-5">
      <p className="text-sm"><Link href={`/d/${district}/platform/districts`} className="link">{t('districts.back')}</Link></p>
      {sp.onboarded === '1' ? <Notice tone="ok">{t('onboard.done')}</Notice> : null}
      <Suspense fallback={<LoadingBlock />}>
        <Record s={s} ctx={district} code={code} />
      </Suspense>
    </div>
  );
}

const str = (o: Record<string, unknown>, k: string): string => (typeof o[k] === 'string' ? (o[k] as string) : '');

async function Record({ s, ctx, code }: { s: DistrictSession; ctx: string; code: string }) {
  const [t, locale] = await Promise.all([getTranslations('platform'), getLocale()]);
  let d: PlatformDistrict | null;
  try {
    d = await platformDistrict(s.be, code);
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (!d) notFound();
  const name = localName(locale, d.name_en, d.name_te);
  const values: ProfileValues = {
    nameEn: d.name_en, nameTe: d.name_te ?? '', defaultLocale: d.default_locale,
    accent: str(d.branding, 'accent'), tagline_en: str(d.branding, 'tagline_en'), tagline_te: str(d.branding, 'tagline_te'),
    address_en: str(d.contact, 'address_en'), address_te: str(d.contact, 'address_te'), phone: str(d.contact, 'phone'),
    email: str(d.contact, 'email'), hours_en: str(d.contact, 'hours_en'), hours_te: str(d.contact, 'hours_te'),
  };
  const known = new Set<string>([...BRANDING_KEYS, ...CONTACT_KEYS]);
  const extra = [...Object.keys(d.branding), ...Object.keys(d.contact)].filter((k) => !known.has(k));
  return (
    <>
      <div className="grid gap-2" data-testid="pc-district-record" data-code={d.code} data-status={d.status}>
        <h1 className="text-2xl font-semibold">{name}</h1>
        <div className="flex flex-wrap items-center gap-2 text-sm">
          <span className="pill" data-tone={districtStatusTone(d.status)} data-testid="pc-district-status">{t(`districtStatus.${d.status}`)}</span>
          {d.onboarded_at ? <span className="pill" data-tone="info" data-testid="pc-district-onboarded">{t('districts.onboarded')}</span> : null}
          {d.maintenance !== 'off' ? <span className="pill" data-tone={maintenanceTone(d.maintenance)}>{t(`maintenance.modes.${d.maintenance}`)}</span> : null}
          <span className="pill">{publiclyVisible(d.status) ? t('districts.publicYes') : t('districts.publicNo')}</span>
        </div>
        <dl className="pc-facts">
          <div><dt>{t('districts.lgd')}</dt><dd><code>{d.lgd_code}</code> <span className="text-xs text-muted">({t('district.lgdLocked')})</span></dd></div>
          <div><dt>{t('districts.code')}</dt><dd><code>{d.code}</code></dd></div>
          <div><dt>{t('district.modules')}</dt><dd>
            <Link href={`/d/${ctx}/platform/modules?d=${d.code}`} className="link">{t('district.modulesCount', { on: d.modules.enabled, off: d.modules.off })}</Link>
          </dd></div>
          {d.status_reason ? (
            <div><dt>{t('district.lastStatus')}</dt><dd>{d.status_reason}{d.status_changed_at ? ` · ${formatDay(locale, d.status_changed_at)}` : ''}{d.status_changed_by ? ` · ${d.status_changed_by}` : ''}</dd></div>
          ) : null}
          {d.onboarded_at ? (
            <div><dt>{t('districts.onboarded')}</dt><dd>{formatDay(locale, d.onboarded_at)}{d.onboarded_by ? ` · ${d.onboarded_by}` : ''}</dd></div>
          ) : null}
        </dl>
      </div>

      <DistrictStatusForm ctx={ctx} district={d.code} rowVersion={d.row_version} options={nextStatuses(d.status)} />
      <DistrictProfileForm ctx={ctx} district={d.code} rowVersion={d.row_version} values={values} />

      <section className="card grid gap-3 p-4" aria-labelledby="pc-dom-title" data-testid="pc-domains">
        <h2 id="pc-dom-title" className="font-semibold">{t('domains.title')}</h2>
        <Notice tone="info">{t('domains.configOnly')}</Notice>
        {d.domains.length === 0 ? <p className="text-sm text-muted">{t('domains.empty')}</p> : (
          <ul className="grid gap-2">
            {d.domains.map((x) => (
              <li key={x.hostname}>
                <DomainRowForm ctx={ctx} district={d.code} hostname={x.hostname} rowVersion={x.row_version} status={x.status} primary={x.is_primary} />
              </li>
            ))}
          </ul>
        )}
        <DomainAddForm ctx={ctx} district={d.code} />
      </section>

      <details className="card p-4" data-testid="pc-json">
        <summary className="cursor-pointer font-semibold">{t('district.jsonTitle')}</summary>
        <p className="mt-2 text-xs text-muted">{t('district.jsonHelp')}</p>
        {extra.length > 0 ? <p className="mt-1 text-xs text-muted">{t('district.extraKeys', { keys: extra.join(', ') })}</p> : null}
        <pre className="pc-json" tabIndex={0} aria-label={t('district.jsonTitle')}>{JSON.stringify({ branding: d.branding, contact: d.contact }, null, 2)}</pre>
      </details>
    </>
  );
}
