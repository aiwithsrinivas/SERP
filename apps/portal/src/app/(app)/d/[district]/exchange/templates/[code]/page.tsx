import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { templateName } from '@/lib/exchange-view';
import { listTemplates, requireExchange } from '@/server/exchange';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('exchange'))('templates.title') };
}

/** One template: its column dictionary (required columns, what to enter, names it recognises) and the downloads. */
// helpKey: exchange.centre
export default async function TemplatePage({ params }: { params: Promise<{ district: string; code: string }> }) {
  const { district, code } = await params;
  const s = await requireExchange(district);
  const [t, locale, templates] = await Promise.all([getTranslations('exchange'), getLocale(), listTemplates(s.be, district)]);
  const x = templates.find((y) => y.code === code);
  if (!x) notFound();
  const root = `/d/${district}/exchange/templates`;
  const withExample = x.columns.some((c) => (c.example ?? '') !== '');
  return (
    <div className="grid gap-5">
      <nav aria-label="breadcrumb" className="text-sm"><Link href={root} className="link">{t('template.back')}</Link></nav>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{templateName(x, locale)}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{(locale === 'te' && x.description_te) || x.description_en}</p>
        </div>
        {x.usable ? (
          <div className="flex flex-wrap gap-2">
            <a href={`${root}/${x.code}/file?format=xlsx`} className="btn btn-primary" download>{t('templates.download')}</a>
            <a href={`${root}/${x.code}/file?format=csv`} className="btn btn-ghost" download>{t('templates.downloadCsv')}</a>
            {s.overview.can.run ? <Link href={`/d/${district}/exchange/new?template=${x.code}`} className="btn btn-ghost">{t('tabs.new')}</Link> : null}
          </div>
        ) : null}
      </div>
      <div className="card table-wrap" tabIndex={0} role="region" aria-label={t('template.caption')}>
        <table className="data-table" data-testid="column-table">
          <caption className="sr-only">{t('template.caption')}</caption>
          <thead>
            <tr>
              <th scope="col">{t('template.column')}</th>
              <th scope="col">{t('template.requiredCol')}</th>
              <th scope="col">{t('template.type')}</th>
              <th scope="col">{t('template.help')}</th>
              <th scope="col">{t('template.aliases')}</th>
              {withExample ? <th scope="col">{t('importKit.template.example')}</th> : null}
            </tr>
          </thead>
          <tbody>
            {x.columns.map((c) => (
              <tr key={c.key}>
                <td className="font-medium">{(locale === 'te' && c.label_te) || c.label_en}</td>
                <td>{c.required ? <span className="pill" data-tone="warn">{t('template.yes')}</span> : t('template.no')}</td>
                <td>{c.type === 'choice' ? t('template.types.choice', { choices: c.choices.join(', ') }) : t(`template.types.${c.type}`)}</td>
                <td className="text-sm">{(locale === 'te' && c.help_te) || c.help_en || '—'}</td>
                <td className="text-xs text-muted">{c.aliases.join(', ') || '—'}</td>
                {withExample ? <td className="text-xs">{c.example || '—'}</td> : null}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="text-xs text-muted">{t('template.note')}</p>
    </div>
  );
}
