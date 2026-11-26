import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { schemeLabel } from '@serp/db/schemes';
import { progressPct } from '@serp/db/dashboard';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import '@/components/dashboard/dashboard.css';
import { TargetValueForm, VerifyTargetForm } from '@/components/schemes/scheme-forms';
import '@/components/schemes/schemes.css';
import { formatFigure, formatPct, trustTone } from '@/lib/dashboard-view';
import { formatDay, localName } from '@/lib/names';
import { isSchemeCode, schemeDoneParam, schemeErrorParam } from '@/lib/scheme-forms';
import { periodLabel, placeName, schemeHref } from '@/lib/schemes-view';
import { pickText } from '@/lib/website-view';
import { requireSchemes, schemeAchievement, schemeCatalogue, schemeTargets, type SchemesSession } from '@/server/schemes';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('schemes'))('targets.detail.title') };
}

type Search = { done?: string; error?: string };

/**
 * One target: scheme, place, period, value and unit, source, trust level, who set, changed and verified it, and the
 * achievement for the same place and period (computed, never typed). A holder of proj.target.verify who did not set or
 * last change it can verify it; a holder of the delegated proj.target.set can change it (back to Reported).
 */
// helpKey: schemes.targets
export default async function TargetPage({ params, searchParams }: {
  params: Promise<{ district: string; code: string; id: string }>; searchParams: Promise<Search>;
}) {
  const { district, code: rawCode, id } = await params;
  const code = decodeURIComponent(rawCode);
  const s = await requireSchemes(district);
  if (!isSchemeCode(code) || !uuidSchema.safeParse(id).success) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Target s={s} district={district} code={code} id={id} search={await searchParams} />
    </Suspense>
  );
}

