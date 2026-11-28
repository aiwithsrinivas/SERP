import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { indexValues, settingList, type FigureIndex, type Indicator, type Programme } from '@serp/db/dashboard';
import {
  canAdd, effectiveSize, indicatorChoices, type DesignWidget, type LayoutDetail, type VersionRow, type WidgetKindDef,
} from '@serp/db/dashboard-design';
import { ColChip } from '@/components/collection/parts';
import '@/components/collection/collection.css';
import { DdAction, DdPublishForm, DdWidgetForm, type Option, type WidgetFormProps } from '@/components/dashboard-design/designer-forms';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { badgeDate, indicatorName, programmeName } from '@/lib/dashboard-view';
import { formatDay, localName } from '@/lib/names';
import { dashboardValues, indicators, programmes } from '@/server/dashboard';
import { designCatalogue, designLayout, designWidgets, requireDesigner } from '@/server/dashboard-design';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('dashboardDesigner'))('designer.title') };
}

type Search = { w?: string; add?: string; q?: string; view?: string; confirm?: string; v?: string; pv?: string; done?: string };
type T = Awaited<ReturnType<typeof getTranslations>>;

/**
 * The designer of one layout (DATABASE_DESIGN §14.1.5): the widgets of the draft with Move up / Move down, size and Remove
 * (buttons, never drag-only), the settings panel of the chosen widget (indicators from the registry with the district's
 * trust and source), the palette with search, the live preview with the district's real figures at desktop and phone
 * width, Publish with confirmation, and the version history with Restore. The database decides every step.
 */
// helpKey: dashboard.designer
export default async function DesignerPage({ params, searchParams }: {
  params: Promise<{ district: string; layout: string }>; searchParams: Promise<Search>;
}) {
  const { district, layout } = await params;
  await requireDesigner(district);
  if (!uuidSchema.safeParse(layout).success) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Designer district={district} layoutId={layout} search={await searchParams} />
    </Suspense>
  );
}

const DONE = ['variant', 'draft', 'added', 'saved', 'moved', 'resized', 'removed', 'published', 'restored', 'discarded'] as const;

