import type { Metadata } from 'next';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { PublishFigureForm, WithdrawFigureForm } from '@/components/website/figure-forms';
import { formatDay } from '@/lib/names';
import { indicatorKey, todayIST } from '@/lib/website-forms';
import { pickText, WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { requireWebsite, websiteFigures, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('figures.title') };
}

/**
 * Published figures: immutable dated snapshots with their source (analytics.figure.read to see, .publish to publish or
 * withdraw with a reason). Values are never pre-filled or estimated.
 */
// helpKey: content.website
export default async function FiguresPage({ params, searchParams }: {
  params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }>;
}) {
  const { district } = await params;
  const s = await requireWebsite(district);
  if (!s.permissions.has(WEBSITE_PERMISSIONS.figureRead) && !s.permissions.has(WEBSITE_PERMISSIONS.figurePublish)) forbidden();
  const { done } = await searchParams;
  return <Suspense fallback={<LoadingBlock />}><Figures s={s} district={district} done={done} /></Suspense>;
}

async function Figures({ s, district, done }: { s: WebsiteSession; district: string; done?: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('website'), getLocale(), websiteFigures(s.be, district)]);
  const canPublish = s.permissions.has(WEBSITE_PERMISSIONS.figurePublish);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN', { maximumFractionDigits: 2 });
  const label = (code: string) => {
    const key = `figures.indicators.${indicatorKey(code)}`;
    return t.has(key) ? t(key) : code;
  };
  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('figures.title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('figures.intro')}</p>
      </div>
      {done === 'published' || done === 'withdrawn' ? <Notice tone="ok">{t(`figures.done.${done}`)}</Notice> : null}
      <section className="card" aria-labelledby="fig-list">
        <h2 id="fig-list" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('figures.title')}</h2>
        {rows.length === 0 ? <div className="p-4"><EmptyState title={t('figures.empty')} /></div> : (
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="fig-list">
            <table className="data-table" data-testid="figure-table">
              <thead>
                <tr>
                  <th scope="col">{t('figures.indicator')}</th><th scope="col">{t('figures.value')}</th><th scope="col">{t('figures.asOf')}</th>
                  <th scope="col">{t('figures.source')}</th><th scope="col">{t('statusLabel')}</th>
                  {canPublish ? <th scope="col"><span className="sr-only">{t('figures.withdraw')}</span></th> : null}
                </tr>
              </thead>
              <tbody>
                {rows.map((f) => (
                  <tr key={f.id}>
                    <td className="font-medium">{label(f.indicator_code)}{f.period_label ? <span className="block text-xs text-muted">{f.period_label}</span> : null}</td>
                    <td className="tabular">{f.unit === 'inr' ? `₹${fmt.format(f.value)}` : fmt.format(f.value)}{f.unit === 'percent' ? '%' : ''}</td>
                    <td className="tabular whitespace-nowrap">{formatDay(locale, f.as_of)}</td>
                    <td className="text-sm">{pickText(locale, f.source_note_en, f.source_note_te)}</td>
                    <td className="text-sm">
                      <span className="pill" data-tone={f.status === 'published' ? 'ok' : 'bad'}>{t(`figures.${f.status}`)}</span>
                      <span className="mt-1 block text-xs text-muted">
                        {f.status === 'published'
                          ? `${f.published_by_name ?? ''} ${formatDay(locale, f.published_at)}`.trim()
                          : `${f.withdrawn_by_name ?? ''} ${formatDay(locale, f.withdrawn_at)}`.trim()}
                      </span>
                      {f.withdrawn_reason ? <span className="block text-xs">{t('figures.reason')}: {f.withdrawn_reason}</span> : null}
                    </td>
                    {canPublish ? (
                      <td>{f.status === 'published' ? <WithdrawFigureForm district={district} id={f.id} indicator={label(f.indicator_code)} /> : null}</td>
                    ) : null}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
      <section className="card grid gap-4 p-4" aria-labelledby="fig-publish">
        <h2 id="fig-publish" className="font-semibold">{t('figures.publishTitle')}</h2>
        {canPublish ? <PublishFigureForm district={district} today={todayIST()} /> : <p className="text-sm text-muted">{t('figures.readOnly')}</p>}
      </section>
    </div>
  );
}
