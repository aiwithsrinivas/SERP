import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { VerifyFigureForm } from '@/components/dashboard/figure-forms';
import '@/components/dashboard/dashboard.css';
import { breakdownOf, indicatorName, trustTone, valueText } from '@/lib/dashboard-view';
import { errorParam } from '@/lib/figure-forms';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { pickText } from '@/lib/website-view';
import { aggregateRows, indicators, programmes, requireFigures, type FiguresSession } from '@/server/dashboard';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('programmes'))('figures.title') };
}

/**
 * One figure: the drill-through target of every dashboard tile and board row. Shows the value, unit, dates, source,
 * quality flag, trust level, who recorded and verified it, the indicator's definition (and where SERP sources disagree),
 * and the other figures of the same key. Reference rows are read-only; a reported row can be verified by a holder of
 * proj.aggregate.verify who did not record it (the database enforces both).
 */
// helpKey: programmes.figures
export default async function FigurePage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  const s = await requireFigures(district, permissionOf('programmes.figures'));
  if (!uuidSchema.safeParse(id).success) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Figure s={s} district={district} id={id} search={await searchParams} />
    </Suspense>
  );
}

async function Figure({ s, district, id, search }: { s: FiguresSession; district: string; id: string; search: { done?: string; error?: string } }) {
  const [t, locale, rows, registry, progs] = await Promise.all([
    getTranslations(), getLocale(), aggregateRows(s.be, district, 'all', id), indicators(s.be), programmes(s.be),
  ]);
  const base = `/d/${district}/figures`;
  const r = rows[0];
  if (!r) {
    return (
      <div className="grid gap-4" data-help-key="programmes.figures">
        <p><Link href={base} className="link text-sm">{t('programmes.figures.detail.back')}</Link></p>
        <EmptyState title={t('programmes.figures.detail.notFound')} />
      </div>
    );
  }
  const ind = registry.find((i) => i.code === r.indicator_code);
  const progMap = new Map(progs.map((p) => [p.code, p]));
  const breakdown = breakdownOf(locale, (k) => t(k), (k) => t.has(k), r, progMap);
  const title = [indicatorName(locale, ind, r.indicator_code), breakdown].filter(Boolean).join(' · ');
  const crore = t('programmes.units.crore');
  const districtName = localName(locale, s.home.district.name_en, s.home.district.name_te);
  const sourceLabel = (x: string) => (t.has(`dashboard.sources.${x}`) ? t(`dashboard.sources.${x}`) : x);
  const all = await aggregateRows(s.be, district, 'all');
  const others = all.filter((o) => o.id !== r.id && o.scope === r.scope && o.indicator_code === r.indicator_code
    && o.programme_code === r.programme_code && o.sector_code === r.sector_code);
  const err = errorParam(search.error);
  const canVerify = s.home.can.figures_verify && r.scope === 'district';
  const programme = r.programme_code ? progMap.get(r.programme_code) : undefined;
  return (
    <div className="grid gap-5" data-help-key="programmes.figures">
      <p><Link href={base} className="link text-sm">{t('programmes.figures.detail.back')}</Link></p>
      <header className="grid gap-2">
        <h1 className="text-2xl font-semibold">{title}</h1>
        <p className="flex flex-wrap items-center gap-2">
          <span className="trust" data-tone={trustTone(r.trust_level)} data-testid="figure-trust">{t(`dashboard.trust.${r.trust_level}`)}</span>
          <span className="text-sm text-muted">{sourceLabel(r.source_system)} · {formatDay(locale, r.as_of)}</span>
        </p>
      </header>
      {search.done === 'created' ? <Notice tone="ok">{t('programmes.figures.done.created')}</Notice> : null}
      {search.done === 'verified' ? <Notice tone="ok">{t('programmes.figures.done.verified')}</Notice> : null}
      {err ? <Notice tone="error">{t(`programmes.errors.${err}`)}</Notice> : null}

      <section className="card p-4" aria-labelledby="facts">
        <h2 id="facts" className="sr-only">{title}</h2>
        <dl className="facts" data-testid="figure-facts">
          <dt>{t('programmes.figures.detail.value')}</dt>
          <dd className="text-lg font-semibold tabular">{valueText(locale, crore, r, ind)}</dd>
          <dt>{t('programmes.figures.detail.geography')}</dt>
          <dd>{r.scope === 'state' ? t('programmes.figures.detail.stateScope') : t('programmes.figures.detail.districtScope', { district: districtName })}</dd>
          <dt>{t('programmes.figures.detail.asOf')}</dt>
          <dd>{formatDay(locale, r.as_of)}</dd>
          {r.period_label ? <><dt>{t('programmes.figures.detail.period')}</dt><dd>{r.period_label}</dd></> : null}
          <dt>{t('programmes.figures.detail.captured')}</dt>
          <dd>{formatDay(locale, r.captured_on)}</dd>
          <dt>{t('programmes.figures.detail.sourceSystem')}</dt>
          <dd>{sourceLabel(r.source_system)}</dd>
          <dt>{t('programmes.figures.detail.sourceNote')}</dt>
          <dd data-testid="figure-source">{pickText(locale, r.source_note_en, r.source_note_te)}</dd>
          {r.quality_flag ? (
            <>
              <dt>{t('programmes.figures.detail.quality')}</dt>
              <dd><span className="flag">{t(`programmes.figures.quality.${r.quality_flag}`)}</span>{r.quality_note_en ? <span className="block text-sm">{r.quality_note_en}</span> : null}</dd>
            </>
          ) : null}
          <dt>{t('programmes.figures.detail.recorded')}</dt>
          <dd>{r.created_by_name ?? t('programmes.figures.detail.system')} · {formatDay(locale, r.created_at)}</dd>
          {r.verified_at ? <><dt>{t('programmes.figures.detail.verifiedBy')}</dt><dd>{r.verified_by_name ?? ''} · {formatDay(locale, r.verified_at)}</dd></> : null}
          {programme?.full_name_en || programme?.name_note_en ? (
            <><dt>{t('dashboard.table.programme')}</dt><dd>{[programme.full_name_en, programme.name_note_en].filter(Boolean).join(' · ')}</dd></>
          ) : null}
          {ind ? (
            <>
              <dt>{t('programmes.figures.detail.definition')}</dt>
              <dd>{pickText(locale, ind.definition_en, ind.definition_te)}</dd>
              {ind.definition_note_en ? <><dt>{t('programmes.figures.detail.definitionNote')}</dt><dd>{ind.definition_note_en}</dd></> : null}
            </>
          ) : null}
        </dl>
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="verify">
        <h2 id="verify" className="font-semibold">{r.trust_level === 'reported' && canVerify && !r.created_by_me ? t('programmes.figures.detail.verifyTitle') : t('dashboard.trustTitle')}</h2>
        {r.trust_level === 'reference' ? <p className="text-sm text-muted" data-testid="reference-readonly">{t('programmes.figures.detail.referenceReadOnly')}</p>
          : r.trust_level !== 'reported' ? <p className="text-sm">{t('programmes.figures.detail.isVerified')}</p>
            : r.created_by_me ? <p className="text-sm text-muted" data-testid="own-figure">{t('programmes.figures.detail.ownFigure')}</p>
              : canVerify ? (
                <>
                  <p className="max-w-prose text-sm text-muted">{t('programmes.figures.detail.verifyBody')}</p>
                  <VerifyFigureForm district={district} id={r.id} rowVersion={r.row_version} />
                </>
              ) : <p className="text-sm text-muted">{t('programmes.figures.detail.noVerify')}</p>}
      </section>

      {others.length > 0 ? (
        <section className="card min-w-0" aria-labelledby="others">
          <h2 id="others" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('programmes.figures.detail.others')}</h2>
          <ul className="grid gap-2 p-4">
            {others.map((o) => (
              <li key={o.id} className="flex flex-wrap items-center gap-2 text-sm">
                <Link href={`${base}/${o.id}`} className="link tabular">{valueText(locale, crore, o, ind)}</Link>
                <span className="trust" data-tone={trustTone(o.trust_level)}>{t(`dashboard.trust.${o.trust_level}`)}</span>
                <span className="text-muted">{sourceLabel(o.source_system)} · {formatDay(locale, o.as_of)}</span>
              </li>
            ))}
          </ul>
        </section>
      ) : null}
    </div>
  );
}
