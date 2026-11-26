/**
 * Markers of the LOCAL ONLY public-site data (no imports, no server-only guard) so e2e tests can assert that the
 * seeded draft never reaches the public site and can try host-based resolution on <code>.localhost.
 */
export const LOCAL_DRAFT_TITLE = 'LOCAL TEST DRAFT: must never appear on the public site';
export const LOCAL_DRAFT_SLUG = 'drda-profile';
export const LOCAL_HOST_SUFFIX = '.localhost';

/**
 * Markers of the LOCAL ONLY sample buyer lots (seeded only when SERP_LOCAL_SAMPLE_LOTS=1, e.g. by the public e2e run): a
 * clearly labelled sample commodity, a published lot and a draft lot in the first pilot by LGD order, and a sample producer
 * on the published lot whose name must never reach the public site (ADR-19). Never real data; never in supabase/seed.
 */
export const LOCAL_SAMPLE_COMMODITY = 'LOCAL SAMPLE produce (not real data)';
export const LOCAL_SAMPLE_PRODUCER = 'LOCAL TEST PRODUCER: must never appear on the public site';
export const LOCAL_SAMPLE_DRAFT_VARIETY = 'LOCAL TEST DRAFT LOT: must never appear on the public site';
export const LOCAL_SAMPLE_INTERNAL_NOTE = 'LOCAL TEST INTERNAL NOTE: must never appear on the public site';
