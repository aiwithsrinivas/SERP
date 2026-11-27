import 'server-only';
import { unstable_cache } from 'next/cache';
import { cache } from 'react';
import { z } from 'zod';
import {
  documentRowSchema, figureRowSchema, mandalRowSchema, mediaRowSchema, officeRowSchema, pageListRowSchema, pageRowSchema,
  personRowSchema, postRowSchema, publicLotSchema, publicProductCategorySchema, publicProductSchema, resolvedHostSchema, siteListRowSchema, siteSchema, type PageKind, type PostKind,
  type PublicSiteRpcArgs, type PublicSiteRpcName,
} from '@serp/db';
import { callPublicSite } from './backend';

/**
 * Cached readers of the public site (ISR, PUBLIC_WEBSITE_SITEMAP §5). Every result is validated with the shared Zod
 * contract and cached as plain JSON with two tags: `public-site:<district code>` (everything of one district) and
 * `public-sites` (the site list and hostname mappings). Publishing in the portal revalidates those tags
 * (revalidateTag); until that hook exists, entries expire after REVALIDATE_SECONDS (OPEN_DECISIONS #51).
 */
export const REVALIDATE_SECONDS = 300;
export const TAG_SITES = 'public-sites';
export const tagSite = (code: string) => `public-site:${code}`;

async function rows<N extends PublicSiteRpcName, T extends z.ZodType>(name: N, args: PublicSiteRpcArgs<N>, schema: T): Promise<z.infer<T>[]> {
  const data = await callPublicSite(name, args);
  return z.array(schema).parse(data ?? []);
}

/** Tags depend only on the first argument (the district code), so one revalidateTag refreshes a whole site. */
function cached<A extends string[], R>(key: string, tags: (code: string) => string[], fn: (...args: A) => Promise<R>) {
  return cache((...args: A): Promise<R> =>
    unstable_cache(() => fn(...args), ['public-site', key, ...args], { revalidate: REVALIDATE_SECONDS, tags: tags(args[0] ?? '') })());
}

export const loadSites = cached('sites', () => [TAG_SITES], () => rows('sites', {}, siteListRowSchema));

export const resolveHost = cached('host', () => [TAG_SITES], async (hostname: string) =>
  (await rows('resolve_host', { p_hostname: hostname }, resolvedHostSchema))[0]?.code ?? null);

export const loadSite = cached('site', (code) => [tagSite(code)], async (code: string) => {
  const data = await callPublicSite('site', { p_code: code });
  return data === null || data === undefined ? null : siteSchema.parse(data);
});

export const loadMandals = cached('mandals', (code) => [tagSite(code)], (code: string) =>
  rows('mandals', { p_code: code }, mandalRowSchema));

export const loadOffices = cached('offices', (code) => [tagSite(code)], (code: string) =>
  rows('offices', { p_code: code }, officeRowSchema));

export const loadPeople = cached('people', (code) => [tagSite(code)], (code: string) =>
  rows('people', { p_code: code }, personRowSchema));

export const loadPages = cached('pages', (code) => [tagSite(code)], (code: string, kind: PageKind) =>
  rows('pages', { p_code: code, p_kind: kind }, pageListRowSchema));

export const loadPage = cached('page', (code) => [tagSite(code)], async (code: string, kind: PageKind, slug: string) =>
  (await rows('page', { p_code: code, p_kind: kind, p_slug: slug }, pageRowSchema))[0] ?? null);

export const loadPosts = cached('posts', (code) => [tagSite(code)], (code: string) =>
  rows('posts', { p_code: code, p_kind: null }, postRowSchema));

export const loadDocuments = cached('documents', (code) => [tagSite(code)], (code: string) =>
  rows('documents', { p_code: code }, documentRowSchema));

export const loadMedia = cached('media', (code) => [tagSite(code)], (code: string, usage: string) =>
  rows('media', { p_code: code, p_usage: usage }, mediaRowSchema));

export const loadFigures = cached('figures', (code) => [tagSite(code)], (code: string) =>
  rows('figures', { p_code: code }, figureRowSchema));

/** Published buyer lots of a district (ADR-19): public columns only, never a producer, mandal or village. */
export const loadBuyerLots = cached('buyer-lots', (code) => [tagSite(code)], (code: string) =>
  rows('buyer_lots', { p_code: code }, publicLotSchema));

export const loadBuyerLot = cached('buyer-lot', (code) => [tagSite(code)], async (code: string, lotCode: string) =>
  (await rows('buyer_lot', { p_code: code, p_lot_code: lotCode }, publicLotSchema))[0] ?? null);

/** Product catalogue (DATABASE_DESIGN §10.3): published products, public columns only (never the producer group). */
export const loadProductCategories = cached('product-categories', (code) => [tagSite(code)], (code: string) =>
  rows('product_categories', { p_code: code }, publicProductCategorySchema));

export const loadProducts = cached('products', (code) => [tagSite(code)], (code: string) =>
  rows('products', { p_code: code }, publicProductSchema));

export const loadProduct = cached('product', (code) => [tagSite(code)], async (code: string, slug: string) =>
  (await rows('product', { p_code: code, p_slug: slug }, publicProductSchema))[0] ?? null);

export type { PostKind };