async function Designer({ district, layoutId, search }: { district: string; layoutId: string; search: Search }) {
  const s = await requireDesigner(district);
  const [t, locale] = await Promise.all([getTranslations(), getLocale()]);
  let layout: LayoutDetail | null;
  let catalogue: WidgetKindDef[];
  let registry: Indicator[];
  let progs: Programme[];
  let index: FigureIndex;
  try {
    [layout, catalogue, registry, progs, index] = await Promise.all([
      designLayout(s.be, district, layoutId), designCatalogue(s.be), indicators(s.be), programmes(s.be),
      dashboardValues(s.be, district).then(indexValues),
    ]);
  } catch {
    return <Notice tone="error">{t('dashboardDesigner.errors.unavailable')}</Notice>;
  }
  if (!layout) notFound();
  const draft = layout.versions.find((v) => v.status === 'draft') ?? null;
  const published = layout.versions.find((v) => v.status === 'published') ?? null;
  const editing = layout.can_edit && draft !== null;
  const shown = draft ?? published;
  let widgets: DesignWidget[] = [];
  try {
    widgets = shown ? await designWidgets(s.be, district, shown.id) : [];
  } catch {
    return <Notice tone="error">{t('dashboardDesigner.errors.unavailable')}</Notice>;
  }
  const districtName = localName(locale, s.district.name_en, s.district.name_te);
  const scopeLabel = layout.scope === 'state' ? t('dashboardDesigner.scope.state') : t('dashboardDesigner.scope.district', { district: districtName });
  const dashName = localName(locale, layout.dashboard.name_en, layout.dashboard.name_te);
  const kinds = new Map(catalogue.map((k) => [k.code, k]));
  const kindName = (code: string) => {
    const k = kinds.get(code as WidgetKindDef['code']);
    return k ? localName(locale, k.name_en, k.name_te) : code;
  };
  const indicatorsByCode = new Map(registry.map((i) => [i.code, i]));
  const base = `/d/${district}/dashboards/${layout.id}`;
  const done = DONE.find((d) => d === search.done);
  const selected = widgets.find((w) => w.id === search.w) ?? null;
  const adding = editing && !selected ? catalogue.find((k) => k.code === search.add) ?? null : null;
  const previewVersion = layout.versions.find((v) => v.id === search.pv) ?? shown;
  const view = search.view === 'phone' ? 'phone' : 'desktop';
  const restoring = search.confirm === 'restore' ? layout.versions.find((v) => v.id === search.v && v.status === 'superseded') ?? null : null;
  const sizeLabel = (size: string) => t(`dashboardDesigner.size.${size}`);
  const summary = (w: DesignWidget) => widgetSummary(t, locale, w, indicatorsByCode, progs);

  return (
    <div className="grid gap-5" data-testid="designer" data-scope={layout.scope} data-editing={editing ? 'true' : 'false'}>
      <header className="grid gap-2">
        <Link href={`/d/${district}/dashboards`} className="link w-fit text-sm">{t('dashboardDesigner.designer.back')}</Link>
        <h1 className="text-2xl font-semibold">{dashName}<span className="block text-base font-normal text-muted">{scopeLabel}</span></h1>
        <div className="flex flex-wrap gap-2">
          {published ? <ColChip tone="ok">{t('dashboardDesigner.status.publishedNo', { n: published.version_no })}</ColChip> : null}
          {draft ? <ColChip tone="info" testId="draft-chip">{t('dashboardDesigner.status.draftNo', { n: draft.version_no })}</ColChip> : null}
          {layout.in_use ? <ColChip tone="ok">{t('dashboardDesigner.status.inUse')}</ColChip> : <ColChip tone="muted">{t('dashboardDesigner.status.notInUse')}</ColChip>}
        </div>
        {done ? <Notice tone="ok">{t(`dashboardDesigner.done.${done}`)}</Notice> : null}
      </header>

      {/* Confirmation steps (server-drawn, no script needed) */}
      {search.confirm === 'publish' && editing && draft ? (
        <section className="card grid gap-3 p-4 dd-confirm" aria-labelledby="dd-confirm-h" data-testid="confirm-publish">
          <h2 id="dd-confirm-h" className="text-lg font-semibold">{t('dashboardDesigner.publish.title', { n: draft.version_no })}</h2>
          <p className="max-w-prose text-sm text-muted">
            {layout.scope === 'state' ? t('dashboardDesigner.publish.bodyState') : t('dashboardDesigner.publish.bodyDistrict', { district: districtName })}
            {published ? ` ${t('dashboardDesigner.publish.replaces', { n: published.version_no })}` : ''}
          </p>
          <DdPublishForm district={district} layoutId={layout.id} versionId={draft.id} rowVersion={draft.row_version} />
          <Link href={base} className="link w-fit text-sm">{t('dashboardDesigner.cancel')}</Link>
        </section>
      ) : null}
      {search.confirm === 'discard' && editing && draft ? (
        <section className="card grid gap-3 p-4 dd-confirm" aria-labelledby="dd-confirm-h" data-testid="confirm-discard">
          <h2 id="dd-confirm-h" className="text-lg font-semibold">{t('dashboardDesigner.discard.title', { n: draft.version_no })}</h2>
          <p className="max-w-prose text-sm text-muted">{t('dashboardDesigner.discard.body')}</p>
          <div className="flex flex-wrap items-center gap-3">
            <DdAction action="discard" fields={{ district, layoutId: layout.id, versionId: draft.id, rowVersion: String(draft.row_version), confirm: 'yes' }}
              tone="danger" label={t('dashboardDesigner.discard.confirm')} testId="discard-confirm" />
            <Link href={base} className="link text-sm">{t('dashboardDesigner.cancel')}</Link>
          </div>
        </section>
      ) : null}
      {restoring && layout.can_edit ? (
        <section className="card grid gap-3 p-4 dd-confirm" aria-labelledby="dd-confirm-h" data-testid="confirm-restore">
          <h2 id="dd-confirm-h" className="text-lg font-semibold">{t('dashboardDesigner.restore.title', { n: restoring.version_no })}</h2>
          <p className="max-w-prose text-sm text-muted">{t('dashboardDesigner.restore.body', { n: restoring.version_no })}</p>
          {draft ? <Notice tone="warn">{t('dashboardDesigner.errors.draft_open')}</Notice> : (
            <div className="flex flex-wrap items-center gap-3">
              <DdAction action="restore" fields={{ district, layoutId: layout.id, versionId: restoring.id, confirm: 'yes' }} tone="primary"
                label={t('dashboardDesigner.restore.confirm', { n: restoring.version_no })} testId="restore-confirm" />
              <Link href={base} className="link text-sm">{t('dashboardDesigner.cancel')}</Link>
            </div>
          )}
        </section>
      ) : null}

      {/* Toolbar */}
      <div className="dd-toolbar" role="group" aria-label={t('dashboardDesigner.designer.toolbar')}>
        {!layout.can_edit ? (
          <p className="text-sm text-muted" data-testid="read-only">
            {layout.scope === 'state' ? t('dashboardDesigner.designer.readOnlyState') : t('dashboardDesigner.designer.readOnly')}
          </p>
        ) : draft ? (
          <>
            <p className="text-sm">{t('dashboardDesigner.designer.editingDraft', { n: draft.version_no })}</p>
            <Link href={`${base}?confirm=publish#dd-confirm-h`} className="btn btn-primary btn-sm" data-testid="publish">
              {t('dashboardDesigner.publish.open')}
            </Link>
            <Link href={`${base}?confirm=discard#dd-confirm-h`} className="btn btn-ghost btn-sm" data-testid="discard">
              {t('dashboardDesigner.discard.open')}
            </Link>
          </>
        ) : (
          <DdAction action="startDraft" fields={{ district, layoutId: layout.id }} tone="primary" label={t('dashboardDesigner.designer.edit')}
            testId="start-draft" />
        )}
      </div>

      <div className="dd-layout">
        <div className="grid min-w-0 content-start gap-5">
          {/* Widgets of the version */}
          <section className="card min-w-0 p-4" aria-labelledby="dd-widgets-h">
            <h2 id="dd-widgets-h" className="text-base font-semibold">
              {shown ? t('dashboardDesigner.widgets.title', { n: shown.version_no }) : t('dashboardDesigner.widgets.titleNone')}
            </h2>
            {widgets.length === 0 ? (
              <div className="mt-3"><EmptyState title={t('dashboardDesigner.widgets.empty')} /></div>
            ) : (
              <ol className="dd-list" data-testid="dd-widgets">
                {widgets.map((w, i) => {
                  const kind = kinds.get(w.kind);
                  const label = `${i + 1}. ${kindName(w.kind)}: ${summary(w)}`;
                  return (
                    <li key={w.id} id={`dd-widget-${w.id}`} className="dd-item" data-testid="dd-widget" data-kind={w.kind}
                      data-selected={selected?.id === w.id ? 'true' : undefined}>
                      <div className="dd-item-head">
                        <span className="dd-item-no" aria-hidden="true">{i + 1}</span>
                        <div className="min-w-0">
                          <p className="font-medium">{kindName(w.kind)}</p>
                          <p className="dd-item-sum text-sm text-muted">{summary(w)}</p>
                          <p className="text-xs text-muted">{t('dashboardDesigner.widgets.size', { size: sizeLabel(effectiveSize(w)) })}</p>
                        </div>
                      </div>
                      {editing && draft ? (
                        <div className="dd-item-actions">
                          <DdAction action="move" fields={{ district, layoutId: layout.id, widgetId: w.id, direction: 'up' }} label={t('dashboardDesigner.widgets.up')}
                            srLabel={label} disabled={i === 0} testId="move-up" />
                          <DdAction action="move" fields={{ district, layoutId: layout.id, widgetId: w.id, direction: 'down' }} label={t('dashboardDesigner.widgets.down')}
                            srLabel={label} disabled={i === widgets.length - 1} testId="move-down" />
                          {kind && kind.sizes.length > 1 ? (
                            <div className="dd-sizes" role="group" aria-label={t('dashboardDesigner.widgets.sizeOf', { name: label })}>
                              {kind.sizes.map((size) => (
                                <DdAction key={size} action="resize" fields={{ district, layoutId: layout.id, versionId: draft.id, widgetId: w.id, size }}
                                  label={sizeLabel(size)} srLabel={label} pressed={effectiveSize(w) === size} disabled={effectiveSize(w) === size}
                                  testId={`size-${size}`} />
                              ))}
                            </div>
                          ) : null}
                          <Link href={`${base}?w=${w.id}#dd-settings`} className="btn btn-ghost btn-sm" data-testid="widget-settings">
                            {t('dashboardDesigner.widgets.settings')}<span className="sr-only">: {label}</span>
                          </Link>
                          <DdAction action="remove" fields={{ district, layoutId: layout.id, widgetId: w.id }} tone="danger"
                            label={t('dashboardDesigner.widgets.remove')} srLabel={label} testId="remove" />
                        </div>
                      ) : null}
                    </li>
                  );
                })}
              </ol>
            )}
          </section>

          {/* Settings panel */}
          {editing && draft && (selected || adding) ? (
            <section className="card min-w-0 p-4" aria-labelledby="dd-settings" data-testid="settings-panel">
              <h2 id="dd-settings" className="text-base font-semibold" tabIndex={-1}>
                {selected ? t('dashboardDesigner.settings.titleOf', { kind: kindName(selected.kind), n: widgets.indexOf(selected) + 1 })
                  : t('dashboardDesigner.settings.titleNew', { kind: kindName(adding!.code) })}
              </h2>
              <div className="mt-3">
                <DdWidgetForm key={selected?.id ?? adding!.code} district={district} layoutId={layout.id} versionId={draft.id}
                  {...widgetFormProps(t, locale, (selected ? kinds.get(selected.kind) : adding)!, selected, registry, progs, index)} />
              </div>
              <Link href={base} className="link mt-3 inline-block text-sm">{t('dashboardDesigner.settings.close')}</Link>
            </section>
          ) : null}

          {/* Palette */}
          {editing && draft ? (
            <section className="card min-w-0 p-4" aria-labelledby="dd-palette-h" data-testid="palette">
              <h2 id="dd-palette-h" className="text-base font-semibold">{t('dashboardDesigner.palette.title')}</h2>
              <form method="get" action={base} role="search" className="dd-search" aria-label={t('dashboardDesigner.palette.search')}>
                <label htmlFor="dd-q" className="sr-only">{t('dashboardDesigner.palette.search')}</label>
                <input id="dd-q" name="q" className="input" defaultValue={search.q ?? ''} placeholder={t('dashboardDesigner.palette.searchPlaceholder')}
                  autoComplete="off" />
                <button type="submit" className="btn btn-ghost btn-sm">{t('dashboardDesigner.palette.searchButton')}</button>
              </form>
              <PaletteList t={t} locale={locale} catalogue={catalogue} widgets={widgets} q={search.q ?? ''} base={base} />
            </section>
          ) : null}
        </div>

        {/* Live preview */}
        <section className="card min-w-0 p-4 dd-preview" aria-labelledby="dd-preview-h">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 id="dd-preview-h" className="text-base font-semibold">
              {previewVersion ? t('dashboardDesigner.preview.title', { n: previewVersion.version_no }) : t('dashboardDesigner.preview.titleNone')}
            </h2>
            <nav className="dd-seg" aria-label={t('dashboardDesigner.preview.width')}>
              {(['desktop', 'phone'] as const).map((v) => (
                <Link key={v} href={`${base}?view=${v}${previewVersion && previewVersion !== shown ? `&pv=${previewVersion.id}` : ''}${search.w ? `&w=${search.w}` : ''}#dd-preview-h`}
                  className="dd-seg-link" aria-current={view === v ? 'true' : undefined} data-testid={`preview-${v}`}>
                  {t(`dashboardDesigner.preview.${v}`)}
                </Link>
              ))}
            </nav>
          </div>
          <p className="mt-1 text-xs text-muted">{t('dashboardDesigner.preview.note', { district: districtName })}</p>
          {previewVersion ? (
            <div className="dd-frame" data-view={view}>
              <iframe title={t('dashboardDesigner.preview.frameTitle', { n: previewVersion.version_no, width: t(`dashboardDesigner.preview.${view}`) })}
                src={`/dd-preview/${district}/${previewVersion.id}?r=${previewVersion.row_version}-${widgets.map((w) => w.row_version).join('.')}-${widgets.length}`}
                data-testid="preview-frame" />
            </div>
          ) : <div className="mt-3"><EmptyState title={t('dashboardDesigner.preview.empty')} /></div>}
        </section>
      </div>

      {/* Version history */}
      <section className="card min-w-0 p-4" aria-labelledby="dd-history-h">
        <h2 id="dd-history-h" className="text-base font-semibold">{t('dashboardDesigner.history.title')}</h2>
        <ol className="dd-history" data-testid="history">
          {layout.versions.map((v) => (
            <HistoryItem key={v.id} t={t} locale={locale} v={v} base={base} canRestore={layout.can_edit && !draft && v.status === 'superseded'}
              previewing={previewVersion?.id === v.id} />
          ))}
        </ol>
      </section>
    </div>
  );
}

