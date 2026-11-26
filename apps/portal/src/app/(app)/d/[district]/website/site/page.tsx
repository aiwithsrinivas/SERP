import type { Metadata } from 'next';
import { forbidden } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { SiteNameForm, SiteSettingForm } from '@/components/website/site-forms';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('site.title') };
}

/**
 * Site details: the district's Telugu name (core.district.update: District Admin, State Admin) and the helpline and
 * grievance link (core.settings: Super Admin until the settings registry delegates them, OPEN_DECISIONS #56).
 */
// helpKey: content.website
export default async function SitePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  const o = s.overview;
  if (!o.can.site_name && !o.can.site_settings) forbidden();
  const t = await getTranslations('website');
  const helpline = typeof o.site.helpline === 'string' ? o.site.helpline : null;
  const grievance = typeof o.site.grievance_url === 'string' ? o.site.grievance_url : null;
  return (
    <div className="grid max-w-3xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('site.title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('site.intro')}</p>
      </div>
      <section className="card grid gap-4 p-4" aria-labelledby="site-name">
        <h2 id="site-name" className="font-semibold">{t('site.nameTe')}</h2>
        <p className="text-sm"><span className="text-muted">{t('site.nameEn')}: </span>{o.district.name_en}</p>
        {o.can.site_name ? <SiteNameForm district={district} nameTe={o.district.name_te} />
          : <p className="text-sm">{o.district.name_te ?? '—'} <span className="block text-xs text-muted">{t('site.nameReadOnly')}</span></p>}
      </section>
      <section className="card grid gap-4 p-4" aria-labelledby="site-contact">
        <h2 id="site-contact" className="font-semibold">{t('site.helpline')} · {t('site.grievance')}</h2>
        {o.can.site_settings ? (
          <>
            <SiteSettingForm district={district} settingKey="public_site.helpline" type="tel" label={t('site.helpline')} hint={t('site.useDefault')}
              value={o.site.helpline_overridden ? helpline : null} />
            <SiteSettingForm district={district} settingKey="public_site.grievance_url" type="url" label={t('site.grievance')}
              hint={`${t('site.grievanceHint')} ${t('site.useDefault')}`} value={o.site.grievance_url_overridden ? grievance : null} />
          </>
        ) : (
          <>
            <dl className="grid gap-2 text-sm">
              <div><dt className="text-muted">{t('site.helpline')}</dt><dd>{helpline ?? t('overview.notSet')}</dd></div>
              <div><dt className="text-muted">{t('site.grievance')}</dt><dd className="break-all">{grievance ?? t('overview.notSet')}</dd></div>
            </dl>
            <p className="text-sm text-muted">{t('site.settingsReadOnly')}</p>
          </>
        )}
      </section>
    </div>
  );
}
