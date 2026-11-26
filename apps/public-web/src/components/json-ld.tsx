/**
 * Structured data (PUBLIC_WEBSITE_SITEMAP §5: GovernmentOrganization, BreadcrumbList).
 * Reviewed exception to the dangerouslySetInnerHTML rule (CLAUDE.md): the payload is built on the server from our own
 * data with JSON.stringify and every "<" is escaped, so it can never close the script element; no HTML is rendered.
 * This is the pattern of the Next.js JSON-LD guide.
 */
export function JsonLd({ data }: { data: Record<string, unknown> }) {
  const json = JSON.stringify(data).replace(/</g, '\\u003c');
  // eslint-disable-next-line no-restricted-syntax -- reviewed exception: escaped JSON-LD, not HTML (see comment above)
  return <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: json }} />;
}