function HistoryItem({ t, locale, v, base, canRestore, previewing }: {
  t: T; locale: string; v: VersionRow; base: string; canRestore: boolean; previewing: boolean;
}) {
  const tone = v.status === 'published' ? 'ok' : v.status === 'draft' ? 'info' : 'muted';
  return (
    <li className="dd-history-item" data-testid="version" data-version={v.version_no} data-status={v.status}>
      <div className="flex flex-wrap items-center gap-2">
        <span className="font-medium">{t('dashboardDesigner.history.version', { n: v.version_no })}</span>
        <ColChip tone={tone}>{t(`dashboardDesigner.status.${v.status}`)}</ColChip>
        {previewing ? <ColChip tone="info">{t('dashboardDesigner.history.inPreview')}</ColChip> : null}
      </div>
      <p className="text-xs text-muted">
        {v.published_at
          ? t('dashboardDesigner.history.publishedBy', { date: formatDay(locale, v.published_at), name: v.published_by_name ?? t('dashboardDesigner.list.system') })
          : t('dashboardDesigner.history.createdBy', { date: formatDay(locale, v.created_at), name: v.created_by_name ?? t('dashboardDesigner.list.system') })}
        {' · '}{t('dashboardDesigner.history.widgets', { n: v.widget_count })}
        {v.based_on_version_no !== null
          ? ` · ${v.based_on_scope === 'state' && v.version_no === 1 ? t('dashboardDesigner.history.fromState', { n: v.based_on_version_no }) : t('dashboardDesigner.history.basedOn', { n: v.based_on_version_no })}`
          : ''}
      </p>
      {v.change_note ? <p className="text-sm" lang="en">{v.change_note}</p> : null}
      <div className="flex flex-wrap gap-2">
        {!previewing ? (
          <Link href={`${base}?pv=${v.id}#dd-preview-h`} className="btn btn-ghost btn-sm" data-testid="preview-version">
            {t('dashboardDesigner.history.preview')}<span className="sr-only">: {t('dashboardDesigner.history.version', { n: v.version_no })}</span>
          </Link>
        ) : null}
        {canRestore ? (
          <Link href={`${base}?confirm=restore&v=${v.id}#dd-confirm-h`} className="btn btn-ghost btn-sm" data-testid="restore">
            {t('dashboardDesigner.history.restore', { n: v.version_no })}
          </Link>
        ) : null}
      </div>
    </li>
  );
}