async function Target({ s, district, code, id, search }: { s: SchemesSession; district: string; code: string; id: string; search: Search }) {
  const [t, locale, rows, targets] = await Promise.all([
    getTranslations(), getLocale(), schemeCatalogue(s.be, district, code),
    s.overview.can.targets_read ? schemeTargets(s.be, district, { id }) : Promise.resolve([]),
  ]);
  const tt = (k: string, v?: Record<string, string | number>) => t(k, v);
  const base = schemeHref(district, code);
  const r = rows[0];
  const x = targets[0];
  if (!r || !x || x.programme_code !== code) {
    return (
      <div className="grid gap-4" data-help-key="schemes.targets">
        <p><Link href={`${base}#sch-targets`} className="link text-sm">{t('schemes.targets.backToScheme')}</Link></p>
        <EmptyState title={t('schemes.targets.detail.notFound')} />
      </div>
    );
  }
  const achievements = await schemeAchievement(s.be, district, { code, fy: x.financial_year, quarter: x.quarter });
  const a = achievements.find((y) => (y.geo_unit_id ?? null) === (x.geo_unit_id ?? null)) ?? null;
  const districtName = localName(locale, s.overview.district.name_en, s.overview.district.name_te);
  const place = placeName(locale, tt, districtName, { geoUnitId: x.geo_unit_id, nameEn: x.geo_name_en, nameTe: x.geo_name_te });
  const crore = t('programmes.units.crore');
  const done = schemeDoneParam(search.done);
  const err = schemeErrorParam(search.error);
  const sameUnit = !a || a.unit === x.unit;
  const pct = a && sameUnit ? progressPct(a.achieved_value, x.target_value) : null;
  const sourceLabel = (v: string) => (t.has(`dashboard.sources.${v}`) ? t(`dashboard.sources.${v}`) : t.has(`schemes.sources.${v}`) ? t(`schemes.sources.${v}`) : v);
  const canVerify = s.overview.can.targets_verify;
  const canChange = s.overview.can.targets_set && r.district_status === 'enabled';
  return (
    <div className="grid gap-5" data-help-key="schemes.targets">
      <p><Link href={`${base}?fy=${encodeURIComponent(x.financial_year)}${x.quarter ? `&quarter=${x.quarter}` : ''}#sch-targets`} className="link text-sm">{t('schemes.targets.backToScheme')}</Link></p>
      <header className="grid gap-2">
        <h1 className="text-2xl font-semibold">{t('schemes.targets.detail.heading', { scheme: schemeLabel(locale, r), place })}</h1>
        <p className="flex flex-wrap items-center gap-2">
          <span className="trust" data-tone={trustTone(x.trust_level)} data-testid="target-trust">{t(`dashboard.trust.${x.trust_level}`)}</span>
          <span className="text-sm text-muted">{periodLabel(tt, x.financial_year, x.quarter)}</span>
        </p>
      </header>
      {done ? <Notice tone="ok">{t(`schemes.done.${done}`)}</Notice> : null}
      {err ? <Notice tone="error">{t(`schemes.errors.${err}`)}</Notice> : null}

      <section className="card p-4" aria-labelledby="tg-facts">
        <h2 id="tg-facts" className="sr-only">{t('schemes.targets.detail.title')}</h2>
        <dl className="facts" data-testid="target-facts">
          <dt>{t('schemes.targets.detail.value')}</dt>
          <dd className="text-lg font-semibold tabular" data-testid="target-value">{formatFigure(x.target_value, x.unit, locale, crore)}</dd>
          <dt>{t('schemes.targets.detail.place')}</dt><dd>{place}</dd>
          <dt>{t('schemes.targets.detail.period')}</dt><dd>{periodLabel(tt, x.financial_year, x.quarter)}</dd>
          <dt>{t('schemes.targets.detail.source')}</dt><dd data-testid="target-source">{pickText(locale, x.source_note_en, x.source_note_te)}</dd>
          <dt>{t('schemes.targets.detail.set')}</dt><dd>{x.created_by_name ?? t('schemes.targets.detail.someone')} · {formatDay(locale, x.created_at)}</dd>
          {x.updated_at !== x.created_at ? <><dt>{t('schemes.targets.detail.changed')}</dt><dd>{x.updated_by_name ?? t('schemes.targets.detail.someone')} · {formatDay(locale, x.updated_at)}</dd></> : null}
          {x.verified_at ? <><dt>{t('schemes.targets.detail.verified')}</dt><dd>{x.verified_by_name ?? ''} · {formatDay(locale, x.verified_at)}</dd></> : null}
          <dt>{t('schemes.targets.detail.achieved')}</dt>
          <dd data-testid="target-achieved">
            {a ? (
              <span className="grid gap-1">
                <span className="tabular">{formatFigure(a.achieved_value, a.unit, locale, crore)}{sameUnit ? ` · ${formatPct(pct, locale)}` : ''}</span>
                <span className="trust w-fit" data-tone={trustTone(a.trust_level)}>
                  {t('dashboard.badge', { trust: t(`dashboard.trust.${a.trust_level}`), source: sourceLabel(a.source_system), date: formatDay(locale, a.as_of) })}
                </span>
                {!sameUnit ? <span className="text-xs text-muted">{t('schemes.targets.unitsDiffer')}</span> : null}
                {a.report_id && s.overview.can.figures_read ? <Link href={`/d/${district}/figures/${a.report_id}`} className="link text-xs">{t('dashboard.overview.viewSource')}</Link> : null}
              </span>
            ) : <span className="text-sm text-muted">{t('schemes.targets.noAchievement')}</span>}
          </dd>
        </dl>
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="tg-verify">
        <h2 id="tg-verify" className="font-semibold">{x.trust_level === 'reported' && canVerify && !x.last_changed_by_me ? t('schemes.targets.detail.verifyTitle') : t('dashboard.trustTitle')}</h2>
        {x.trust_level !== 'reported' ? <p className="text-sm">{t('schemes.targets.detail.isVerified')}</p>
          : x.last_changed_by_me ? <p className="text-sm text-muted" data-testid="own-target">{t('schemes.targets.detail.ownTarget')}</p>
            : canVerify ? (
              <>
                <p className="max-w-prose text-sm text-muted">{t('schemes.targets.detail.verifyBody')}</p>
                <VerifyTargetForm district={district} code={code} id={x.id} rowVersion={x.row_version} />
              </>
            ) : <p className="text-sm text-muted">{t('schemes.targets.detail.noVerify')}</p>}
      </section>

      {canChange ? (
        <section className="card grid gap-3 p-4" aria-labelledby="tg-change">
          <h2 id="tg-change" className="font-semibold">{t('schemes.targets.detail.changeTitle')}</h2>
          <p className="max-w-prose text-sm text-muted">{t('schemes.targets.detail.changeBody')}</p>
          <TargetValueForm district={district} code={code} unitLabel={t(`programmes.units.${x.unit}`)} integer={x.unit === 'count'}
            period={null} id={x.id} rowVersion={x.row_version} />
        </section>
      ) : null}
    </div>
  );
}
