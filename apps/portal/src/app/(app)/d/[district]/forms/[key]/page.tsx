import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import type { FormDetail } from '@serp/db/form-builder';
import { DiffView } from '@/components/form-builder/diff-view';
import { ActiveToggle, HeaderForm, NewVersionForm, RetireButton } from '@/components/form-builder/record-actions';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { VERSION_TONE } from '@/lib/form-builder-view';
import { formatDay, localName } from '@/lib/names';
import type { DistrictSession } from '@/server/session';
import { formDetail, requireForms } from '@/server/form-builder';

type Params = { district: string; key: string };
type Search = { done?: string; v?: string; a?: string; b?: string };

export async function generateMetadata({ params }: { params: Promise<Params> }): Promise<Metadata> {
  const { district, key } = await params;
  const t = await getTranslations('formBuilder');
  try {
    const s = await requireForms(district);
    const f = await formDetail(s.be, district, decodeURIComponent(key));
    return { title: f ? localName(await getLocale(), f.title_en, f.title_te) : t('title') };
  } catch {
    return { title: t('title') };
  }
}

/**
 * One form: what it is (scope, purpose, permissions, use in this district), its versions with their history (status,
 * dates, who changed it, change note, submissions) and a comparison of any two versions. Actions appear only when the
 * database says the user may change this form: title, switch on / off, start a new version or open the draft, retire a
 * published version.
 */
// helpKey: field.forms
export default async function FormRecordPage({ params, searchParams }: { params: Promise<Params>; searchParams: Promise<Search> }) {
  const { district, key } = await params;
  const s = await requireForms(district);
  return <Suspense fallback={<LoadingBlock />}><FormRecord s={s} district={district} formKey={decodeURIComponent(key)} q={await searchParams} /></Suspense>;
}

