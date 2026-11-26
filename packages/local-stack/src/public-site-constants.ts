/**
 * Markers of the LOCAL ONLY public-site data (no imports, no server-only guard) so e2e tests can assert that the
 * seeded draft never reaches the public site and can try host-based resolution on <code>.localhost.
 */
export const LOCAL_DRAFT_TITLE = 'LOCAL TEST DRAFT: must never appear on the public site';
export const LOCAL_DRAFT_SLUG = 'drda-profile';
export const LOCAL_HOST_SUFFIX = '.localhost';
