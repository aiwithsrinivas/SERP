import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { localName } from '@/lib/names';
import { getPortalSession } from '@/server/session';
import { platformBlock, requestedDistrictPath } from '@/server/platform';

// Access-denied state (forbidden(): wrong district, missing permission, geography out of scope). RLS is the
// real boundary; this page only explains (HTTP 403). Platform Control (ADR-26) adds two explanations: the module of this
// page is not enabled in the district, or the district is in read-only maintenance.
export default async function Forbidden() {
  const t = await getTranslations('common');
  const reason = await explain();
  if (reason) {
    const p = await getTranslations('platform.denied');
    const title = reason.kind === 'module' ? p('moduleTitle') : p('maintenanceTitle');
    const body = reason.kind === 'module' ? p('moduleBody', { module: reason.name, district: reason.district }) : p('maintenanceBody');
    return (
      <main id="main" className="mx-auto flex min-h-screen max-w-xl flex-col justify-center gap-3 px-4" data-testid={`denied-${reason.kind}`}>
        <h1 className="text-xl font-semibold text-fg">{title}</h1>
        <p className="text-sm text-muted">{body}</p>
        <Link href={`/d/${reason.code}`} className="link text-sm">{p('back')}</Link>
      </main>
    );
  }
  return (
    <main id="main" className="mx-auto flex min-h-screen max-w-xl flex-col justify-center gap-3 px-4">
      <h1 className="text-xl font-semibold text-fg">{t('accessDeniedTitle')}</h1>
      <p className="text-sm text-muted">{t('accessDeniedBody')}</p>
      <Link href="/" className="link text-sm">{t('accessDeniedBack')}</Link>
    </main>
  );
}

type Reason = { kind: 'module'; name: string; district: string; code: string } | { kind: 'maintenance'; code: string };

/** Recomputes the Platform Control refusal of this request (if any); never throws. */
async function explain(): Promise<Reason | null> {
  try {
    const path = await requestedDistrictPath();
    if (!path) return null;
    const s = await getPortalSession();
    const d = s?.ctx.districts.find((x) => x.code === path.district);
    if (!s || !d) return null;
    const block = await platformBlock(s.be, d.code);
    if (!block) return null;
    if (block.kind === 'maintenance') return { kind: 'maintenance', code: d.code };
    const [locale, names] = await Promise.all([getLocale(), getTranslations('platform.moduleNames')]);
    const name = names.has(block.module) ? names(block.module) : block.module;
    return { kind: 'module', name, district: localName(locale, d.name_en, d.name_te), code: d.code };
  } catch {
    return null;
  }
}
