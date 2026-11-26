import type { Metadata } from 'next';
import { PolicyPage, policyTitle } from '@/components/site/policy';
import { pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'copyright', await policyTitle(ctx, 'copyright'));
}

export default async function Page(props: SiteParams) {
  return <PolicyPage ctx={await siteFromParams(props)} slug="copyright" />;
}