async function FormRecord({ s, district, formKey, q }: { s: DistrictSession; district: string; formKey: string; q: Search }) {
  const [t, locale] = await Promise.all([getTranslations('formBuilder'), getLocale()]);
  let f: FormDetail | null;
  try {
    f = await formDetail(s.be, district, formKey);
  } catch {
    return <Notice tone="error">{t('unavailable')}</Notice>;
  }
  if (!f) notFound();
  const root = `/d/${district}/forms`;
  const href = `${root}/${encodeURIComponent(f.key)}`;
  const title = localName(locale, f.title_en, f.title_te);
  const draft = f.versions.find((v) => v.status === 'draft') ?? null;
  const newestPublished = f.versions.find((v) => v.status === 'published') ?? null;
  const numbers = f.versions.map((v) => v.version);
  const pick = (raw: string | undefined, fallback: number | undefined) => {
    const n = Number(raw);
    return numbers.includes(n) ? n : fallback;
  };
  const b = pick(q.b, numbers[0]);
  const a = pick(q.a, numbers.find((n) => b !== undefined && n < b));
  const va = f.versions.find((v) => v.version === a);
  const vb = f.versions.find((v) => v.version === b);
  return (
    <div className="grid gap-5">
      <div>
        <p className="text-sm text-muted"><Link href={root} className="link">{t('record.back')}</Link></p>
        <h1 className="text-2xl font-semibold" data-testid="form-title">{title}</h1>
        <div className="mt-2 flex flex-wrap gap-2">
          <span className="pill" data-tone="info">{t(`scope.${f.scope}`)}</span>
          <span className="pill">{t(`purpose.${f.purpose}`)}</span>
          {!f.active ? <span className="pill" data-tone="muted">{t('status.off')}</span> : null}
          {f.is_sample ? <span className="pill" data-tone="warn">{t('sample')}</span> : null}
        </div>
      </div>
      {q.done === 'published' ? <Notice tone="ok">{t('done.published', { v: Number(q.v) || 0 })}</Notice> : null}
      {q.done === 'discarded' ? <Notice tone="ok">{t('done.discarded')}</Notice> : null}
      {!f.can_manage ? <Notice tone="info">{t('record.readOnlyNote')}</Notice> : null}

      <section className="card grid gap-3 p-4" aria-labelledby="fb-about">
        <h2 id="fb-about" className="font-semibold">{t('record.about')}</h2>
        <dl className="fb-facts">
          <div><dt>{t('record.key')}</dt><dd><code data-testid="form-key">{f.key}</code></dd></div>
          <div><dt>{t('record.submitPermission')}</dt><dd><code>{f.submit_permission}</code></dd></div>
          <div><dt>{t('record.readPermission')}</dt><dd><code>{f.read_permission}</code></dd></div>
          <div><dt>{t('record.usage')}</dt><dd data-testid="form-usage">{f.usage_known
            ? t('record.usageLine', { submissions: f.submissions, sent: f.sent, templates: f.task_templates })
            : t('record.usageUnknown', { templates: f.task_templates })}</dd></div>
        </dl>
        {f.description_en ? <p className="text-sm text-muted">{localName(locale, f.description_en, f.description_te)}</p> : null}
        {f.can_manage ? (
          <details className="fb-details">
            <summary>{t('record.header')}</summary>
            <HeaderForm district={district} formKey={f.key} rowVersion={f.row_version}
              values={{ titleEn: f.title_en, titleTe: f.title_te, descriptionEn: f.description_en, descriptionTe: f.description_te }} />
          </details>
        ) : null}
        {f.can_manage ? <ActiveToggle district={district} formKey={f.key} rowVersion={f.row_version} active={f.active} /> : null}
      </section>

      {f.can_manage ? (
        <section className="card grid gap-3 p-4" aria-labelledby="fb-next">
          <h2 id="fb-next" className="font-semibold">{t('record.nextTitle')}</h2>
          {draft ? (
            <div className="flex flex-wrap items-center gap-3">
              <p className="text-sm">{t('record.draftOpen', { v: draft.version })}</p>
              <Link href={`${href}/build`} className="btn btn-primary" data-testid="open-draft">{t('record.openDraft', { v: draft.version })}</Link>
            </div>
          ) : <NewVersionForm district={district} formKey={f.key} />}
        </section>
      ) : null}

      <section className="grid gap-3" aria-labelledby="fb-versions">
        <div>
          <h2 id="fb-versions" className="text-lg font-semibold">{t('record.versions')}</h2>
          <p className="text-sm text-muted">{t('record.versionsIntro')}</p>
        </div>
        <ol className="fb-versions" data-testid="form-versions">
          {f.versions.map((v) => {
            const superseded = v.status === 'published' && newestPublished !== null && v.version < newestPublished.version;
            return (
              <li key={v.id} className="card grid gap-2 p-3" data-testid="version-card" data-version={v.version} data-status={v.status}>
                <div className="flex flex-wrap items-center gap-2">
                  <h3 className="font-semibold">{t('record.version', { v: v.version })}</h3>
                  <span className="pill" data-tone={VERSION_TONE[v.status]}>{t(`status.${v.status}`)}</span>
                  {superseded ? <span className="pill" data-tone="muted">{t('record.superseded')}</span> : null}
                  {v === newestPublished ? <span className="pill" data-tone="ok">{t('record.offered')}</span> : null}
                </div>
                <p className="text-sm">{v.change_note ?? <span className="text-muted">{t('record.noNote')}</span>}</p>
                <p className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted">
                  <span>{t('record.createdOn', { date: formatDay(locale, v.created_at) })}</span>
                  {v.published_at ? <span>{t('record.publishedOn', { date: formatDay(locale, v.published_at) })}</span> : null}
                  {v.retired_at ? <span>{t('record.retiredOn', { date: formatDay(locale, v.retired_at) })}</span> : null}
                  {v.updated_by_name ? <span>{t('record.changedBy', { name: v.updated_by_name })}</span> : null}
                  {f.usage_known ? <span>{t('record.submissions', { n: v.submissions })}</span> : null}
                </p>
                <div className="flex flex-wrap items-center gap-2">
                  <Link href={`${href}/v/${v.version}`} className="btn btn-ghost btn-sm" aria-label={t('record.previewOf', { v: v.version })}>{t('record.preview')}</Link>
                  {v.status === 'draft' && f.can_manage
                    ? <Link href={`${href}/build`} className="btn btn-primary btn-sm">{t('record.openDraft', { v: v.version })}</Link> : null}
                  {v.status === 'published' && f.can_manage
                    ? <RetireButton district={district} formKey={f.key} versionId={v.id} rowVersion={v.row_version} version={v.version} /> : null}
                </div>
              </li>
            );
          })}
        </ol>
      </section>

      {f.versions.length > 1 ? (
        <section className="card grid gap-3 p-4" aria-labelledby="fb-compare">
          <h2 id="fb-compare" className="font-semibold">{t('record.compare')}</h2>
          <form method="get" action={href} className="flex flex-wrap items-end gap-3">
            <div className="grid gap-1.5">
              <label htmlFor="fb-cmp-a" className="text-sm font-medium">{t('record.compareA')}</label>
              <select id="fb-cmp-a" name="a" className="input" defaultValue={a !== undefined ? String(a) : undefined}>
                {numbers.map((n) => <option key={n} value={n}>{t('record.version', { v: n })}</option>)}
              </select>
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="fb-cmp-b" className="text-sm font-medium">{t('record.compareB')}</label>
              <select id="fb-cmp-b" name="b" className="input" defaultValue={b !== undefined ? String(b) : undefined}>
                {numbers.map((n) => <option key={n} value={n}>{t('record.version', { v: n })}</option>)}
              </select>
            </div>
            <button type="submit" className="btn btn-ghost">{t('record.compareGo')}</button>
          </form>
          {va && vb ? <DiffView from={va.definition} to={vb.definition} fromLabel={t('record.version', { v: va.version })}
            toLabel={t('record.version', { v: vb.version })} locale={locale} /> : null}
        </section>
      ) : null}
    </div>
  );
}
