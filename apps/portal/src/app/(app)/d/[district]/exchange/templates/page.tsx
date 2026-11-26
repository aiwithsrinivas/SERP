import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { templateName } from '@/lib/exchange-view';
import { listTemplates, requireExchange } from '@/server/exchange';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('exchange'))('templates.title') };
}

/** Import templates (configuration, exchange.templates) with their column dictionaries and downloads. */
// helpKey: exchange.centre
export default async function TemplatesPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireExchange(district);
  const [t, locale, templates] = await Promise.all([getTranslations('exchange'), getLocale(), listTemplates(s.be, district)]);
  const root = `/d/${district}/exchange/templates`;
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('templates.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('templates.intro')}</p>
      </div>
      {templates.length === 0 ? <EmptyState title={t('templates.none')} /> : (
        <ul className="grid gap-3 md:grid-cols-2" data-testid="template-list">
          {templates.map((x) => (
            <li key={x.code} className="card grid content-start gap-2 p-4">
              <h2 className="font-semibold"><Link href={`${root}/${x.code}`} className="link">{templateName(x, locale)}</Link></h2>
              <p className="text-sm text-muted">{(locale === 'te' && x.description_te) || x.description_en}</p>
              <p className="text-xs text-muted">
                {t('templates.columns', { count: x.columns.length })} · {t('templates.required', { count: x.columns.filter((c) => c.required).length })}
              </p>
              {x.usable ? (
                <p className="flex flex-wrap gap-3 text-sm">
                  <a href={`${root}/${x.code}/file?format=xlsx`} className="link" download>{t('templates.download')}</a>
                  <a href={`${root}/${x.code}/file?format=csv`} className="link" download>{t('templates.downloadCsv')}</a>
                </p>
              ) : <p className="text-xs text-muted">{t('templates.notUsable')}</p>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