function PaletteList({ t, locale, catalogue, widgets, q, base }: {
  t: T; locale: string; catalogue: WidgetKindDef[]; widgets: DesignWidget[]; q: string; base: string;
}) {
  const needle = q.trim().toLocaleLowerCase();
  const shown = catalogue.filter((k) => !needle || [k.name_en, k.name_te ?? '', k.description_en ?? '', k.description_te ?? '', k.code]
    .some((x) => x.toLocaleLowerCase().includes(needle)));
  if (shown.length === 0) return <p className="mt-3 text-sm text-muted" role="status">{t('dashboardDesigner.palette.noMatch', { q })}</p>;
  return (
    <ul className="dd-palette" data-testid="palette-list">
      {shown.map((k) => {
        const name = localName(locale, k.name_en, k.name_te);
        const blocked = canAdd(k, widgets);
        return (
          <li key={k.code} className="dd-palette-item" data-kind={k.code}>
            <p className="font-medium">{name}</p>
            <p className="text-sm text-muted">{localName(locale, k.description_en, k.description_te)}</p>
            <p className="text-xs text-muted">{t('dashboardDesigner.palette.sizes', { sizes: k.sizes.map((s) => t(`dashboardDesigner.size.${s}`)).join(' · ') })}</p>
            {blocked ? (
              <p className="text-xs text-muted" data-testid="palette-blocked">{t(`dashboardDesigner.problems.${blocked}`)}</p>
            ) : (
              <Link href={`${base}?add=${k.code}#dd-settings`} className="btn btn-ghost btn-sm w-fit" data-testid="palette-add">
                {t('dashboardDesigner.palette.add')}<span className="sr-only">: {name}</span>
              </Link>
            )}
          </li>
        );
      })}
    </ul>
  );
}

