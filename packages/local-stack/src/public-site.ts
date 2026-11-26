import type { PGlite } from '@electric-sql/pglite';
import {
  assertPublicSiteRpcArgs, isPublicSiteRpcName, PUBLIC_SITE_SCHEMA, publicSiteRpc, type PublicSiteRpcArgs, type PublicSiteRpcName,
} from '@serp/db';
import type { Tx } from './database';

/**
 * LOCAL ONLY public-site data (never in supabase/seed), written when the local database is first built:
 *  - one hostname `<district code>.localhost` per district whose public site is switched on, so host-based
 *    resolution (ADR-24) can be tried locally (browsers resolve *.localhost to this machine);
 *  - one DRAFT page per such district, so e2e tests can prove that unpublished content never reaches the site.
 * Nothing is published: the local site shows exactly what a district with no approved content shows.
 * Districts come from configuration (authz.public_site_enabled), never from a literal.
 */
import { LOCAL_DRAFT_SLUG, LOCAL_DRAFT_TITLE, LOCAL_HOST_SUFFIX } from './public-site-constants';

export { LOCAL_DRAFT_SLUG, LOCAL_DRAFT_TITLE, LOCAL_HOST_SUFFIX };

export async function seedLocalPublicSite(db: PGlite): Promise<string[]> {
  const sites = (await db.query<{ id: string; code: string }>(
    `select d.id, d.code from core.districts d where authz.public_site_enabled(d.id) order by d.lgd_code`)).rows;
  for (const s of sites) {
    await db.query(
      `insert into core.district_domains (hostname, district_id, is_primary, status) values ($1, $2, true, 'active')
       on conflict (hostname) do nothing`, [`${s.code}${LOCAL_HOST_SUFFIX}`, s.id]);
    const page = (await db.query<{ id: string }>(
      `insert into content.pages (district_id, kind, slug, status, source_system) values ($1, 'page', $2, 'draft', 'local_stand_in')
       on conflict do nothing returning id`, [s.id, LOCAL_DRAFT_SLUG])).rows[0];
    if (page) {
      await db.query(
        `insert into content.page_translations (page_id, district_id, locale, title, summary, body_text, source_system)
         values ($1, $2, 'en', $3, $3, $3, 'local_stand_in'), ($1, $2, 'te', $3, $3, $3, 'local_stand_in')`,
        [page.id, s.id, LOCAL_DRAFT_TITLE]);
    }
  }
  return sites.map((s) => s.code);
}

/** Calls one public_site function by catalogue name with named, parameterised arguments (role anon is set by the caller). */
export async function callPublicSiteRpc<N extends PublicSiteRpcName>(tx: Tx, name: N, args: PublicSiteRpcArgs<N>): Promise<unknown> {
  if (!isPublicSiteRpcName(name) || !/^[a-z_]+$/.test(name)) throw new Error(`unknown public_site rpc ${String(name)}`);
  const spec = publicSiteRpc[name];
  assertPublicSiteRpcArgs(name, args as Record<string, unknown>);
  const declared: readonly string[] = spec.args;
  const params = declared.map((a) => (args as Record<string, string | null>)[a] ?? null);
  const named = declared.map((a, i) => `${a} => $${i + 1}`).join(', ');
  const call = `${PUBLIC_SITE_SCHEMA}.${name}(${named})`;
  if (spec.returns === 'rows') return (await tx.query(`select * from ${call}`, params)).rows;
  const result = await tx.query<{ result: unknown }>(`select ${call} as result`, params);
  return result.rows[0]?.result ?? null;
}
