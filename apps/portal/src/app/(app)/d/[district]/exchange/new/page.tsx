import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { UploadForm } from '@/components/exchange/exchange-forms';
import { EmptyState } from '@/components/empty-state';
import { localName } from '@/lib/names';
import { formatBytes, templateName } from '@/lib/exchange-view';
import { EXCHANGE_PERMISSIONS } from '@/lib/institutions-view';
import { listSources, listTemplates, requireExchange } from '@/server/exchange';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('exchange'))('new.title') };
}

/** Step 1 of an import: template, source, file. Needs exchange.import.run (else 403). */
// helpKey: exchange.centre
export default async function NewImportPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ template?: string }> }) {
  const { district } = await params;
  const s = await requireExchange(district, EXCHANGE_PERMISSIONS.run);
  const [t, locale, templates, sources, q] = await Promise.all([
    getTranslations('exchange'), getLocale(), listTemplates(s.be, district), listSources(s.be), searchParams,
  ]);
  const usable = templates.filter((x) => x.usable);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const chosen = usable.find((x) => x.code === q.template)?.code ?? null;
  return (
    <div className="grid max-w-3xl gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('new.title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('new.intro')}</p>
      </div>
      {usable.length === 0 ? <EmptyState title={t('new.noTemplates')} /> : (
        <div className="card p-4">
          <UploadForm district={district} defaultTemplate={chosen}
            templates={usable.map((x) => ({ code: x.code, label: templateName(x, locale) }))}
            sources={sources.map((x) => ({ code: x.code, label: localName(locale, x.name_en, x.name_te),
              description: (locale === 'te' && x.description_te) || x.description_en }))}
            fileHint={t('new.fileHint', { rows: fmt.format(s.overview.limits.max_rows), size: formatBytes(s.overview.limits.max_bytes, locale) })} />
        </div>
      )}
      <p className="text-sm"><Link href={`/d/${district}/exchange/templates`} className="link">{t('new.downloadTemplate')}</Link></p>
    </div>
  );
}