/** One line saying what a widget shows (indicator, programme, own title or the note). */
function widgetSummary(t: T, locale: string, w: DesignWidget, ind: ReadonlyMap<string, Indicator>, progs: readonly Programme[]): string {
  const own = locale === 'te' && w.title_te ? w.title_te : w.title_en;
  if (w.kind === 'text_note') {
    const body = (locale === 'te' && w.body_te ? w.body_te : w.body_en) ?? '';
    return own ?? (body.length > 60 ? `${body.slice(0, 60)}…` : body);
  }
  if (w.kind === 'indicator_table') return `${own ?? ''} (${t('dashboardDesigner.widgets.rows', { n: w.sub_indicator_codes.length })})`;
  const main = w.indicator_code ? indicatorName(locale, ind.get(w.indicator_code), w.indicator_code) : '';
  const programme = w.programme_code ? programmeName(locale, progs.find((p) => p.code === w.programme_code), w.programme_code) : null;
  return programme ? `${programme} · ${main}` : main;
}

/** Options of the settings panel, each indicator with what the district has for it now (trust · source · date). */
function widgetFormProps(t: T, locale: string, kind: WidgetKindDef, w: DesignWidget | null, registry: Indicator[], progs: Programme[],
  index: FigureIndex): Omit<WidgetFormProps, 'district' | 'layoutId' | 'versionId'> {
  const choices = indicatorChoices(kind, registry);
  const group = (i: Indicator) => (t.has(`programmes.indicatorCategories.${i.category_code}`) ? t(`programmes.indicatorCategories.${i.category_code}`) : i.category_code);
  const sourceLabel = (src: string) => (t.has(`dashboard.sources.${src}`) ? t(`dashboard.sources.${src}`) : src);
  const note = (i: Indicator): string => {
    if (i.dimension === 'none') {
      const v = index.get('district', i.code);
      return v ? t('dashboard.badge', { trust: t(`dashboard.trust.${v.trust_level}`), source: sourceLabel(v.source_system), date: badgeDate(locale, v) })
        : t('dashboard.overview.awaitingTile');
    }
    const n = index.list('district', i.code).length;
    return n > 0 ? t('dashboardDesigner.form.figures', { n }) : t('dashboard.overview.awaitingTile');
  };
  const opt = (i: Indicator): Option => ({ value: i.code, label: indicatorName(locale, i, i.code), group: group(i), note: note(i) });
  const cats = [...new Set(progs.map((p) => p.category_code))];
  const categories = settingList(w?.settings ?? {}, kind.settings_keys.includes('programme_categories') ? 'programme_categories' : 'programme_category');
  const limit = typeof w?.settings.limit === 'number' ? w.settings.limit : null;
  const sector = settingList(w?.settings ?? {}, 'sector_indicator')[0] ?? null;
  return {
    kind: {
      code: kind.code, name: localName(locale, kind.name_en, kind.name_te), sizes: kind.sizes, defaultSize: kind.default_size,
      indicatorMode: kind.indicator_mode, ofAllowed: kind.of_allowed, subMax: kind.sub_max, subMin: kind.sub_min,
      settingsKeys: kind.settings_keys, titleMode: kind.title_mode, bodyMode: kind.body_mode,
      // A KPI-like kind over a programme indicator names its programme (the database rule, config.dashboard_widget_problem).
      programmeNeeded: kind.indicator_mode === 'required' && kind.indicator_dimensions.includes('none') && kind.indicator_dimensions.includes('programme'),
    },
    widget: w ? {
      id: w.id, rowVersion: w.row_version, size: effectiveSize(w), indicatorCode: w.indicator_code, ofIndicatorCode: w.of_indicator_code,
      sub: w.sub_indicator_codes, programmeCode: w.programme_code, categories, limit, sectorIndicator: sector, titleEn: w.title_en,
      titleTe: w.title_te, bodyEn: w.body_en, bodyTe: w.body_te,
    } : null,
    options: {
      main: choices.main.map(opt), of: choices.of.map(opt), sub: choices.sub.map(opt), sector: choices.sector.map(opt),
      programmes: progs.map((p) => ({ value: p.code, label: programmeName(locale, p, p.code),
        group: t.has(`programmes.categories.${p.category_code}`) ? t(`programmes.categories.${p.category_code}`) : p.category_code })),
      categories: cats.map((c) => ({ value: c, label: t.has(`programmes.categories.${c}`) ? t(`programmes.categories.${c}`) : c })),
    },
    sizeLabels: Object.fromEntries(['small', 'medium', 'large'].map((s) => [s, t(`dashboardDesigner.size.${s}`)])),
  };
}
